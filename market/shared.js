/* =========================================================
   SPEEDZONE Market — données partagées (appli client + back-office)
   ========================================================= */
const CONFIG = {
  KMF_PER_EUR: 491.96775,            // parité fixe euro / franc comorien
  // Île de lancement : Ndzuani (Anjouan). Frais à domicile (€) et délai par localité.
  ISLAND: 'Ndzuani (Anjouan)',
  ZONES: [
    { id:'mutsamudu', route:'centre', n:'Mutsamudu',          fee:2.90, d:'24 h' },
    { id:'mirontsy', route:'centre',  n:'Mirontsy',           fee:2.90, d:'24 h' },
    { id:'ouani', route:'centre',     n:'Ouani (aéroport)',   fee:3.90, d:'24 h' },
    { id:'bambao', route:'nordest',    n:'Bambao Mtsanga',     fee:4.90, d:'48 h' },
    { id:'domoni', route:'nordest',    n:'Domoni',             fee:4.90, d:'48 h' },
    { id:'tsembehou', route:'nordest', n:'Tsembéhou',          fee:4.90, d:'48 h' },
    { id:'sima', route:'ouest',      n:'Sima',               fee:5.90, d:'48 h' },
    { id:'bandrani', route:'ouest',  n:'Bandrani',           fee:5.90, d:'48 h' },
    { id:'koni', route:'ouest',      n:'Koni-Djodjo',        fee:5.90, d:'48 h' },
    { id:'mremani', route:'sud',   n:'Mrémani',            fee:6.90, d:'72 h' },
    { id:'moya', route:'sud',      n:'Moya',               fee:7.90, d:'72 h' },
    { id:'pomoni', route:'sud',    n:'Pomoni',             fee:7.90, d:'72 h' },
  ],
  // Tournées de livraison au départ de Mutsamudu
  ROUTES: { centre:'Centre (Mutsamudu – Ouani)', nordest:'Nord-Est (Bambao – Domoni)', ouest:'Ouest (Sima – Bandrani)', sud:'Sud (Mrémani – Pomoni)' },
  SOON: ['Ngazidja (Grande Comore)', 'Mwali (Mohéli)'],
  RELAYS: ['Entrepôt SPEEDZONE — Mutsamudu', 'Point relais — Domoni', 'Point relais — Ouani', 'Point relais — Sima'],
  FREE_DELIVERY_FROM: 60,             // livraison offerte dès (€)
  MONEY_FEES: [ [100, 4.90], [300, 7.90], [700, 12.90], [Infinity, 0.019] ], // ≤ seuil → frais fixe ; au-delà → %
  MONEY_MODE_EXTRA: { cash: 0, mobile: 0, home: 3.00 },
  TOPUP_FEE_PCT: 0.06,
  OPERATORS: ['Opérateur 1', 'Opérateur 2'], // remplacer par les opérateurs partenaires
  TOPUP_AMOUNTS: { credit: [1000, 2500, 5000, 10000, 20000, 50000], data: [1500, 3000, 6000, 12000, 25000, 40000] },
};

