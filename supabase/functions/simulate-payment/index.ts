// simulate-payment { charge_id } -> { result }. Local development only (PEY_MODE=simulated).
import { ApiError, handle, requireUuid } from "../_shared/http.ts";
import { db, requireUser } from "../_shared/db.ts";
import { applyTransfer } from "../_shared/transfers.ts";
import { simulated } from "../_shared/pey.ts";

Deno.serve(handle(async (req, body) => {
  if (!simulated) throw new ApiError(404, "BAD_REQUEST");
  const user = await requireUser(req);
  const { data, error } = await db.from("charges").select("pey_id, payments!inner(payer_id, amount_cents)")
    .eq("id", requireUuid(body.charge_id)).eq("payments.payer_id", user.id).maybeSingle();
  if (error) throw error;
  if (!data) throw new ApiError(404, "PAYMENT_NOT_FOUND");
  // deno-lint-ignore no-explicit-any
  const amountCents = (data.payments as any).amount_cents;
  return { result: await applyTransfer(data.pey_id, { transactionId: "simtx_" + crypto.randomUUID(), amountCents }) };
}));
