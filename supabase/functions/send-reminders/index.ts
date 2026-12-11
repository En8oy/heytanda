// send-reminders { tanda_id? } -> { sent, failed }. Called by the database (pg_cron, and when
// a tanda starts) with a secret that only the database knows: claim_reminders() checks it.
import { fromDb, handle, requireUuid } from "../_shared/http.ts";
import { db } from "../_shared/db.ts";
import { sendMessage } from "../_shared/messages.ts";
import { pesos } from "../_shared/transfers.ts";

interface Reminder {
  id: string;
  kind: "before" | "today" | "late" | "last" | "collect";
  phone: string;
  full_name: string;
  tanda_id: string;
  tanda_name: string;
  payment_id: string | null;
  other_name: string | null;
  amount_cents: number;
  due_date: string;
  last_date: string;
}

const APP_URL = (Deno.env.get("APP_URL") || "https://heytanda.vercel.app").replace(/\/+$/, "");

/** '2026-12-18' -> 'viernes 18 de diciembre' */
const day = (iso: string) =>
  new Date(`${iso}T12:00:00Z`).toLocaleDateString("es-MX", { weekday: "long", day: "numeric", month: "long", timeZone: "UTC" }).replace(",", "");

function text(r: Reminder): string {
  const hello = `HeyTanda: ${r.full_name.trim().split(/\s+/)[0]},`;
  const what = `${pesos(r.amount_cents)} a ${r.other_name} en la tanda ${r.tanda_name}`;
  const pay = `Paga con CoDi: ${APP_URL}/app/pagos/${r.payment_id}`;
  switch (r.kind) {
    case "before":
      return `${hello} te toca pagar ${what} a más tardar el ${day(r.due_date)}. ${pay}`;
    case "today":
      return `${hello} hoy es tu último día para pagar a tiempo ${what}. ${pay}`;
    case "late":
      return `${hello} estás atrasado: debías pagar ${what} el ${day(r.due_date)}. Mientras no pagues, no puedes cobrar. ` +
        `Tienes hasta el ${day(r.last_date)} o quedas fuera de la tanda. ${pay}`;
    case "last":
      return `${hello} hoy es el último día para pagar ${what}. Si no pagas hoy, mañana quedas fuera de la tanda. ${pay}`;
    case "collect":
      return `${hello} te toca cobrar ${pesos(r.amount_cents)} en la tanda ${r.tanda_name}. Tienen hasta el ${day(r.due_date)} ` +
        `para pagarte a tiempo y cada pago llega directo a tu cuenta: ${APP_URL}/app/tandas/${r.tanda_id}`;
  }
}

Deno.serve(handle(async (req, body) => {
  const { data, error } = await db.rpc("claim_reminders", {
    p_secret: req.headers.get("x-reminders-secret") ?? "",
    p_tanda: body.tanda_id == null ? null : requireUuid(body.tanda_id),
  });
  if (error) throw fromDb(error);
  let sent = 0, failed = 0;
  // One by one: the WhatsApp gateway is a single phone.
  for (const r of data as Reminder[]) {
    if (!(await sendMessage(r.phone, text(r)))) {
      failed++; // offered again in the next run
      continue;
    }
    sent++;
    const { error: e } = await db.from("reminders").update({ sent_at: new Date().toISOString() }).eq("id", r.id);
    if (e) console.error("reminder not marked as sent", r.id, e.message);
  }
  return { sent, failed };
}));
