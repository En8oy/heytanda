// Everything that talks to Pey (https://docs.pey.mx). Pey has no sandbox: PEY_MODE=simulated
// exists only for local development and has to be set on purpose.
import { ApiError } from "./http.ts";

export const simulated = Deno.env.get("PEY_MODE") === "simulated";

const API = "https://api.pey.mx";
export const CHARGE_SECONDS = 600; // Pey's minimum is 360. Pey cannot cancel a charge: it just expires.

async function call(method: "GET" | "POST", path: string, body?: unknown): Promise<Record<string, unknown>> {
  const key = Deno.env.get("PEY_API_KEY");
  if (!key) throw new ApiError(501, "PEY_NOT_CONFIGURED");
  const res = await fetch(API + path, {
    method,
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json", Accept: "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(20_000),
  }).catch((e) => {
    console.error(`Pey ${method} ${path}`, e);
    throw new ApiError(502, "PEY_UNAVAILABLE");
  });
  const data = await res.json().catch(() => ({}));
  if (res.ok) return data;
  const type = String(data?.error?.type ?? "");
  // Never log the request: it can carry a CLABE or a phone.
  console.error(`Pey ${method} ${path} -> ${res.status} ${type} ${data?.error?.requestId ?? ""}`);
  if (type === "INVALID_CLABE") throw new ApiError(400, "INVALID_CLABE");
  throw new ApiError(502, res.status === 429 ? "PEY_BUSY" : "PEY_UNAVAILABLE");
}

/** CoDi concept: no accents or symbols, 40 characters at most. */
const concept40 = (s: string) =>
  s.normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/[^A-Za-z0-9 .,#-]/g, "").replace(/\s+/g, " ").trim().slice(0, 40);

const toCents = (pesos: unknown) => (typeof pesos === "number" && Number.isFinite(pesos) ? Math.round(pesos * 100) : 0);

// ---------------------------------------------------------------- charges

export interface NewCharge {
  id: string;
  channel: "qr" | "push";
  amountCents: number;
  folio: number;
  tandaName: string;
  payerPhone: string;
  /** Pey id of the RECEIVER's account. Required: without it the money would go to the API key's account. */
  accountId: string;
}

export async function createCharge(c: NewCharge): Promise<{ peyId: string; qr: string | null }> {
  if (!c.accountId) throw new ApiError(409, "PAYEE_WITHOUT_ACCOUNT");
  if (simulated) {
    const peyId = "sim_" + crypto.randomUUID();
    return { peyId, qr: c.channel === "qr" ? `SIMULATED|${peyId}` : null };
  }
  const suffix = ` - Folio ${c.folio}`;
  const common = {
    amount: c.amountCents / 100,
    concept: concept40(`Tanda ${c.tandaName}`).slice(0, 40 - suffix.length).trim() + suffix,
    numRef: String(c.folio % 10_000_000),
    expiration: CHARGE_SECONDS,
    bankAccountId: c.accountId,
    metadata: { charge_id: c.id },
  };
  if (c.channel === "push") {
    const d = await call("POST", "/codi/pn", { ...common, phoneNumber: c.payerPhone.slice(-10) });
    if (typeof d.transactionId !== "string") throw new ApiError(502, "PEY_UNAVAILABLE");
    return { peyId: d.transactionId, qr: null };
  }
  const d = await call("POST", "/codi/qr", { ...common, generateImage: false });
  if (typeof d.id !== "string" || typeof d.qrString !== "string") throw new ApiError(502, "PEY_UNAVAILABLE");
  return { peyId: d.id, qr: d.qrString };
}

export interface Transfer {
  transactionId: string;
  amountCents: number;
}

/** Confirmed transfers of a charge: the backup for a lost webhook. */
export async function listTransfers(peyId: string, channel: "qr" | "push"): Promise<Transfer[]> {
  if (simulated) return [];
  const items = channel === "push"
    ? [await call("GET", `/transaction/${encodeURIComponent(peyId)}`)]
    : ((await call("GET", `/transaction/codi/qr/${encodeURIComponent(peyId)}`)).items as Record<string, unknown>[] ?? []);
  return items
    .filter((t) => t.status === "PAID")
    .map((t) => ({ transactionId: String(t.id ?? (channel === "push" ? peyId : "")), amountCents: toCents(t.amount) }))
    .filter((t) => t.transactionId && t.amountCents > 0);
}

// ---------------------------------------------------------------- bank accounts

export type AccountStatus = "pending" | "processing" | "active" | "error";
export interface Account {
  peyId: string;
  status: AccountStatus;
  error: string | null;
}

function toAccount(d: Record<string, unknown>): Account {
  const status = String(d.codiStatus).toLowerCase() as AccountStatus;
  if (typeof d.id !== "string" || !["pending", "processing", "active", "error"].includes(status)) {
    throw new ApiError(502, "PEY_UNAVAILABLE");
  }
  return { peyId: d.id, status, error: status === "error" ? String(d.errorMessage ?? "").slice(0, 300) || null : null };
}

export async function registerAccount(a: { clabe: string; holder: string; alias: string }): Promise<Account> {
  if (simulated) return { peyId: "simacct_" + crypto.randomUUID(), status: "pending", error: null };
  return toAccount(await call("POST", "/bank-account", { alias: a.alias, name: a.holder, clabe: a.clabe, entity: "PERSON" }));
}

export async function getAccount(peyId: string): Promise<Account> {
  if (simulated) return { peyId, status: "active", error: null };
  return toAccount(await call("GET", `/bank-account/${encodeURIComponent(peyId)}`));
}

// ---------------------------------------------------------------- webhook

export interface PeyEvent {
  type: string;
  payment: ({ peyId: string } & Transfer) | null;
}

/** Standard Webhooks: HMAC-SHA256 over `id.timestamp.body`. null = not from Pey. */
export async function readWebhook(req: Request): Promise<PeyEvent | null> {
  const body = await req.text();
  const secret = Deno.env.get("PEY_WEBHOOK_SECRET") ?? "";
  const id = req.headers.get("webhook-id");
  const ts = req.headers.get("webhook-timestamp");
  if (!secret || !id || !ts || !(Math.abs(Date.now() / 1000 - Number(ts)) <= 300)) return null;
  const bytes = (b64: string) => Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
  try {
    const key = await crypto.subtle.importKey(
      "raw", bytes(secret.replace(/^whsec_/, "")), { name: "HMAC", hash: "SHA-256" }, false, ["verify"]);
    const signed = new TextEncoder().encode(`${id}.${ts}.${body}`);
    let valid = false;
    for (const s of (req.headers.get("webhook-signature") ?? "").split(" ")) {
      const [version, signature] = s.split(",");
      // subtle.verify compares in constant time.
      if (version === "v1" && signature && await crypto.subtle.verify("HMAC", key, bytes(signature), signed)) valid = true;
    }
    if (!valid) return null;
    const e = JSON.parse(body);
    const type = String(e.type ?? "");
    const peyId = type === "codi.qr.payment_received" ? e.codiQrId : type === "codi.pn.payment_received" ? e.transactionId : null;
    const amountCents = toCents(e.amount);
    const ok = typeof peyId === "string" && typeof e.transactionId === "string" && amountCents > 0;
    return { type, payment: ok ? { peyId, transactionId: e.transactionId, amountCents } : null };
  } catch {
    return null;
  }
}
