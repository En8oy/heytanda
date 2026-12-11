// create-charge { payment_id, channel: "qr" | "push" } -> { id, channel, qr_content, expires_at }
// The payer asks for the CoDi charge of one of their payments. The money goes straight
// to the receiver's account.
import { ApiError, fromDb, handle, requireUuid } from "../_shared/http.ts";
import { db, requireUser } from "../_shared/db.ts";
import * as pey from "../_shared/pey.ts";

const FIELDS = "id, channel, qr_content, expires_at";

Deno.serve(handle(async (req, body) => {
  const user = await requireUser(req);
  const paymentId = requireUuid(body.payment_id);
  const channel = body.channel;
  if (channel !== "qr" && channel !== "push") throw new ApiError(400, "BAD_REQUEST");

  const { data: rows, error } = await db.rpc("prepare_charge", { p_payment: paymentId, p_payer: user.id });
  if (error) throw fromDb(error);
  const p = rows[0];

  // Reuse the one that is still valid: a reload must not leave two charges alive.
  const { data: alive, error: e2 } = await db.from("charges").select(FIELDS)
    .eq("payment_id", paymentId).eq("channel", channel).eq("payout_account_id", p.payout_account_id)
    .not("pey_id", "is", null).gt("expires_at", new Date(Date.now() + 60_000).toISOString())
    .order("created_at", { ascending: false }).limit(1).maybeSingle();
  if (e2) throw e2;
  if (alive) return alive;

  // Saved before calling Pey, so a charge can never exist there and not here.
  const id = crypto.randomUUID();
  const { error: e3 } = await db.from("charges").insert({
    id, payment_id: paymentId, payout_account_id: p.payout_account_id, channel,
    expires_at: new Date(Date.now() + pey.CHARGE_SECONDS * 1000).toISOString(),
  });
  if (e3) throw e3;
  const created = await pey.createCharge({
    id, channel, amountCents: p.amount_cents, folio: Number(p.folio), tandaName: p.tanda_name,
    payerPhone: p.payer_phone, accountId: p.pey_account_id,
  }).catch(async (e) => {
    await db.from("charges").delete().eq("id", id);
    throw e;
  });
  const { data: charge, error: e4 } = await db.from("charges")
    .update({ pey_id: created.peyId, qr_content: created.qr }).eq("id", id).select(FIELDS).single();
  if (e4) throw e4;
  return charge;
}));
