// payout-account: where a member receives money.
//   { action: "view" }                                        -> { active, in_progress, failed }
//   { action: "register", clabe, holder_name, accept_terms }  -> same, with the new one in progress
// The full CLABE goes to Pey; it is never stored or logged here.
import { ApiError, handle } from "../_shared/http.ts";
import { db, requireUser } from "../_shared/db.ts";
import { bankOf, isValidClabe, type PayoutAccount, syncAccount } from "../_shared/accounts.ts";
import * as pey from "../_shared/pey.ts";

const MAX_PER_DAY = 3;

/**
 * Pey's terms (3.3) require written authorization to charge into other people's accounts.
 * PAYOUT_ALLOWED_EMAILS lists who can register one; "*" opens it to everybody.
 * Without the secret nobody can.
 */
function canRegister(email: string | undefined): boolean {
  if (pey.simulated) return true;
  const list = (Deno.env.get("PAYOUT_ALLOWED_EMAILS") ?? "").toLowerCase().split(",").map((s) => s.trim());
  return list.includes("*") || (!!email && list.includes(email.toLowerCase()));
}

const publicView = (a: PayoutAccount | undefined) =>
  a ? { holder_name: a.holder_name, bank: a.bank, last4: a.clabe_last4, status: a.status } : null;

Deno.serve(handle(async (req, body) => {
  const user = await requireUser(req);

  if (body.action === "register") {
    if (!canRegister(user.email)) throw new ApiError(403, "ACCOUNTS_CLOSED");
    const clabe = String(body.clabe ?? "").replace(/\s/g, "");
    const holder = String(body.holder_name ?? "").trim().replace(/\s+/g, " ");
    if (!isValidClabe(clabe)) throw new ApiError(400, "INVALID_CLABE");
    if (holder.length < 3 || holder.length > 255) throw new ApiError(400, "INVALID_HOLDER");
    if (body.accept_terms !== true) throw new ApiError(400, "TERMS_REQUIRED");
    const { count, error } = await db.from("payout_accounts").select("id", { count: "exact", head: true })
      .eq("profile_id", user.id).gte("created_at", new Date(Date.now() - 864e5).toISOString());
    if (error) throw error;
    if ((count ?? 0) >= MAX_PER_DAY) throw new ApiError(429, "TOO_MANY_ACCOUNTS");

    // Reserve it before calling Pey: two clicks must not register two accounts.
    const { data: row, error: e1 } = await db.from("payout_accounts")
      .insert({ profile_id: user.id, holder_name: holder, clabe_last4: clabe.slice(-4), bank: bankOf(clabe) }).select("id").single();
    if (e1) {
      if (e1.code === "23505") throw new ApiError(409, "ACCOUNT_IN_PROGRESS");
      if (e1.code === "23503") throw new ApiError(409, "NO_PROFILE");
      throw e1;
    }
    const created = await pey.registerAccount({ clabe, holder, alias: `HeyTanda ${row.id.slice(0, 8)}` }).catch(async (e) => {
      await db.from("payout_accounts").delete().eq("id", row.id);
      throw e;
    });
    const { error: e2 } = await db.from("payout_accounts")
      .update({ pey_id: created.peyId, status: created.status, error: created.error }).eq("id", row.id);
    if (e2) throw e2;
  } else if (body.action !== "view") {
    throw new ApiError(400, "BAD_REQUEST");
  }

  const { data, error } = await db.from("payout_accounts").select("*").eq("profile_id", user.id).order("created_at", { ascending: false });
  if (error) throw error;
  const accounts: PayoutAccount[] = [];
  // If Pey does not answer, show the last known status.
  for (const a of data as PayoutAccount[]) accounts.push(body.action === "view" ? await syncAccount(a).catch(() => a) : a);
  return {
    active: publicView(accounts.find((a) => a.status === "active")),
    in_progress: publicView(accounts.find((a) => a.status === "pending" || a.status === "processing")),
    failed: accounts[0]?.status === "error" ? publicView(accounts[0]) : null,
  };
}));
