// webhook-pey: payment notices from Pey. Answers 500 only when a retry can help.
import { json } from "../_shared/http.ts";
import { applyTransfer } from "../_shared/transfers.ts";
import { syncPendingAccounts } from "../_shared/accounts.ts";
import { readWebhook } from "../_shared/pey.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ code: "BAD_REQUEST" }, 405);
  try {
    const event = await readWebhook(req);
    if (!event) return json({ code: "INVALID_SIGNATURE" }, 401);
    // It only says that something changed: ask Pey for the actual status.
    if (event.type === "bank.account.updated") await syncPendingAccounts();
    const result = event.payment ? await applyTransfer(event.payment.peyId, event.payment) : "ignored";
    if (result === "unknown") console.error("transfer for an unknown charge", event.payment?.peyId);
    return json({ result });
  } catch (e) {
    console.error(e);
    return json({ code: "INTERNAL" }, 500);
  }
});
