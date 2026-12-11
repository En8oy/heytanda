export const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export const json = (data: unknown, status = 200): Response =>
  new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

/** The client translates `code` to a message in Spanish (src/lib/errors.ts). */
export class ApiError extends Error {
  constructor(public status: number, public code: string) {
    super(code);
  }
}

/** Errors raised by our SQL functions are codes in capitals: pass them on. */
export function fromDb(e: { code?: string; message?: string }): Error {
  return e.code === "P0001" && /^[A-Z_]+$/.test(e.message ?? "")
    ? new ApiError(409, e.message!)
    : new Error(`${e.code}: ${e.message}`);
}

type Body = Record<string, unknown>;

/** CORS, POST only, JSON body and uniform errors. */
export const handle = (fn: (req: Request, body: Body) => Promise<unknown>) => async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ code: "BAD_REQUEST" }, 405);
  try {
    const body = await req.json().catch(() => null);
    if (!body || typeof body !== "object" || Array.isArray(body)) throw new ApiError(400, "BAD_REQUEST");
    return json(await fn(req, body as Body));
  } catch (e) {
    if (e instanceof ApiError) return json({ code: e.code }, e.status);
    console.error(e);
    return json({ code: "INTERNAL" }, 500);
  }
};

export function requireUuid(v: unknown): string {
  if (typeof v !== "string" || !/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(v)) throw new ApiError(400, "BAD_REQUEST");
  return v;
}
