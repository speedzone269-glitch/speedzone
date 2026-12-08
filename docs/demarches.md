# Feuille de route de réalisation — Mwezipay (Anjouan)

Tout ce qu'il faut faire, dans l'ordre, pour passer du prototype à de vraies commandes.
Cochez au fur et à mesure. Les durées sont indicatives.

> ⚖️ Ce document n'est pas un avis juridique. Faites valider les points marqués ⚖️ par un avocat ou un expert-comptable.

---

## Étape 0 — Valider le marché (semaines 1 à 4, coût presque nul)
- [ ] Diffuser le questionnaire diaspora (≥ 150 réponses) via les associations anjouanaises de Marseille et de Mayotte, et sur WhatsApp. Questions dans [`etude-de-marche.md` § 8](etude-de-marche.md)
- [ ] Commandes test chez les concurrents, livrées à Mutsamudu et à Domoni
- [ ] Relevé de prix dans les commerces de Mutsamudu et Domoni (20 produits phares)
- [ ] Devis de 3 grossistes (France, Dubaï, Anjouan) pour ces 20 produits
- [ ] **Pré-ventes** : 50 packs vendus avant l'ouverture via un lien de paiement Stripe (sans attendre l'appli)
- [ ] Mettre à jour les hypothèses de [`previsionnel.xlsx`](previsionnel.xlsx) avec les vrais chiffres

**Critère pour continuer** : au moins 30 pré-ventes payées et une marge brute confirmée ≥ 18 %.

## Étape 1 — Structure juridique (semaines 3 à 8)
- [ ] ⚖️ Choisir le montage. Deux options :
  - activité Mwezipay logée dans la société SPEEDZONE existante ;
  - ou création d'une **SAS dédiée** en France, pour encaisser les paiements, plus une **structure locale aux Comores** (succursale, SARL ou partenaire contractuel) pour le stock, les salariés et la livraison
- [ ] ⚖️ Vérifier aux Comores : registre du commerce, patente, autorisation d'importer et de vendre des denrées, droit du travail local (contrats livreurs et préparateurs)
- [ ] Déposer la marque **Mwezipay** à l'INPI (vérifier d'abord sa disponibilité sur data.inpi.fr et le nom de domaine) (France). Envisager aussi l'OAPI ou un dépôt national aux Comores
- [ ] Réserver le nom de domaine et les comptes Facebook, Instagram, TikTok et WhatsApp Business
- [ ] Ouvrir un compte bancaire professionnel en France et un compte en francs comoriens à Anjouan (pour payer les salaires et achats locaux et alimenter la caisse des transferts)
- [ ] Souscrire une assurance responsabilité civile professionnelle, une assurance des marchandises stockées et une assurance des véhicules

