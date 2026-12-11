// verify-phone { action: "send" } | { action: "confirm", code } -> { sent } | { verified }
import { ApiError, fromDb, handle } from "../_shared/http.ts";
import { db, requireUser } from "../_shared/db.ts";
import { sendMessage } from "../_shared/messages.ts";

/** HMAC with a server key: a 6-digit code could be guessed from a plain hash. */
async function hash(profileId: string, code: string): Promise<string> {
  const te = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw", te.encode(Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = await crypto.subtle.sign("HMAC", key, te.encode(`${profileId}:${code}`));
  return Array.from(new Uint8Array(mac), (b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(handle(async (req, body) => {
  const user = await requireUser(req);
  if (body.action === "send") {
    const code = String(crypto.getRandomValues(new Uint32Array(1))[0] % 1_000_000).padStart(6, "0");
    const { data: phone, error } = await db.rpc("issue_phone_code", { p_profile: user.id, p_hash: await hash(user.id, code) });
    if (error) throw fromDb(error);
    const sent = await sendMessage(phone, `${code} es tu código de HeyTanda. Vence en 10 minutos. No lo compartas con nadie.`);
    if (!sent) throw new ApiError(502, "MESSAGE_NOT_SENT");
    return { sent: true };
  }
  if (body.action === "confirm") {
    const code = String(body.code ?? "").replace(/\D/g, "");
    if (code.length !== 6) throw new ApiError(400, "WRONG_CODE");
    const { data: result, error } = await db.rpc("confirm_phone_code", { p_profile: user.id, p_hash: await hash(user.id, code) });
    if (error) throw fromDb(error);
    if (result !== "verified") {
      throw new ApiError(409, ({ wrong: "WRONG_CODE", expired: "CODE_EXPIRED", taken: "PHONE_TAKEN" } as Record<string, string>)[result]);
    }
    return { verified: true };
  }
  throw new ApiError(400, "BAD_REQUEST");
}));
