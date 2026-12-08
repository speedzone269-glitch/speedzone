// =====================================================================
// create-checkout — crée une commande « en attente de paiement » et une
// session de paiement Stripe Checkout.
//
// Le navigateur n'envoie QUE des identifiants de produits et des quantités :
// tous les prix, les frais de livraison et le total sont recalculés ici à
// partir de la base de données. Le client ne peut donc pas modifier un prix.
//
// Variables d'environnement (secrets Supabase) :
//   STRIPE_SECRET_KEY            clé secrète Stripe (sk_test_… puis sk_live_…)
//   SITE_URL                     adresse du dossier de l'appli, ex. https://mwezipay.fr (retour après paiement)
//   SUPABASE_URL et la clé serveur (fournies automatiquement par Supabase)
// =====================================================================
import { createClient } from "npm:@supabase/supabase-js@2";
import Stripe from "npm:stripe@17";

// En-têtes CORS : seul le site déclaré dans SITE_URL peut appeler les fonctions.
function corsHeaders(req: Request): Record<string, string> {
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

function json(req: Request, body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders(req), "Content-Type": "application/json" },
  });
}

// Clé serveur : ancien format (SUPABASE_SERVICE_ROLE_KEY) ou nouveau (SUPABASE_SECRET_KEYS,
// objet JSON fourni par Supabase aux projets qui utilisent les clés sb_secret_…).
function serverKey(): string {
  const legacy = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (legacy) return legacy;
  try {
    const keys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
    return keys.default ?? Object.values(keys)[0] ?? "";
  } catch { return ""; }
}

const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY") ?? "", {
  httpClient: Stripe.createFetchHttpClient(),
});

type Line = { id: string; q: number };
type NewRecipient = { name: string; phone: string; zone: string; landmark?: string };
type Body = {
  lines: Line[];
  recipient_id?: string;
  recipient?: NewRecipient;
  mode: "home" | "relay";
  relay?: string;
  msg?: string;
};