## Étape 2 — Paiements (semaines 4 à 10)
- [ ] Ouvrir un compte **Stripe** au nom de la société : carte, Apple Pay, Google Pay, SEPA. Vérification d'identité de la société requise
- [ ] Ajouter **PayPal** (optionnel)
- [ ] **Mayotte**, encaissement des clients sans carte. Deux options à comparer :
  - paiement en espèces chez 2 ou 3 commerçants partenaires à Mamoudzou, avec un code de commande ;
  - ou paiement par mobile money (vérifier qui l'accepte depuis Mayotte)
- [ ] ⚖️ Faire valider par l'avocat que l'encaissement en espèces par des commerçants partenaires ne constitue pas un service de paiement réglementé (selon la formule retenue)

## Étape 3 — Transfert d'argent (mois 2 à 6, en parallèle)
- [ ] ⚖️ **Ne pas lancer de transfert d'argent sans partenaire agréé.** C'est un service de paiement réglementé, supervisé par l'ACPR en France et la Banque Centrale des Comores
- [ ] Contacter 3 établissements de paiement agréés qui couvrent les Comores. Demander :
  - les conditions pour devenir leur **agent** (enregistré à l'ACPR et au REGAFI) ;
  - ou une intégration par API
- [ ] Étudier, côté Comores, un partenariat de versement avec **MVola** ou **Huri Money**, et le guichet de Mutsamudu comme point de retrait
- [ ] Mettre en place les procédures exigées par le partenaire : contrôle d'identité du client (KYC), lutte contre le blanchiment, plafonds, conservation des preuves
- [ ] Dans le prototype, le guichet de transfert du back-office (code, pièce d'identité) reproduit déjà ce contrôle. Il faudra le brancher au système du partenaire

## Étape 4 — Recharges (semaines 4 à 8)
- [ ] Ouvrir un compte chez 1 ou 2 agrégateurs (Reloadly, Ding, DT One) et **vérifier la couverture réelle des opérateurs comoriens**
- [ ] Alimenter le compte prépayé et brancher l'API sur la fonction serveur prévue (voir [`../market/SETUP.md`](../market/SETUP.md))

## Étape 5 — Logistique à Anjouan (mois 2 à 4)
- [ ] Louer un entrepôt à Mutsamudu, près du port : sec, sécurisé, électricité ou groupe électrogène, chambre froide si on vend du frais
- [ ] Recruter 1 préparateur et 2 livreurs, puis 1 caissier pour les transferts à partir du mois 5
- [ ] Acheter ou louer 2 motos et 1 utilitaire
- [ ] Signer 3 points relais (Domoni, Ouani, Sima) : commission par colis remis, formation au contrôle d'identité
- [ ] Mesurer le coût réel de livraison par zone (carburant, temps) et mettre à jour `CONFIG.ZONES` dans [`../market/shared.js`](../market/shared.js)
- [ ] Commander le premier stock, idéalement dans un conteneur SPEEDZONE : 20 produits phares et 5 packs
- [ ] ⚖️ Droits et taxes à l'importation aux Comores : obtenir la grille auprès du transitaire et l'intégrer au prix de revient

## Étape 6 — Mise en ligne technique (semaines 2 à 8)
Détail complet dans [`../market/SETUP.md`](../market/SETUP.md).
- [ ] Créer le projet **Supabase** et exécuter les scripts de base de données
- [ ] Créer les comptes de l'équipe (responsable, préparateur, livreurs, caissier)
- [ ] Brancher **Stripe** (clé secrète côté serveur et webhook) et tester avec des cartes de test
- [ ] Héberger le site (Netlify, Vercel ou Cloudflare Pages, gratuits au départ) et brancher le nom de domaine
- [ ] Publier les CGV et les mentions légales ([`cgv.md`](cgv.md), [`mentions-legales.md`](mentions-legales.md)) après relecture de l'avocat
- [ ] Faire un test de bout en bout : vraie commande à 1 €, préparation, livraison, photo, remboursement
- [ ] Phase 2 : applications iOS et Android (empaqueter la PWA avec Capacitor), WhatsApp Business automatique

## Étape 7 — Lancement commercial (mois 3 à 4)
- [ ] Ouverture en douceur avec les clients des pré-ventes, dans les zones Centre et Nord-Est
- [ ] Partenariats avec les associations : code promo par association, et une commission reversée au village
- [ ] Vidéos des remises (avec l'accord des familles), à diffuser sur Facebook et TikTok
- [ ] Préparer la **campagne Ramadan** 6 semaines à l'avance : packs, stock, livreurs en renfort
- [ ] Suivre chaque semaine : nouveaux clients, commandes, panier moyen, délai réel, taux d'échec de livraison, clients perdus, trésorerie

## Étape 8 — Financement
Le prévisionnel montre un besoin de **110 000 € environ** (50 000 € d'apport déjà saisis + ~61 000 € de besoin supplémentaire au point bas). Le stock en représente une grande partie.
- [ ] Apport personnel et love money
- [ ] **Prêt d'honneur** (Initiative France, Réseau Entreprendre), sans intérêt, qui facilite ensuite le prêt bancaire
- [ ] Prêt bancaire, éventuellement avec garantie **Bpifrance**
- [ ] Programmes diaspora et développement : AFD, programmes d'appui aux entrepreneurs de la diaspora, appels à projets de l'Union européenne (à identifier au moment du dépôt)
- [ ] **Réduire le besoin** : pré-ventes, délais de paiement fournisseurs, packs commandés à l'avance pour le Ramadan, stock limité aux 20 produits qui tournent le plus

---

## Budget de démarrage (repris du prévisionnel)

| Poste | Montant |
|---|---|
| Juridique, marque, CGV | 3 500 € |
| Finition appli et back-office | 6 000 € |
| Véhicules (2 motos + utilitaire d'occasion) | 8 500 € |
| Équipement entrepôt | 1 500 € |
| Campagne de lancement | 3 000 € |
| Stock initial et besoin en fonds de roulement | voir prévisionnel |
