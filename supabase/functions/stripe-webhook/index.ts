// =====================================================================
// stripe-webhook — reçoit les notifications signées de Stripe.
// C'est le SEUL endroit où une commande passe à « payée » : le retour du
// navigateur après paiement ne suffit pas (il pourrait être falsifié).
//
// À déployer SANS vérification JWT (Stripe n'envoie pas de jeton Supabase) :
//   supabase functions deploy stripe-webhook --no-verify-jwt
// La sécurité vient de la signature Stripe (STRIPE_WEBHOOK_SECRET).
//
// Événements à cocher dans Stripe :
//   checkout.session.completed, checkout.session.async_payment_succeeded,
//   checkout.session.async_payment_failed, checkout.session.expired, charge.refunded
// =====================================================================
import { createClient } from "npm:@supabase/supabase-js@2";
import Stripe from "npm:stripe@17";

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
const crypto = Stripe.createSubtleCryptoProvider();

Deno.serve(async (req) => {
  const signature = req.headers.get("stripe-signature");
  if (!signature) return new Response("Signature manquante", { status: 400 });

  const payload = await req.text();
  let event: Stripe.Event;
  try {
    event = await stripe.webhooks.constructEventAsync(
      payload, signature, Deno.env.get("STRIPE_WEBHOOK_SECRET") ?? "", undefined, crypto,
    );
  } catch (e) {
    console.error("Signature invalide", e);
    return new Response("Signature invalide", { status: 400 });
  }

  const db = createClient(Deno.env.get("SUPABASE_URL")!, serverKey(), {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const setPayment = async (orderId: string | undefined, status: "paid" | "failed" | "refunded", from: string[]) => {
    if (!orderId) return;
    const patch: Record<string, unknown> = { payment_status: status };
    if (status === "paid") patch.paid_at = new Date().toISOString();
    const { error } = await db.from("orders").update(patch).eq("id", orderId).in("payment_status", from);
    if (error) throw error;
  };

  try {
    switch (event.type) {
      case "checkout.session.completed":
      case "checkout.session.async_payment_succeeded": {
        const s = event.data.object as Stripe.Checkout.Session;
        if (s.payment_status === "paid") await setPayment(s.metadata?.order_id, "paid", ["pending", "failed"]);
        break;
      }
      case "checkout.session.async_payment_failed":
      case "checkout.session.expired": {
        const s = event.data.object as Stripe.Checkout.Session;
        await setPayment(s.metadata?.order_id, "failed", ["pending"]);
        break;
      }
      case "charge.refunded": {
        const c = event.data.object as Stripe.Charge;
        if (!c.refunded) break; // remboursement partiel : la commande reste payée
        let orderId = c.metadata?.order_id;
        if (!orderId && typeof c.payment_intent === "string") {
          orderId = (await stripe.paymentIntents.retrieve(c.payment_intent)).metadata?.order_id;
        }
        await setPayment(orderId, "refunded", ["paid"]);
        break;
      }
    }
  } catch (e) {
    console.error("Erreur de traitement", e);
    return new Response("Erreur", { status: 500 }); // Stripe réessaiera
  }
  return new Response(JSON.stringify({ received: true }), { headers: { "Content-Type": "application/json" } });
});
