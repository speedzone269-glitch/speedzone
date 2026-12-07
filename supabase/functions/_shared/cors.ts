// En-têtes CORS : seul le site déclaré dans SITE_URL peut appeler les fonctions.
export function corsHeaders(req: Request): Record<string, string> {
  const site = (Deno.env.get("SITE_URL") ?? "").replace(/\/$/, "");
  const origin = req.headers.get("Origin") ?? "";
  const allowed = site && origin === new URL(site).origin ? origin : site;
  return {
    "Access-Control-Allow-Origin": allowed || "null",
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}

export function json(req: Request, body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders(req), "Content-Type": "application/json" },
  });
}