const CATS = [
  ['all','Tout'],['packs','Packs'],['epicerie','Épicerie'],['frais','Viandes & frais'],
  ['boissons','Boissons'],['hygiene','Hygiène & maison'],['bebe','Bébé'],['energie','Gaz & énergie']
];
const BG = { packs:'#f1e8d3', epicerie:'#fbe3df', frais:'#ffe9d6', boissons:'#e3edf5', hygiene:'#ede7fb', bebe:'#fdeef5', energie:'#dff2e6' };
const PRODUCTS = [
  { id:'p1', cat:'packs', e:'🧺', n:'Pack Famille Essentiel', u:'Riz 25kg, huile 5L, sucre 5kg, lait x12', p:54.90, old:61.20, stock:true, best:true },
  { id:'p2', cat:'packs', e:'🌙', n:'Pack Ramadan', u:'Dattes, riz, farine, sucre, lait, thé', p:69.00, stock:true },
  { id:'p3', cat:'packs', e:'🎓', n:'Pack Rentrée scolaire', u:'Fournitures + cartable', p:34.50, stock:true },
  { id:'p4', cat:'packs', e:'🍗', n:'Pack Mabawa & Riz', u:'Ailes de poulet 10kg + riz 10kg', p:47.90, stock:true, best:true },
  { id:'e1', cat:'epicerie', e:'🍚', n:'Riz parfumé', u:'Sac 25 kg', p:29.90, stock:true, best:true },
  { id:'e2', cat:'epicerie', e:'🍚', n:'Riz basmati', u:'Sac 5 kg', p:16.50, stock:true },
  { id:'e3', cat:'epicerie', e:'🫒', n:'Huile végétale', u:'Bidon 5 L', p:12.90, stock:true, best:true },
  { id:'e4', cat:'epicerie', e:'🧂', n:'Sucre en poudre', u:'Sac 5 kg', p:6.90, stock:true },
  { id:'e5', cat:'epicerie', e:'🌾', n:'Farine de blé', u:'Sac 10 kg', p:9.80, stock:true },
  { id:'e6', cat:'epicerie', e:'🌽', n:'Farine de maïs', u:'1 kg', p:2.90, stock:false },
  { id:'e7', cat:'epicerie', e:'🥫', n:'Lait concentré sucré', u:'Carton 24 × 390 g', p:24.50, stock:true },
  { id:'e8', cat:'epicerie', e:'🧈', n:'Ghee (beurre clarifié)', u:'Boîte 1 kg', p:6.95, stock:true },
  { id:'e9', cat:'epicerie', e:'🍝', n:'Spaghettis', u:'Carton 20 × 500 g', p:14.20, stock:true },
  { id:'f1', cat:'frais', e:'🍗', n:'Ailes de poulet (mabawa)', u:'Carton 10 kg', p:27.00, stock:true, best:true },
  { id:'f2', cat:'frais', e:'🐟', n:'Poisson frais du jour', u:'2 kg — selon arrivage', p:14.00, stock:true },
  { id:'f3', cat:'frais', e:'🥚', n:'Œufs', u:'Plateau de 30', p:7.50, stock:true },
  { id:'b1', cat:'boissons', e:'💧', n:'Eau minérale', u:'Pack 6 × 1,5 L', p:4.20, stock:true },
  { id:'b2', cat:'boissons', e:'🧃', n:'Jus de fruits', u:'Carton 12 × 1 L', p:13.50, stock:true },
  { id:'b3', cat:'boissons', e:'🍵', n:'Thé noir', u:'Boîte 100 sachets', p:3.90, stock:true },
  { id:'h1', cat:'hygiene', e:'🧼', n:'Savon de ménage', u:'Lot de 10', p:5.90, stock:true },
  { id:'h2', cat:'hygiene', e:'🧴', n:'Lessive en poudre', u:'5 kg', p:11.90, stock:true },
  { id:'h3', cat:'hygiene', e:'🦟', n:'Moustiquaire imprégnée', u:'2 places', p:9.90, stock:true },
  { id:'k1', cat:'bebe', e:'🍼', n:'Lait infantile 2ᵉ âge', u:'Boîte 900 g', p:18.90, stock:true },
  { id:'k2', cat:'bebe', e:'👶', n:'Couches T4', u:'Paquet de 60', p:16.90, stock:true },
  { id:'g1', cat:'energie', e:'🔥', n:'Recharge bouteille de gaz', u:'12,5 kg — échange', p:21.00, stock:true },
  { id:'g2', cat:'energie', e:'🔦', n:'Lampe solaire rechargeable', u:'Avec port USB', p:15.90, stock:true },
];


/* Clés de stockage partagées (prototype : localStorage du navigateur) */
const MARKET_KEY = 'szmarket_v2';   // panier, proches, historique client (commandes, transferts, recharges)
const ADMIN_KEY  = 'szadmin_v1';    // stock entrepôt, livreurs, réglages back-office

/* Stock réel de l'entrepôt de Mutsamudu s'il a été saisi dans le back-office */
function warehouseStock(){ if (window.SZ_STOCK) return window.SZ_STOCK; try { return JSON.parse(localStorage.getItem(ADMIN_KEY)||'null')?.stock || null; } catch(e){ return null; } }
function isInStock(p){ const st = warehouseStock(); return st && p.id in st ? st[p.id] > 0 : p.stock; }
