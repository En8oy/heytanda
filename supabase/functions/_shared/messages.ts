// WhatsApp through OpenWA (own gateway, not official), with SMS through httpSMS as backup.
// Secrets: OPENWA_URL, OPENWA_SESSION, OPENWA_API_KEY, HTTPSMS_API_KEY, HTTPSMS_FROM.
// MESSAGES_ALLOWED (optional): comma separated E.164 numbers. If set, only those get messages.
import { simulated } from "./pey.ts";

const env = (k: string) => Deno.env.get(k) ?? "";

async function sendWhatsApp(phone: string, text: string): Promise<void> {
  const base = env("OPENWA_URL").replace(/\/+$/, "").replace(/\/api$/, "");
  const res = await fetch(`${base}/api/sessions/${encodeURIComponent(env("OPENWA_SESSION"))}/messages/send-text`, {
    method: "POST",
    headers: { "X-API-Key": env("OPENWA_API_KEY"), "Content-Type": "application/json" },
    body: JSON.stringify({ chatId: `${phone.replace(/\D/g, "")}@c.us`, text, linkPreview: false }),
    signal: AbortSignal.timeout(12_000),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || !data?.messageId) throw new Error(`OpenWA ${res.status}`);
}

async function sendSms(phone: string, text: string): Promise<void> {
  // Plain characters so it fits in fewer segments.
  const content = text.normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/[^\x20-\x7E\n]/g, "");
  const res = await fetch("https://api.httpsms.com/v1/messages/send", {
    method: "POST",
    headers: { "x-api-key": env("HTTPSMS_API_KEY"), "Content-Type": "application/json", Accept: "application/json" },
    body: JSON.stringify({ from: env("HTTPSMS_FROM"), to: phone, content }),
    signal: AbortSignal.timeout(12_000),
  });
  if (!res.ok) throw new Error(`httpSMS ${res.status}`);
}

/** true if some channel accepted the message. Never throws. */
export async function sendMessage(phone: string, text: string): Promise<boolean> {
  if (simulated) {
    console.log(`[message to ${phone}] ${text}`);
    return true;
  }
  const allowed = env("MESSAGES_ALLOWED").split(",").map((s) => s.trim()).filter(Boolean);
  if (allowed.length && !allowed.includes(phone)) return false;
  const channels: Array<(p: string, t: string) => Promise<void>> = [];
  if (env("OPENWA_URL") && env("OPENWA_SESSION") && env("OPENWA_API_KEY")) channels.push(sendWhatsApp);
  if (env("HTTPSMS_API_KEY") && env("HTTPSMS_FROM")) channels.push(sendSms);
  for (const send of channels) {
    try {
      await send(phone, text);
      return true;
    } catch (e) {
      console.error("message not sent", e instanceof Error ? e.message : e);
    }
  }
  return false;
}
