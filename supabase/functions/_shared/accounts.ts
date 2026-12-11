import { db } from "./db.ts";
import * as pey from "./pey.ts";

export interface PayoutAccount {
  id: string;
  pey_id: string | null;
  holder_name: string;
  clabe_last4: string;
  bank: string | null;
  status: pey.AccountStatus;
  error: string | null;
}

/** 18 digits with a valid check digit (weights 3, 7, 1). */
export function isValidClabe(clabe: string): boolean {
  if (!/^[0-9]{18}$/.test(clabe)) return false;
  let sum = 0;
  for (let i = 0; i < 17; i++) sum += (Number(clabe[i]) * [3, 7, 1][i % 3]) % 10;
  return (10 - (sum % 10)) % 10 === Number(clabe[17]);
}

const BANKS: Record<string, string> = {
  "002": "Banamex", "012": "BBVA", "014": "Santander", "021": "HSBC", "030": "BanBajío", "036": "Inbursa",
  "044": "Scotiabank", "058": "Banregio", "062": "Afirme", "072": "Banorte", "127": "Banco Azteca",
  "137": "BanCoppel", "638": "Nu", "646": "STP", "722": "Mercado Pago",
};
export const bankOf = (clabe: string): string | null => BANKS[clabe.slice(0, 3)] ?? null;

/** Asks Pey about an account that is still being registered and saves the answer. */
export async function syncAccount(a: PayoutAccount): Promise<PayoutAccount> {
  if (!a.pey_id || (a.status !== "pending" && a.status !== "processing")) return a;
  const { status, error } = await pey.getAccount(a.pey_id);
  if (status === a.status) return a;
  const r = await db.from("payout_accounts").update({ status, error, updated_at: new Date().toISOString() }).eq("id", a.id);
  if (r.error) throw r.error;
  return { ...a, status, error };
}

/** One account failing does not stop the rest. */
export async function syncPendingAccounts(): Promise<void> {
  const { data, error } = await db.from("payout_accounts").select("*").in("status", ["pending", "processing"]);
  if (error) throw error;
  for (const a of data as PayoutAccount[]) await syncAccount(a).catch((e) => console.error("account", a.id, e));
}
