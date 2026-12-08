-- SPEEDZONE — installation complète de la base (à coller dans Supabase → SQL Editor → Run)
-- Généré à partir de migrations/*.sql et seed.sql. À exécuter UNE SEULE FOIS sur un projet neuf.

-- ===== migrations/20261207000001_schema.sql =====
-- =====================================================================
-- SPEEDZONE Market — schéma de base de données (Supabase / PostgreSQL)
-- Appli client (diaspora) + back-office de l'entrepôt de Mutsamudu.
--
-- Principes de sécurité :
--  * Row Level Security (RLS) activée sur toutes les tables.
--  * Un client ne voit que SES proches, SES commandes, SES transferts.
--  * Un client ne peut PAS créer une commande directement : la commande et
--    son prix sont calculés côté serveur par la fonction `create-checkout`
--    (clé service), ce qui empêche toute modification de prix.
--  * Le paiement n'est marqué « payé » que par le webhook Stripe signé.
--  * Les opérations sensibles du back-office (stock, paiement d'un transfert)
--    passent par des fonctions SQL qui vérifient le rôle de l'employé.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
-- Rôles et profils
-- ---------------------------------------------------------------------
create type public.app_role as enum ('client', 'admin', 'preparateur', 'livreur', 'caissier');

create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  role        public.app_role not null default 'client',
  full_name   text not null default '',
  phone       text not null default '',
  created_at  timestamptz not null default now()
);

-- Profil créé automatiquement à l'inscription (toujours avec le rôle « client »).
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', ''));
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Rôle de l'utilisateur connecté.
create function public.current_role_name() returns public.app_role
language sql stable security definer set search_path = public as $$
  select coalesce((select role from public.profiles where id = auth.uid()), 'client'::public.app_role)
$$;

create function public.is_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select public.current_role_name() <> 'client'
$$;

-- Vrai si l'utilisateur a l'un des rôles donnés (l'admin a tous les droits).
create function public.has_role(roles public.app_role[]) returns boolean
language sql stable security definer set search_path = public as $$
  select public.current_role_name() = 'admin' or public.current_role_name() = any(roles)
$$;

-- Un utilisateur ne peut pas s'attribuer un rôle : seul un admin le peut.
-- Seules les requêtes venant de l'appli (rôles anon / authenticated) sont
-- contrôlées : le serveur (service_role) et l'éditeur SQL de Supabase
-- (connexion directe, sans jeton) restent libres, ce qui permet de nommer
-- le premier administrateur.
create function public.protect_role() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.role is distinct from old.role
     and coalesce(auth.role(), '') in ('anon', 'authenticated')
     and not public.has_role(array[]::public.app_role[]) then
    raise exception 'Seul un administrateur peut changer un rôle';
  end if;
  return new;
end $$;

create trigger profiles_protect_role
  before update on public.profiles
  for each row execute function public.protect_role();

-- ---------------------------------------------------------------------
-- Catalogue, zones de livraison, points relais, réglages
-- ---------------------------------------------------------------------
create table public.zones (
  id      text primary key,
  name    text not null,
  route   text not null check (route in ('centre', 'nordest', 'ouest', 'sud')),
  fee     numeric(8,2) not null check (fee >= 0),
  delay   text not null,
  active  boolean not null default true,
  sort    int not null default 0
);

create table public.relays (
  id      serial primary key,
  name    text not null unique,
  active  boolean not null default true
);

create table public.products (
  id         text primary key,
  cat        text not null,
  emoji      text not null default '',
  name       text not null,
  unit       text not null default '',
  price      numeric(10,2) not null check (price > 0),
  old_price  numeric(10,2),
  best       boolean not null default false,
  active     boolean not null default true,
  sort       int not null default 0
);

create table public.stock (
  product_id  text primary key references public.products(id) on delete cascade,
  qty         int not null default 0,
  low         int not null default 5
);

create table public.stock_moves (
  id          bigserial primary key,
  product_id  text not null references public.products(id) on delete cascade,
  delta       int not null,
  reason      text not null,
  by_user     uuid default auth.uid(),
  at          timestamptz not null default now()
);

create table public.settings (
  key    text primary key,
  value  jsonb not null
);

-- ---------------------------------------------------------------------
-- Proches (bénéficiaires) des clients
-- ---------------------------------------------------------------------
create table public.recipients (
  id          uuid primary key default gen_random_uuid(),
  owner       uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name        text not null check (length(name) between 2 and 80),
  phone       text not null check (length(phone) between 7 and 20),
  zone        text not null references public.zones(id),
  landmark    text not null default '' check (length(landmark) <= 160),
  created_at  timestamptz not null default now()
);
create index on public.recipients (owner);

-- ---------------------------------------------------------------------
-- Livreurs
-- ---------------------------------------------------------------------
create table public.drivers (
  id       uuid primary key default gen_random_uuid(),
  name     text not null,
  phone    text not null default '',
  vehicle  text not null default 'Moto',
  active   boolean not null default true,
  user_id  uuid references auth.users(id) on delete set null
);

-- ---------------------------------------------------------------------
-- Commandes de courses
--   status : -1 annulée · 0 nouvelle · 1 en préparation (ready = prête)
--            2 en route / au relais · 3 livrée / retirée
-- ---------------------------------------------------------------------
create sequence public.order_ref_seq start 1001;

create table public.orders (
  id              uuid primary key default gen_random_uuid(),
  ref             text not null unique default ('CMD-' || nextval('public.order_ref_seq')),
  customer        uuid not null references auth.users(id) on delete restrict,
  recipient_id    uuid references public.recipients(id) on delete set null,
  to_name         text not null,
  to_phone        text not null,
  zone            text references public.zones(id),
  landmark        text not null default '',
  mode            text not null check (mode in ('home', 'relay')),
  relay           text,
  msg             text not null default '' check (length(msg) <= 200),
  subtotal        numeric(10,2) not null,
  delivery_fee    numeric(10,2) not null default 0,
  total           numeric(10,2) not null,
  payment_status  text not null default 'pending' check (payment_status in ('pending', 'paid', 'failed', 'refunded')),
  stripe_session  text unique,
  paid_at         timestamptz,
  status          smallint not null default 0 check (status between -1 and 3),
  ready           boolean not null default false,
  driver          text,
  prep_at         timestamptz,
  ready_at        timestamptz,
  out_at          timestamptz,
  proof_path      text,
  proof_receiver  text,
  proof_at        timestamptz,
  note            text,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  check (mode = 'home' or relay is not null)
);
create index on public.orders (customer, created_at desc);
create index on public.orders (status) where payment_status = 'paid';

create table public.order_lines (
  order_id    uuid not null references public.orders(id) on delete cascade,
  product_id  text not null references public.products(id),
  qty         int not null check (qty between 1 and 50),
  unit_price  numeric(10,2) not null,
  primary key (order_id, product_id)
);

create function public.touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;
create trigger orders_touch before update on public.orders
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- Transferts d'argent
-- Créés uniquement par l'intégration du partenaire agréé (clé service).
-- Le back-office ne fait que le versement au guichet de Mutsamudu.
-- ---------------------------------------------------------------------
create table public.transfers (
  id          uuid primary key default gen_random_uuid(),
  ref         text not null unique,
  customer    uuid references auth.users(id) on delete set null,
  to_name     text not null,
  to_phone    text not null,
  zone        text references public.zones(id),
  amount_eur  numeric(10,2) not null,
  fee_eur     numeric(10,2) not null default 0,
  kmf         numeric(12,0) not null,
  mode        text not null,
  reason      text not null default '',
  code        text not null check (code ~ '^[0-9]{6}$'),
  status      smallint not null default 1 check (status in (-1, 1, 3)),
  paid_at     timestamptz,
  paid_by     uuid references auth.users(id),
  paid_id_doc text,
  created_at  timestamptz not null default now()
);

-- =====================================================================
-- ROW LEVEL SECURITY
-- =====================================================================
alter table public.profiles     enable row level security;
alter table public.zones        enable row level security;
alter table public.relays       enable row level security;
alter table public.products     enable row level security;
alter table public.stock        enable row level security;
alter table public.stock_moves  enable row level security;
alter table public.settings     enable row level security;
alter table public.recipients   enable row level security;
alter table public.drivers      enable row level security;
alter table public.orders       enable row level security;
alter table public.order_lines  enable row level security;
alter table public.transfers    enable row level security;

-- Accès de l'API aux tables, donné explicitement : l'installation fonctionne même
-- si l'option « Accorder automatiquement l'accès API aux nouvelles tables » est
-- décochée à la création du projet. Ce sont les règles RLS ci-dessous qui
-- limitent ensuite ce que chacun peut voir ou modifier.
grant usage on schema public to anon, authenticated, service_role;
grant select, insert, update, delete on all tables in schema public to anon, authenticated, service_role;
grant usage, select on all sequences in schema public to anon, authenticated, service_role;

-- Profils
create policy "profil : lire le sien, ou tout pour l'équipe" on public.profiles
  for select using (id = auth.uid() or public.is_staff());
create policy "profil : modifier le sien, ou tout pour l'admin" on public.profiles
  for update using (id = auth.uid() or public.has_role(array[]::public.app_role[]));

-- Catalogue public (lisible sans compte)
create policy "zones lisibles"     on public.zones     for select using (true);
create policy "relais lisibles"    on public.relays    for select using (true);
create policy "produits lisibles"  on public.products  for select using (true);
create policy "stock lisible"      on public.stock     for select using (true);
create policy "réglages lisibles"  on public.settings  for select using (true);

create policy "zones : admin"     on public.zones     for all using (public.has_role(array[]::public.app_role[])) with check (public.has_role(array[]::public.app_role[]));
create policy "relais : admin"    on public.relays    for all using (public.has_role(array[]::public.app_role[])) with check (public.has_role(array[]::public.app_role[]));
create policy "produits : admin"  on public.products  for all using (public.has_role(array[]::public.app_role[])) with check (public.has_role(array[]::public.app_role[]));
create policy "réglages : admin"  on public.settings  for all using (public.has_role(array[]::public.app_role[])) with check (public.has_role(array[]::public.app_role[]));
-- Le stock ne se modifie que par la fonction move_stock / start_preparation.

create policy "mouvements : équipe" on public.stock_moves for select using (public.is_staff());

-- Proches
create policy "proches : les siens" on public.recipients
  for all using (owner = auth.uid()) with check (owner = auth.uid());
create policy "proches : lecture équipe" on public.recipients
  for select using (public.is_staff());

-- Livreurs
create policy "livreurs : lecture équipe" on public.drivers for select using (public.is_staff());
create policy "livreurs : admin" on public.drivers for all
  using (public.has_role(array[]::public.app_role[])) with check (public.has_role(array[]::public.app_role[]));

-- Commandes : lecture par le client propriétaire ou l'équipe.
-- Aucune insertion côté client (faite par la fonction serveur create-checkout).
create policy "commandes : les siennes" on public.orders
  for select using (customer = auth.uid());
create policy "commandes : lecture équipe" on public.orders
  for select using (public.is_staff());
create policy "commandes : suivi par l'équipe" on public.orders
  for update using (public.has_role(array['preparateur', 'livreur']::public.app_role[]))
  with check (public.has_role(array['preparateur', 'livreur']::public.app_role[]));

create policy "lignes : celles de ses commandes" on public.order_lines
  for select using (exists (select 1 from public.orders o where o.id = order_id and o.customer = auth.uid()));
create policy "lignes : lecture équipe" on public.order_lines
  for select using (public.is_staff());

-- Transferts
create policy "transferts : les siens" on public.transfers
  for select using (customer = auth.uid());
create policy "transferts : lecture caisse" on public.transfers
  for select using (public.has_role(array['caissier']::public.app_role[]));

-- L'équipe ne peut modifier que les colonnes de suivi d'une commande
-- (pas le prix, le client, ni le statut de paiement).
create function public.orders_staff_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(auth.role(), '') not in ('anon', 'authenticated') then return new; end if;
  if new.customer is distinct from old.customer or new.total is distinct from old.total
     or new.subtotal is distinct from old.subtotal or new.delivery_fee is distinct from old.delivery_fee
     or new.payment_status is distinct from old.payment_status or new.stripe_session is distinct from old.stripe_session
     or new.to_name is distinct from old.to_name or new.to_phone is distinct from old.to_phone
     or new.ref is distinct from old.ref then
    raise exception 'Champ non modifiable depuis le back-office';
  end if;
  if old.payment_status <> 'paid' then
    raise exception 'Commande non payée';
  end if;
  -- L'annulation passe par cancel_order (remise en stock).
  if new.status = -1 and old.status <> -1 and current_setting('speedzone.cancelling', true) is distinct from 'on' then
    raise exception 'Utiliser cancel_order pour annuler';
  end if;
  return new;
end $$;
create trigger orders_staff_guard before update on public.orders
  for each row execute function public.orders_staff_guard();

-- =====================================================================
-- FONCTIONS DU BACK-OFFICE
-- =====================================================================

-- Mouvement de stock manuel (ajustement, inventaire, réception conteneur).
create function public.move_stock(p_product text, p_delta int, p_reason text)
returns int language plpgsql security definer set search_path = public as $$
declare v_qty int;
begin
  if not public.has_role(array['preparateur']::public.app_role[]) then
    raise exception 'Accès refusé';
  end if;
  insert into public.stock (product_id, qty) values (p_product, 0) on conflict do nothing;
  update public.stock set qty = qty + p_delta where product_id = p_product returning qty into v_qty;
  insert into public.stock_moves (product_id, delta, reason) values (p_product, p_delta, left(p_reason, 120));
  return v_qty;
end $$;

-- Lance la préparation des commandes payées et nouvelles ; décrémente le stock.
-- Renvoie les produits passés en stock négatif.
create function public.start_preparation(p_orders uuid[] default null)
returns table (product_id text, name text, qty int)
language plpgsql security definer set search_path = public as $$
declare o record; l record;
begin
  if not public.has_role(array['preparateur']::public.app_role[]) then
    raise exception 'Accès refusé';
  end if;
  for o in
    select id, ref from public.orders
    where status = 0 and payment_status = 'paid'
      and (p_orders is null or id = any(p_orders))
    for update
  loop
    update public.orders set status = 1, prep_at = now() where id = o.id;
    for l in select ol.product_id, ol.qty from public.order_lines ol where ol.order_id = o.id loop
      insert into public.stock (product_id, qty) values (l.product_id, 0) on conflict do nothing;
      update public.stock set qty = stock.qty - l.qty where stock.product_id = l.product_id;
      insert into public.stock_moves (product_id, delta, reason) values (l.product_id, -l.qty, 'Préparation ' || o.ref);
    end loop;
  end loop;
  return query
    select s.product_id, p.name, s.qty from public.stock s join public.products p on p.id = s.product_id
    where s.qty < 0;
end $$;

-- Annule une commande (remet en stock si déjà en préparation).
-- Le remboursement Stripe se fait depuis le tableau de bord Stripe.
create function public.cancel_order(p_order uuid, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare o record; l record;
begin
  if not public.has_role(array['preparateur']::public.app_role[]) then
    raise exception 'Accès refusé';
  end if;
  select * into o from public.orders where id = p_order for update;
  if not found or o.status not in (0, 1) then
    raise exception 'Commande non annulable';
  end if;
  if o.status = 1 then
    for l in select product_id, qty from public.order_lines where order_id = o.id loop
      update public.stock set qty = qty + l.qty where product_id = l.product_id;
      insert into public.stock_moves (product_id, delta, reason) values (l.product_id, l.qty, 'Annulation ' || o.ref);
    end loop;
  end if;
  perform set_config('speedzone.cancelling', 'on', true);
  update public.orders set status = -1, note = 'Annulée : ' || left(p_reason, 160) where id = o.id;
end $$;

-- Paiement d'un transfert au guichet : vérification du code côté serveur.
create function public.pay_transfer(p_transfer uuid, p_code text, p_id_doc text)
returns void language plpgsql security definer set search_path = public as $$
declare t record;
begin
  if not public.has_role(array['caissier']::public.app_role[]) then
    raise exception 'Accès refusé';
  end if;
  select * into t from public.transfers where id = p_transfer for update;
  if not found then raise exception 'Transfert introuvable'; end if;
  if t.status = 3 then raise exception 'Transfert déjà payé'; end if;
  if t.status <> 1 then raise exception 'Transfert non payable'; end if;
  if t.code <> p_code then raise exception 'Code incorrect'; end if;
  if length(trim(coalesce(p_id_doc, ''))) < 4 then raise exception 'Pièce d''identité requise'; end if;
  update public.transfers
     set status = 3, paid_at = now(), paid_by = auth.uid(), paid_id_doc = left(p_id_doc, 80)
   where id = t.id;
end $$;

-- Recherche d'un transfert par code (sans exposer les autres codes).
create function public.find_transfer_by_code(p_code text)
returns setof public.transfers language sql stable security definer set search_path = public as $$
  select * from public.transfers
  where code = p_code and public.has_role(array['caissier']::public.app_role[])
  limit 1
$$;

-- Les fonctions ne sont pas exécutables par les visiteurs anonymes.
revoke execute on function public.move_stock(text, int, text)         from public, anon;
revoke execute on function public.start_preparation(uuid[])            from public, anon;
revoke execute on function public.cancel_order(uuid, text)             from public, anon;
revoke execute on function public.pay_transfer(uuid, text, text)       from public, anon;
revoke execute on function public.find_transfer_by_code(text)          from public, anon;
grant  execute on function public.move_stock(text, int, text)         to authenticated;
grant  execute on function public.start_preparation(uuid[])            to authenticated;
grant  execute on function public.cancel_order(uuid, text)             to authenticated;
grant  execute on function public.pay_transfer(uuid, text, text)       to authenticated;
grant  execute on function public.find_transfer_by_code(text)          to authenticated;

-- Le code de retrait n'est jamais lisible directement dans la table :
--  * le client qui a envoyé l'argent le lit via my_transfers() ;
--  * le caissier ne le voit pas dans la liste, il le saisit (find_transfer_by_code / pay_transfer).
revoke select on public.transfers from anon, authenticated;
grant select (id, ref, customer, to_name, to_phone, zone, amount_eur, fee_eur, kmf, mode, reason,
              status, paid_at, created_at) on public.transfers to authenticated;

create function public.my_transfers()
returns setof public.transfers language sql stable security definer set search_path = public as $$
  select * from public.transfers where customer = auth.uid() order by created_at desc
$$;
revoke execute on function public.my_transfers() from public, anon;
grant  execute on function public.my_transfers() to authenticated;

-- Temps réel : le client voit son statut changer sans recharger.
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.orders, public.transfers, public.stock;
  end if;
end $$;

-- ===== migrations/20261207000002_storage.sql =====
-- Photos de remise : bucket privé « proofs ».
-- Chemin des fichiers : <id de la commande>/<horodatage>.jpg
--  * l'équipe (livreurs, préparateurs, admin) peut déposer et lire ;
--  * le client ne lit que les photos de SES commandes (via une URL signée).

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('proofs', 'proofs', false, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy "photos : dépôt par l'équipe" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'proofs' and public.has_role(array['preparateur', 'livreur']::public.app_role[]));

create policy "photos : lecture équipe" on storage.objects
  for select to authenticated
  using (bucket_id = 'proofs' and public.is_staff());

create policy "photos : lecture par le client de la commande" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'proofs'
    and exists (
      select 1 from public.orders o
      where o.id::text = (storage.foldername(name))[1] and o.customer = auth.uid()
    )
  );

-- ===== seed.sql =====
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

