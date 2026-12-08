/* =========================================================
   SPEEDZONE Market — connexion au serveur
   ---------------------------------------------------------
   Laisser vide  → MODE DÉMO : tout reste dans le navigateur (aucun vrai paiement).
   Renseigner    → MODE CONNECTÉ : comptes, base de données Supabase, paiement Stripe.

   Les deux valeurs se trouvent dans Supabase → Project Settings → API.
   La clé « anon » est publique par conception : la sécurité repose sur les
   règles d'accès de la base (voir supabase/migrations). Ne mettez JAMAIS ici
   la clé « service_role » ni la clé secrète Stripe.
   ========================================================= */
window.SZ_CONFIG = {
  supabaseUrl: 'https://rcxyjjmpngfknsseahjg.supabase.co',   // projet Mwezipay
  supabaseAnonKey: 'sb_publishable_VKrSONqRnjbg4WUczFAdJw_uRA5_c9t',   // clé publique (publishable)
};
