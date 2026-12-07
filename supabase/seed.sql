-- Données de départ, générées depuis market/shared.js (zones d'Anjouan, relais, catalogue, stock initial).
-- Modifiable ensuite depuis le tableau de bord Supabase ou le back-office.

insert into public.zones (id, name, route, fee, delay, sort) values
  ('mutsamudu', 'Mutsamudu', 'centre', 2.90, '24 h', 0),
  ('mirontsy', 'Mirontsy', 'centre', 2.90, '24 h', 1),
  ('ouani', 'Ouani (aéroport)', 'centre', 3.90, '24 h', 2),
  ('bambao', 'Bambao Mtsanga', 'nordest', 4.90, '48 h', 3),
  ('domoni', 'Domoni', 'nordest', 4.90, '48 h', 4),
  ('tsembehou', 'Tsembéhou', 'nordest', 4.90, '48 h', 5),
  ('sima', 'Sima', 'ouest', 5.90, '48 h', 6),
  ('bandrani', 'Bandrani', 'ouest', 5.90, '48 h', 7),
  ('koni', 'Koni-Djodjo', 'ouest', 5.90, '48 h', 8),
  ('mremani', 'Mrémani', 'sud', 6.90, '72 h', 9),
  ('moya', 'Moya', 'sud', 7.90, '72 h', 10),
  ('pomoni', 'Pomoni', 'sud', 7.90, '72 h', 11)
on conflict (id) do update set name = excluded.name, route = excluded.route, fee = excluded.fee, delay = excluded.delay, sort = excluded.sort;

insert into public.relays (name) values
  ('Entrepôt SPEEDZONE — Mutsamudu'),
  ('Point relais — Domoni'),
  ('Point relais — Ouani'),
  ('Point relais — Sima')
on conflict (name) do nothing;

insert into public.products (id, cat, emoji, name, unit, price, old_price, best, sort) values
  ('p1', 'packs', '🧺', 'Pack Famille Essentiel', 'Riz 25kg, huile 5L, sucre 5kg, lait x12', 54.90, 61.20, true, 0),
  ('p2', 'packs', '🌙', 'Pack Ramadan', 'Dattes, riz, farine, sucre, lait, thé', 69.00, null, false, 1),
  ('p3', 'packs', '🎓', 'Pack Rentrée scolaire', 'Fournitures + cartable', 34.50, null, false, 2),
  ('p4', 'packs', '🍗', 'Pack Mabawa & Riz', 'Ailes de poulet 10kg + riz 10kg', 47.90, null, true, 3),
  ('e1', 'epicerie', '🍚', 'Riz parfumé', 'Sac 25 kg', 29.90, null, true, 4),
  ('e2', 'epicerie', '🍚', 'Riz basmati', 'Sac 5 kg', 16.50, null, false, 5),
  ('e3', 'epicerie', '🫒', 'Huile végétale', 'Bidon 5 L', 12.90, null, true, 6),
  ('e4', 'epicerie', '🧂', 'Sucre en poudre', 'Sac 5 kg', 6.90, null, false, 7),
  ('e5', 'epicerie', '🌾', 'Farine de blé', 'Sac 10 kg', 9.80, null, false, 8),
  ('e6', 'epicerie', '🌽', 'Farine de maïs', '1 kg', 2.90, null, false, 9),
  ('e7', 'epicerie', '🥫', 'Lait concentré sucré', 'Carton 24 × 390 g', 24.50, null, false, 10),
  ('e8', 'epicerie', '🧈', 'Ghee (beurre clarifié)', 'Boîte 1 kg', 6.95, null, false, 11),
  ('e9', 'epicerie', '🍝', 'Spaghettis', 'Carton 20 × 500 g', 14.20, null, false, 12),
  ('f1', 'frais', '🍗', 'Ailes de poulet (mabawa)', 'Carton 10 kg', 27.00, null, true, 13),
  ('f2', 'frais', '🐟', 'Poisson frais du jour', '2 kg — selon arrivage', 14.00, null, false, 14),
  ('f3', 'frais', '🥚', 'Œufs', 'Plateau de 30', 7.50, null, false, 15),
  ('b1', 'boissons', '💧', 'Eau minérale', 'Pack 6 × 1,5 L', 4.20, null, false, 16),
  ('b2', 'boissons', '🧃', 'Jus de fruits', 'Carton 12 × 1 L', 13.50, null, false, 17),
  ('b3', 'boissons', '🍵', 'Thé noir', 'Boîte 100 sachets', 3.90, null, false, 18),
  ('h1', 'hygiene', '🧼', 'Savon de ménage', 'Lot de 10', 5.90, null, false, 19),
  ('h2', 'hygiene', '🧴', 'Lessive en poudre', '5 kg', 11.90, null, false, 20),
  ('h3', 'hygiene', '🦟', 'Moustiquaire imprégnée', '2 places', 9.90, null, false, 21),
  ('k1', 'bebe', '🍼', 'Lait infantile 2ᵉ âge', 'Boîte 900 g', 18.90, null, false, 22),
  ('k2', 'bebe', '👶', 'Couches T4', 'Paquet de 60', 16.90, null, false, 23),
  ('g1', 'energie', '🔥', 'Recharge bouteille de gaz', '12,5 kg — échange', 21.00, null, false, 24),
  ('g2', 'energie', '🔦', 'Lampe solaire rechargeable', 'Avec port USB', 15.90, null, false, 25)
on conflict (id) do update set cat = excluded.cat, emoji = excluded.emoji, name = excluded.name, unit = excluded.unit,
  price = excluded.price, old_price = excluded.old_price, best = excluded.best, sort = excluded.sort;

-- Stock initial à 0 : saisir la vraie réception du premier conteneur dans le back-office (Stock → Réception conteneur).
insert into public.stock (product_id, qty) select id, 0 from public.products on conflict do nothing;

insert into public.settings (key, value) values
  ('free_delivery_from', '60'),
  ('kmf_per_eur', '491.96775'),
  ('island', '"Ndzuani (Anjouan)"'),
  ('low_stock_default', '5')
on conflict (key) do nothing;
