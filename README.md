# speedzone

Dépôt de SPEEDZONE (fret maritime France ⇄ Comores) et de **Mwezipay**, sa plateforme diaspora.

- `index.html` — outil de gestion des colisages maritimes France ⇄ Comores.
- `market/index.html` — **Mwezipay** : prototype de plateforme diaspora (courses livrées, envoi d'argent, recharges, colis).
- `market/admin.html` — **back-office de l'entrepôt de Mutsamudu** (mode démo : code 1234 ; mode connecté : comptes employés avec rôles) : commandes, préparation, tournées, points relais, paiement des transferts, stock, livreurs.
- `market/shared.js` — catalogue, zones d'Anjouan, tarifs : partagé par l'appli client et le back-office.
- `market/PLAN.md` — plan de lancement (services, cadre légal, feuille de route, budget).
- `market/config.js` / `market/backend.js` — connexion à Supabase. Si `config.js` est vide, les pages restent en mode démo.
- `market/SETUP.md` — **mise en ligne pas à pas** : Supabase, Stripe, comptes de l'équipe, cartes de test.
- `supabase/` — base de données (migrations, règles d'accès, données de départ), fonctions serveur `create-checkout` et `stripe-webhook`, tests de sécurité.
- `docs/etude-de-marche.md` — étude de marché sourcée (diaspora, transferts, Anjouan, concurrence, prix).
- `docs/previsionnel.xlsx` — prévisionnel financier sur 36 mois (hypothèses modifiables).
- `docs/demarches.md` — démarches de création et de lancement, étape par étape.
- `docs/cgv.md`, `docs/mentions-legales.md` — brouillons à faire relire par un avocat.
