# Mise en ligne — Supabase + Stripe

Ce guide fait passer l'appli du **mode démo** (données dans le navigateur) au **mode connecté** :
- vrais comptes ;
- base de données partagée entre les clients et l'entrepôt de Mutsamudu ;
- paiement par carte avec Stripe.

Temps estimé : environ 1 h 30. Tout se fait d'abord en **mode test** de Stripe, sans argent réel.

> Tant que `market/config.js` est vide, l'appli reste en mode démo. Il n'y a rien à casser.

---

## 1. Créer les comptes

| Service | Rôle | Coût au départ |
|---|---|---|
| [Supabase](https://supabase.com) | Base de données, comptes, fichiers (photos de remise), fonctions serveur | Gratuit (offre Free), puis environ 25 $/mois (offre Pro) |
| [Stripe](https://dashboard.stripe.com/register) | Paiement par carte des clients | Commission par paiement, sans abonnement |
| Hébergement statique : [Netlify](https://www.netlify.com), [Vercel](https://vercel.com), [Cloudflare Pages](https://pages.cloudflare.com) ou GitHub Pages | Servir les pages `market/` | Gratuit |

Dans Supabase, créez un projet avec la région **eu-west-3 (Paris)**, au plus près de la clientèle en France. Notez le **mot de passe de la base**.

## 2. Installer l'outil Supabase sur votre ordinateur

```bash
npm install -g supabase          # ou : brew install supabase/tap/supabase
supabase login
cd speedzone
supabase link --project-ref VOTRE_REF   # la référence figure dans l'adresse du projet : https://VOTRE_REF.supabase.co
```

## 3. Créer la base

**Option la plus simple, sans rien installer** : dans Supabase, ouvrez **SQL Editor → New query**. Collez **tout** le contenu de [`supabase/install.sql`](../supabase/install.sql), puis cliquez sur **Run**. Ce fichier réunit les migrations et les données de départ. Exécutez-le **une seule fois**, sur un projet neuf. Vous pouvez alors passer directement à l'étape 4 ; l'étape 2 n'est pas nécessaire pour la base.

**Option avec l'outil Supabase** (étape 2) :

```bash
supabase db push                                   # applique supabase/migrations/*.sql
psql "$(supabase db url)" -f supabase/seed.sql     # zones, relais, catalogue, réglages
```

Sans `psql`, vous pouvez aussi coller le contenu de `supabase/seed.sql` dans **SQL Editor** de Supabase, puis cliquer sur *Run*.

Ce que créent les migrations :
- les tables : profils, catalogue, stock, commandes, transferts ;
- les **règles d'accès (RLS)** : un client ne voit que ses données, un livreur ne peut pas changer un prix, etc. ;
- les fonctions de l'entrepôt : préparation, annulation, guichet ;
- le stockage privé des photos de remise.

Le stock démarre à **0**. Saisissez-le à la première réception de conteneur : *Back-office → Stock → Réception conteneur*.

## 4. Régler la connexion des clients

Dans Supabase, allez dans **Authentication → URL Configuration** :
- **Site URL** : l'adresse publique du site, par exemple `https://mwezipay.fr` ;
- **Redirect URLs** : ajoutez `https://mwezipay.fr/index.html` et `https://mwezipay.fr/**`.

Dans **Authentication → Providers → Email** :
- laissez « Email » activé : les clients reçoivent un lien de connexion, sans mot de passe à retenir ;
- en production, configurez un **SMTP** (Brevo, Resend, etc.) dans **Authentication → SMTP Settings**. Le serveur d'e-mails intégré à Supabase est limité à quelques envois par heure.

## 5. Créer les comptes de l'équipe

Les employés se connectent au back-office avec **e-mail et mot de passe**.

1. Dans **Authentication → Users → Add user → Create new user**, saisissez l'e-mail et le mot de passe, puis cochez *Auto Confirm User*.
2. Donnez-lui son rôle dans **SQL Editor** :

```sql
update public.profiles p set role = r.role::public.app_role, full_name = r.nom
from (values
  ('responsable@exemple.km', 'admin',       'Responsable entrepôt'),
  ('prep1@exemple.km',       'preparateur', 'Préparateur 1'),
  ('livreur1@exemple.km',    'livreur',     'Livreur 1'),
  ('guichet@exemple.km',     'caissier',    'Guichet Mutsamudu')
) as r(email, role, nom)
join auth.users u on u.email = r.email
where p.id = u.id;
```

| Rôle | Peut faire |
|---|---|
| `admin` | Tout : stock, annulations, équipe, réglages |
| `preparateur` | Préparer les commandes, mouvements de stock |
| `livreur` | Lancer et clôturer les tournées, photo de remise |
| `caissier` | Payer les transferts au guichet (code et pièce d'identité) |
| `client` | Valeur par défaut de tout nouveau compte : aucun accès au back-office |

Un compte `client` qui tente d'ouvrir `admin.html` est refusé et déconnecté.

## 6. Configurer Stripe (mode test)

1. Dans le tableau de bord Stripe, activez **Mode test** (interrupteur en haut à droite).
2. Copiez la **clé secrète** depuis **Développeurs → Clés API**. Elle commence par `sk_test_…`.
3. Dans **Paramètres → Paiements → Moyens de paiement**, activez la carte bancaire. Vous pouvez ajouter Apple Pay et Google Pay.

## 7. Déployer les fonctions serveur

```bash
supabase secrets set \
  STRIPE_SECRET_KEY=sk_test_xxx \
  SITE_URL=https://mwezipay.fr

supabase functions deploy create-checkout --no-verify-jwt
supabase functions deploy stripe-webhook --no-verify-jwt
```

`--no-verify-jwt` (ou « Verify JWT » décoché dans le tableau de bord) est **obligatoire pour les deux fonctions** : le webhook est appelé par Stripe, protégé par la signature Stripe ; `create-checkout` vérifie elle-même la session du client, ce qui fonctionne aussi avec les nouvelles clés Supabase (`sb_publishable_…` / `sb_secret_…`), contrairement à la vérification automatique.

Ensuite, déclarez le webhook dans Stripe, dans **Développeurs → Webhooks → Ajouter un endpoint** :
- **URL** : `https://VOTRE_REF.supabase.co/functions/v1/stripe-webhook`
- **Événements** :
  - `checkout.session.completed`
  - `checkout.session.async_payment_succeeded`
  - `checkout.session.async_payment_failed`
  - `checkout.session.expired`
  - `charge.refunded`

Copiez le **secret de signature** (`whsec_…`), puis :

```bash
supabase secrets set STRIPE_WEBHOOK_SECRET=whsec_xxx
```

Le circuit d'une commande :
1. Le client valide son panier, puis `create-checkout` **recalcule les prix côté serveur**, crée la commande « en attente de paiement » et renvoie vers la page de paiement Stripe.
2. Après le paiement, Stripe appelle `stripe-webhook`. La commande passe à « payée » et apparaît en temps réel dans le back-office de Mutsamudu.
3. Un paiement abandonné expire au bout d'une heure : la commande passe à « échouée » et n'apparaît jamais dans le back-office.

## 8. Brancher les pages

Remplissez `market/config.js` avec les valeurs de **Project Settings → API** :

```js
window.SZ_CONFIG = {
  supabaseUrl: 'https://VOTRE_REF.supabase.co',
  supabaseAnonKey: 'eyJ…',   // clé « anon public » : elle peut être publique
};
```

> ⚠️ Ne mettez **jamais** dans ce fichier la clé `service_role` ni la clé secrète Stripe. Elles ne vont que dans `supabase secrets`.

Publiez ensuite **uniquement le dossier `market/`** sur l'hébergeur : le reste du dépôt (docs internes, prévisionnel, SQL) ne doit pas être public. Avec Netlify : *Add new project → Import an existing project → GitHub*, choisissez le dépôt et la branche, laissez la commande de build vide et mettez **`market`** comme *Publish directory*. L'appli est alors à la racine du site (`https://mwezipay.fr/`), et le back-office à `https://mwezipay.fr/admin.html`.

`SITE_URL` (étape 7) est l'adresse où se trouve `index.html`, sans barre finale.

## 9. Tester de bout en bout (cartes de test Stripe)

1. Ouvrez `https://mwezipay.fr/`, puis **Compte → Recevoir un lien de connexion**.
2. Ajoutez des produits, choisissez un proche, puis **Payer**.
3. Payez avec l'une de ces cartes, avec n'importe quelle date future et n'importe quel code CVC :

| Carte | Résultat |
|---|---|
| `4242 4242 4242 4242` | Paiement accepté |
| `4000 0025 0000 3155` | Demande l'authentification 3-D Secure |
| `4000 0000 0000 9995` | Refusée (fonds insuffisants) |

4. Vous revenez sur l'appli avec la confirmation. Dans un autre onglet, ouvrez `admin.html` avec un compte `admin` : la commande apparaît dans **Préparation**.
5. Suivez tout le parcours : préparer, prête, tournée, remise avec photo. Le client voit le statut changer en direct dans **Compte**.
6. Remboursement : remboursez le paiement dans Stripe. La commande passe à « Remboursée ».

Si quelque chose bloque, consultez :
- **Supabase → Edge Functions → Logs**, pour les erreurs des fonctions ;
- **Stripe → Développeurs → Webhooks**, pour voir si chaque appel a reçu un code 200.

## 10. Passer en production

- [ ] Compte Stripe **activé** : société immatriculée, IBAN, pièce d'identité du dirigeant (voir [`demarches.md`](demarches.md)).
- [ ] Remplacez `sk_test_` par `sk_live_` et recréez le webhook en mode live, avec son nouveau `whsec_`.
- [ ] SMTP professionnel configuré, avec un domaine d'envoi vérifié (SPF et DKIM).
- [ ] CGV et mentions légales relues par un avocat et publiées ([`cgv.md`](cgv.md), [`mentions-legales.md`](mentions-legales.md)).
- [ ] Supabase en offre **Pro** : sauvegardes quotidiennes, pas de mise en pause du projet.
- [ ] Inventaire initial saisi dans le back-office.

## Ce qui reste en mode « Bientôt disponible »

**L'envoi d'argent et les recharges** sont désactivés en mode connecté. Transférer de l'argent pour le compte de tiers exige un **agrément** de prestataire de services de paiement, ou un statut d'agent d'un établissement agréé. Pour les recharges, il faut un **contrat** avec un agrégateur (Ding, Reloadly, DT One…). Le circuit est prêt :
- table `transfers` ;
- guichet du back-office avec code à 6 chiffres et pièce d'identité ;
- règles d'accès testées.

Il restera à écrire la fonction serveur qui appelle l'API du partenaire une fois le contrat signé. Voir la section 4 de [`demarches.md`](demarches.md).

## Vérifier les règles d'accès (facultatif, pour un développeur)

`supabase/tests/rls_test.sh` exécute 54 vérifications de sécurité sur une base PostgreSQL locale. Par exemple : un client ne peut pas modifier un prix, un livreur ne voit pas les codes de retrait, une commande impayée ne peut pas être préparée.

```bash
createdb sz_test
for f in supabase/tests/stub.sql supabase/migrations/*.sql supabase/seed.sql; do psql -d sz_test -f "$f"; done
PGHOST=localhost PGPORT=5432 bash supabase/tests/rls_test.sh
```

`stub.sql` imite les schémas `auth` et `storage` de Supabase. **N'exécutez jamais ce fichier sur votre vrai projet.**