const cents = (eur: number) => Math.round(eur * 100);
const clean = (s: unknown, max: number) => String(s ?? "").trim().slice(0, max);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders(req) });
  if (req.method !== "POST") return json(req, { error: "Méthode non autorisée" }, 405);

  // 1. Client connecté ?
  // (la fonction vérifie elle-même le jeton : elle peut être déployée sans « Verify JWT »)
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const db = createClient(Deno.env.get("SUPABASE_URL")!, serverKey(), {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: { user } } = token ? await db.auth.getUser(token) : { data: { user: null } };
  if (!user) return json(req, { error: "Connectez-vous pour commander" }, 401);

  let body: Body;
  try { body = await req.json(); } catch { return json(req, { error: "Requête invalide" }, 400); }

  // 2. Lignes de commande
  const lines = Array.isArray(body.lines) ? body.lines : [];
  if (lines.length < 1 || lines.length > 40) return json(req, { error: "Panier vide ou trop grand" }, 400);
  const qty = new Map<string, number>();
  for (const l of lines) {
    const q = Number(l?.q);
    if (typeof l?.id !== "string" || !Number.isInteger(q) || q < 1 || q > 50) {
      return json(req, { error: "Quantité invalide" }, 400);
    }
    qty.set(l.id, (qty.get(l.id) ?? 0) + q);
  }

  const { data: products, error: pErr } = await db
    .from("products").select("id, name, unit, price, active, stock(qty)")
    .in("id", [...qty.keys()]);
  if (pErr) return json(req, { error: "Catalogue indisponible" }, 500);
  if (!products || products.length !== qty.size || products.some((p) => !p.active)) {
    return json(req, { error: "Un produit n'est plus disponible" }, 409);
  }
  const short = products.filter((p) => {
    const s = Array.isArray(p.stock) ? p.stock[0] : p.stock;
    return (s?.qty ?? 0) < (qty.get(p.id) ?? 0);
  });
  if (short.length) {
    return json(req, { error: `Stock insuffisant : ${short.map((p) => p.name).join(", ")}` }, 409);
  }

  // 3. Bénéficiaire (existant et appartenant au client, ou nouveau)
  let recipient: { id: string; name: string; phone: string; zone: string; landmark: string };
  if (body.recipient_id) {
    const { data, error } = await db.from("recipients")
      .select("id, name, phone, zone, landmark")
      .eq("id", body.recipient_id).eq("owner", user.id).single();
    if (error || !data) return json(req, { error: "Bénéficiaire introuvable" }, 404);
    recipient = data;
  } else if (body.recipient) {
    const r = {
      owner: user.id,
      name: clean(body.recipient.name, 80),
      phone: clean(body.recipient.phone, 20),
      zone: clean(body.recipient.zone, 40),
      landmark: clean(body.recipient.landmark, 160),
    };
    if (r.name.length < 2 || r.phone.replace(/\D/g, "").length < 7) {
      return json(req, { error: "Nom et téléphone du bénéficiaire requis" }, 400);
    }
    const { data, error } = await db.from("recipients").insert(r).select("id, name, phone, zone, landmark").single();
    if (error || !data) return json(req, { error: "Localité invalide" }, 400);
    recipient = data;
  } else {
    return json(req, { error: "Bénéficiaire manquant" }, 400);
  }

  // 4. Livraison
  const { data: zone } = await db.from("zones").select("id, name, fee, active").eq("id", recipient.zone).single();
  if (!zone?.active) return json(req, { error: "Localité non desservie" }, 400);

  const mode = body.mode === "relay" ? "relay" : "home";
  let relay: string | null = null;
  if (mode === "relay") {
    const { data: r } = await db.from("relays").select("name").eq("name", clean(body.relay, 120)).eq("active", true).single();
    if (!r) return json(req, { error: "Point relais invalide" }, 400);
    relay = r.name;
  }

  const { data: freeSetting } = await db.from("settings").select("value").eq("key", "free_delivery_from").single();
  const freeFrom = Number(freeSetting?.value ?? 60);
  const subtotal = products.reduce((a, p) => a + Number(p.price) * (qty.get(p.id) ?? 0), 0);
  const deliveryFee = mode === "home" && subtotal < freeFrom ? Number(zone.fee) : 0;
  const total = Math.round((subtotal + deliveryFee) * 100) / 100;

  // 5. Commande en attente de paiement
  const { data: order, error: oErr } = await db.from("orders").insert({
    customer: user.id,
    recipient_id: recipient.id,
    to_name: recipient.name,
    to_phone: recipient.phone,
    zone: zone.id,
    landmark: recipient.landmark,
    mode, relay,
    msg: clean(body.msg, 200),
    subtotal: Math.round(subtotal * 100) / 100,
    delivery_fee: deliveryFee,
    total,
  }).select("id, ref").single();
  if (oErr || !order) return json(req, { error: "Création de la commande impossible" }, 500);

  const { error: lErr } = await db.from("order_lines").insert(
    products.map((p) => ({ order_id: order.id, product_id: p.id, qty: qty.get(p.id), unit_price: p.price })),
  );
  if (lErr) {
    await db.from("orders").delete().eq("id", order.id);
    return json(req, { error: "Création de la commande impossible" }, 500);
  }

  // 6. Session de paiement Stripe
  const site = (Deno.env.get("SITE_URL") ?? "").replace(/\/$/, "");
  try {
    const session = await stripe.checkout.sessions.create({
      mode: "payment",
      customer_email: user.email ?? undefined,
      locale: "fr",
      line_items: [
        ...products.map((p) => ({
          quantity: qty.get(p.id),
          price_data: { currency: "eur", unit_amount: cents(Number(p.price)), product_data: { name: p.name, description: p.unit || undefined } },
        })),
        ...(deliveryFee > 0 ? [{
          quantity: 1,
          price_data: { currency: "eur", unit_amount: cents(deliveryFee), product_data: { name: `Livraison — ${zone.name}` } },
        }] : []),
      ],
      metadata: { order_id: order.id, ref: order.ref },
      payment_intent_data: { metadata: { order_id: order.id, ref: order.ref } },
      expires_at: Math.floor(Date.now() / 1000) + 60 * 60, // 1 h
      success_url: `${site}/index.html?paid=${encodeURIComponent(order.ref)}`,
      cancel_url: `${site}/index.html?cancelled=${encodeURIComponent(order.ref)}`,
    });
    await db.from("orders").update({ stripe_session: session.id }).eq("id", order.id);
    return json(req, { url: session.url, ref: order.ref });
  } catch (e) {
    console.error("Stripe", e);
    await db.from("orders").update({ payment_status: "failed" }).eq("id", order.id);
    return json(req, { error: "Paiement indisponible, réessayez plus tard" }, 502);
  }
});
