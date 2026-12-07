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
