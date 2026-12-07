# SPEEDZONE Market — Plan de lancement

Plateforme pour la diaspora comorienne (France, puis Marseille / Paris / Lyon / Réunion / Mayotte)
qui permet d'acheter et d'envoyer facilement aux proches restés aux Comores.

Prototype cliquable : [`market/index.html`](index.html) (PWA mobile, données de démo stockées dans le navigateur).

---

## 1. Les 4 services

| Service | Fonctionnement | Comment on gagne de l'argent | Difficulté |
|---|---|---|---|
| 🛒 **Courses / packs** | Le client paie en € en France, l'entrepôt de Moroni (puis Mutsamudu, Fomboni) prépare et livre | Marge produit 15–25 % + frais de livraison | Moyenne (stock + livreurs) |
| 📱 **Recharge crédit / data** | API d'un agrégateur (Ding, Reloadly, DT One…) ou accord direct avec les opérateurs | Commission 3–8 % | **Facile — à lancer en premier** |
| 💸 **Envoi d'argent** | Via un **partenaire agréé** (on devient son agent ou on intègre son API) | Frais fixes + petite marge de change | Élevée (réglementée) |
| 📦 **Colis maritime** | Le métier actuel de SPEEDZONE (groupage LCL), déjà outillé (`index.html`) | Tarif au m³ / W/M | Déjà en place ✓ |

**Atout majeur :** SPEEDZONE fait déjà le fret France → Comores. Les produits non périssables
(riz, huile, lait, savon…) peuvent être **achetés en gros en France ou à Dubaï et acheminés dans nos
propres conteneurs**, ce qui donne une meilleure marge que les concurrents qui achètent localement.

---

## 2. Cadre légal (à ne pas négliger)

- **Envoi d'argent** : activité réglementée. En France il faut un agrément d'établissement de paiement
  (ACPR) — long et coûteux. **Solution réaliste : devenir agent/distributeur d'un établissement déjà agréé**
  qui couvre les Comores, ou s'adosser à une banque/IMF comorienne agréée par la **Banque Centrale des Comores**.
  Obligations : KYC (pièce d'identité), lutte anti-blanchiment (LCB-FT), plafonds.
- **Vente en ligne** : CGV, mentions légales, RGPD, droit de rétractation (exception denrées périssables).
- **Société** : en France (SAS) pour encaisser les paiements européens + structure/partenaire local aux Comores
  pour l'entrepôt, les livreurs et le stock.
- **Douane** : les marchandises importées pour le stock paient les droits à l'arrivée (à intégrer dans les prix).

> Faire valider le montage par un avocat / expert-comptable avant le lancement du transfert d'argent.

---

## 3. Feuille de route

### Phase 1 — MVP (≈ 2–3 mois)
- Boutique : ~80 produits + 5 packs, **une seule île (Ngazidja / Moroni)**.
- Recharge crédit via un agrégateur.
- Paiement carte (Stripe), PayPal.
- Livraison : 2–3 livreurs, **photo de remise** envoyée au client sur WhatsApp.
- Back-office simple : commandes, préparation, statut de livraison.

### Phase 2 — Extension (mois 4–8)
- Ndzuani et Mwali (points de retrait d'abord, domicile ensuite).
- Envoi d'argent via le partenaire agréé.
- Application iOS / Android (la PWA actuelle peut être empaquetée avec Capacitor).
- Abonnements « panier mensuel pour maman ».

### Phase 3 — Croissance
- Paiement de factures (eau/électricité), frais de scolarité, ordonnances en pharmacie.
- Listes pour événements (Grand mariage / anda, Ramadan, Aïd).
- Marketplace : commerçants locaux qui vendent sur la plateforme (commission).

---

## 4. Architecture technique recommandée

| Brique | Choix proposé |
|---|---|
| Front client | PWA (ce prototype) → React/Next.js ou Flutter pour les apps stores |
| Back-end & base | Supabase (Postgres + auth + stockage photos) ou Firebase |
| Paiements | Stripe (carte, Apple Pay, Google Pay, SEPA) + PayPal |
| Recharges | API Reloadly / Ding / DT One |
| Transfert d'argent | API du partenaire agréé |
| Notifications | WhatsApp Business API + SMS (les proches aux Comores utilisent surtout WhatsApp) |
| Back-office | Tableau de bord : commandes, stock par entrepôt, tournées livreurs |
| App livreur | Liste des livraisons, navigation, photo + signature à la remise |

---

## 5. Budget de démarrage indicatif

| Poste | Fourchette |
|---|---|
| Développement MVP (freelance/agence) | 8 000 – 25 000 € |
| Stock initial | 10 000 – 30 000 € |
| Entrepôt + 2–3 livreurs (6 mois) | 6 000 – 12 000 € |
| Marketing diaspora (Facebook, TikTok, associations, radios) | 3 000 – 8 000 € |
| Juridique / comptable | 2 000 – 5 000 € |

---

## 6. Ce qui fera la différence

1. **Confiance** : photo à chaque remise, service client WhatsApp en shikomori et en français.
2. **Délai** : livraison sous 24–72 h, tenue.
3. **Prix** : approvisionnement via nos propres conteneurs SPEEDZONE.
4. **Packs pensés pour la culture** : Ramadan, Aïd, rentrée, grand mariage, mabawa.
5. **Communauté** : partenariats avec les associations villageoises de la diaspora.

---

## 7. Prochaines étapes concrètes

1. Choisir le nom définitif et déposer la marque (INPI).
2. Contacter 2–3 établissements de paiement agréés couvrant les Comores pour un partenariat agent.
3. Ouvrir un compte chez un agrégateur de recharges et vérifier la couverture des opérateurs comoriens.
4. Fixer le catalogue de lancement et les fournisseurs (France / Dubaï / local).
5. Sécuriser un entrepôt à Moroni et recruter les premiers livreurs.
6. Passer le prototype en version connectée (comptes, paiements réels, back-office).
