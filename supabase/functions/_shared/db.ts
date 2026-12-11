import { createClient, type SupabaseClient, type User } from "npm:@supabase/supabase-js@2";
import { ApiError } from "./http.ts";

/** Service role: skips RLS. Only for Edge Functions. */
export const db: SupabaseClient = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

export async function requireUser(req: Request): Promise<User> {
  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "").trim();
  const { data, error } = await db.auth.getUser(jwt);
  if (error || !data.user) throw new ApiError(401, "NOT_SIGNED_IN");
  return data.user;
}
