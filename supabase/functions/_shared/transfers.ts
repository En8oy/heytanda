import { db } from "./db.ts";
import { sendMessage } from "./messages.ts";
import type { Transfer } from "./pey.ts";

export const pesos = (cents: number) =>
  "$" + (cents / 100).toLocaleString("es-MX", { minimumFractionDigits: cents % 100 ? 2 : 0, maximumFractionDigits: 2 });

/** Records a confirmed transfer (idempotent) and tells the receiver. */
export async function applyTransfer(peyId: string, t: Transfer): Promise<string> {
  const { data: result, error } = await db.rpc("record_transfer", {
    p_pey_id: peyId, p_transaction_id: t.transactionId, p_amount_cents: t.amountCents,
  });
  if (error) throw error;
  if (result === "applied" || result === "surplus") {
    // The payment is already saved: a failed message must not undo it or make Pey retry.
    await notify(peyId, t.amountCents, result === "surplus").catch((e) => console.error("notify", e));
  }
  return result;
}

async function notify(peyId: string, cents: number, surplus: boolean): Promise<void> {
  const { data, error } = await db.from("charges")
    .select("payments(folio, tandas(name), payer:profiles!payments_payer_id_fkey(full_name), payee:profiles!payments_payee_id_fkey(phone, phone_verified_at))")
    .eq("pey_id", peyId).single();
  if (error) throw error;
  // deno-lint-ignore no-explicit-any
  const p = data.payments as any;
  if (!p.payee.phone_verified_at) return;
  const base = `HeyTanda: ${p.payer.full_name} te pagó ${pesos(cents)} con CoDi en la tanda ${p.tandas.name} (folio ${p.folio}).`;
  await sendMessage(p.payee.phone, surplus ? `${base} Ese pago ya estaba hecho: revisa tu cuenta y devuélveselo.` : base);
}
