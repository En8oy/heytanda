// check-charge { charge_id } -> { paid }
// Backup for the webhook: asks Pey directly while the payer waits on the screen.
import { ApiError, handle, requireUuid } from "../_shared/http.ts";
import { db, requireUser } from "../_shared/db.ts";
import { applyTransfer } from "../_shared/transfers.ts";
import * as pey from "../_shared/pey.ts";

Deno.serve(handle(async (req, body) => {
  const user = await requireUser(req);
  const chargeId = requireUuid(body.charge_id);
  const load = async () => {
    const { data, error } = await db.from("charges").select("pey_id, channel, payments!inner(payer_id, status)")
      .eq("id", chargeId).eq("payments.payer_id", user.id).maybeSingle();
    if (error) throw error;
    if (!data) throw new ApiError(404, "PAYMENT_NOT_FOUND");
    // deno-lint-ignore no-explicit-any
    return { ...data, status: (data.payments as any).status as string };
  };
  const charge = await load();
  if (charge.status === "paid" || !charge.pey_id) return { paid: charge.status === "paid" };
  const transfers = await pey.listTransfers(charge.pey_id, charge.channel);
  for (const t of transfers) await applyTransfer(charge.pey_id, t);
  return { paid: transfers.length > 0 && (await load()).status === "paid" };
}));
