#!/bin/bash
D=${PGHOST:-/tmp}
PS="psql -h $D -p ${PGPORT:-5432} -U postgres -d ${PGDATABASE:-sz_test} -tA -v ON_ERROR_STOP=1 -q"
pass=0; fail=0
uid(){ $PS -c "select id from auth.users where email='$1'"; }
# as <who> <expect ok|err> <description> <sql>
as(){ local who=$1 exp=$2 desc=$3 sql=$4 role=authenticated sub=""
  case $who in anon) role=anon;; service) role=service_role;; *) sub=$(uid $who);; esac
  out=$($PS -c "begin; set local role $role; select set_config('request.jwt.claim.sub','$sub',true), set_config('request.jwt.claim.role','$role',true);
$sql
commit;" 2>&1); rc=$?
  if { [ $exp = ok ] && [ $rc = 0 ]; } || { [ $exp = err ] && [ $rc != 0 ]; }; then pass=$((pass+1)); echo "  ✓ $desc"; [ $exp = err ] && echo "      ↳ $(echo "$out" | grep -m1 -E "ERROR|exception" | sed "s/^.*ERROR: *//")"; [ -n "$SHOW" ] && echo "    → $out"
  else fail=$((fail+1)); echo "  ✗ $desc  (attendu $exp)"; echo "    $out" | head -3; fi
  LAST="$out"; }
$PS -c "select set_config('request.jwt.claim.role','service_role',false); insert into auth.users(email) values ('a@x'),('b@x'),('admin@x'),('prep@x'),('liv@x'),('caisse@x');
update public.profiles p set role = r.role::public.app_role from (values ('admin@x','admin'),('prep@x','preparateur'),('liv@x','livreur'),('caisse@x','caissier')) r(e,role), auth.users u where u.email=r.e and u.id=p.id;
update public.stock set qty = 10;" >/dev/null || { echo "INSTALLATION DES DONNÉES DE TEST ÉCHOUÉE"; exit 1; }

A=$(uid a@x); B=$(uid b@x)
echo "Profils et rôles"
as a@x err "un client ne peut pas se donner le rôle admin" "update profiles set role='admin' where id=auth.uid();"
as a@x ok  "un client peut modifier son nom" "update profiles set full_name='Ali' where id=auth.uid();"
as admin@x ok "l'admin peut changer un rôle" "update profiles set role='livreur' where id='$B'; update profiles set role='client' where id='$B';"

echo "Catalogue"
as anon ok "un visiteur lit le catalogue" "select count(*) from products;"
as a@x err "un client ne peut pas changer un prix" "do \$\$ begin update products set price=0.01 where id='e1'; if not found then raise exception 'bloqué'; end if; end \$\$;"
as a@x err "un client ne peut pas modifier le stock" "do \$\$ begin update stock set qty=999; if not found then raise exception 'bloqué'; end if; end \$\$;"

echo "Proches"
as a@x ok "un client ajoute un proche" "insert into recipients(name,phone,zone,landmark) values ('Maman','+269 3321122','mutsamudu','Habomo');"
as b@x ok "un autre client ne voit pas ce proche" "do \$\$ begin if (select count(*) from recipients)<>0 then raise exception 'fuite'; end if; end \$\$;"
as b@x err "un client ne peut pas créer un proche au nom d'un autre" "insert into recipients(owner,name,phone,zone) values ('$A','X','+2693000000','mutsamudu');"

echo "Commandes"
as a@x err "un client ne peut pas créer une commande lui-même (prix calculé côté serveur)" "insert into orders(customer,to_name,to_phone,zone,mode,subtotal,total) values (auth.uid(),'M','+269','mutsamudu','home',1,1);"
as service ok "le serveur crée la commande (en attente de paiement)" "insert into orders(id,customer,to_name,to_phone,zone,mode,subtotal,delivery_fee,total) values ('11111111-1111-1111-1111-111111111111','$A','Maman','+269 3321122','mutsamudu','home',59.80,2.90,62.70); insert into order_lines values ('11111111-1111-1111-1111-111111111111','e1',2,29.90);"
as prep@x err "l'équipe ne peut pas traiter une commande non payée" "update orders set ready=true where id='11111111-1111-1111-1111-111111111111';"
as service ok "le webhook Stripe marque la commande payée" "update orders set payment_status='paid', paid_at=now() where id='11111111-1111-1111-1111-111111111111';"
as a@x ok "le client voit sa commande et ses lignes" "do \$\$ begin if (select count(*) from orders)<>1 or (select count(*) from order_lines)<>1 then raise exception 'non visible'; end if; end \$\$;"
as b@x ok "un autre client ne voit rien" "do \$\$ begin if (select count(*) from orders)+(select count(*) from order_lines)<>0 then raise exception 'fuite'; end if; end \$\$;"
as anon ok "un visiteur ne voit aucune commande" "do \$\$ begin if (select count(*) from orders)<>0 then raise exception 'fuite'; end if; end \$\$;"
as a@x err "un client ne peut pas changer le statut de sa commande" "do \$\$ begin update orders set status=3; if not found then raise exception 'bloqué'; end if; end \$\$;"
as a@x err "un client ne peut pas lancer la préparation" "select * from start_preparation(null);"
as caisse@x err "un caissier ne peut pas lancer la préparation" "select * from start_preparation(null);"
as prep@x ok "le préparateur lance la préparation" "select * from start_preparation(null);"
as prep@x ok "…et le stock a baissé de 2 (10 → 8)" "do \$\$ begin if (select qty from stock where product_id='e1')<>8 then raise exception 'stock faux'; end if; end \$\$;"
as prep@x err "l'équipe ne peut pas modifier le montant payé" "update orders set total=1 where id='11111111-1111-1111-1111-111111111111';"
as prep@x err "l'équipe ne peut pas modifier le statut de paiement" "update orders set payment_status='refunded' where id='11111111-1111-1111-1111-111111111111';"
as prep@x ok "le préparateur marque la commande prête" "update orders set ready=true, ready_at=now() where id='11111111-1111-1111-1111-111111111111';"
as liv@x err "on ne peut pas annuler par une simple mise à jour (il faut remettre en stock)" "update orders set status=-1 where id='11111111-1111-1111-1111-111111111111';"
as prep@x ok "annulation via cancel_order" "select cancel_order('11111111-1111-1111-1111-111111111111','test');"
as prep@x ok "…et le stock est revenu à 10" "do \$\$ begin if (select qty from stock where product_id='e1')<>10 then raise exception 'stock faux'; end if; end \$\$;"
as prep@x err "une commande annulée ne peut pas l'être deux fois" "select cancel_order('11111111-1111-1111-1111-111111111111','x');"
as service ok "deuxième commande payée" "insert into orders(id,customer,to_name,to_phone,zone,mode,subtotal,total,payment_status) values ('22222222-2222-2222-2222-222222222222','$A','Maman','+269 3321122','domoni','home',12.9,17.8,'paid'); insert into order_lines values ('22222222-2222-2222-2222-222222222222','e3',1,12.90);"
as prep@x ok "préparation ciblée sur une commande" "select * from start_preparation(array['22222222-2222-2222-2222-222222222222']::uuid[]);"
as liv@x ok "le livreur part en tournée" "update orders set status=2, driver='Anli', out_at=now() where id='22222222-2222-2222-2222-222222222222';"
as liv@x ok "le livreur dépose la photo de remise" "insert into storage.objects(bucket_id,name) values ('proofs','22222222-2222-2222-2222-222222222222/1.jpg');"
as liv@x ok "le livreur confirme la remise" "update orders set status=3, proof_path='22222222-2222-2222-2222-222222222222/1.jpg', proof_receiver='Maman', proof_at=now() where id='22222222-2222-2222-2222-222222222222';"
as a@x ok "le client voit la photo de SA commande" "do \$\$ begin if (select count(*) from storage.objects where bucket_id='proofs')<>1 then raise exception 'non visible'; end if; end \$\$;"
as b@x ok "un autre client ne voit pas la photo" "do \$\$ begin if (select count(*) from storage.objects)<>0 then raise exception 'fuite'; end if; end \$\$;"
as a@x err "un client ne peut pas déposer de photo" "insert into storage.objects(bucket_id,name) values ('proofs','x/1.jpg');"

echo "Stock"
as prep@x ok "réception conteneur (+30)" "select move_stock('e1',30,'Réception MSKU1');"
as liv@x err "un livreur ne peut pas modifier le stock" "select move_stock('e1',5,'x');"
as liv@x ok "l'équipe lit l'historique des mouvements" "do \$\$ begin if (select count(*) from stock_moves)<4 then raise exception 'manque'; end if; end \$\$;"
as a@x ok "un client ne lit pas l'historique de stock" "do \$\$ begin if (select count(*) from stock_moves)<>0 then raise exception 'fuite'; end if; end \$\$;"

echo "Transferts"
as service ok "le partenaire enregistre un transfert" "insert into transfers(id,ref,customer,to_name,to_phone,zone,amount_eur,fee_eur,kmf,mode,code) values ('33333333-3333-3333-3333-333333333333','TRF-1','$A','Maman','+269 3321122','mutsamudu',150,7.9,73795,'Retrait en agence','482913');"
as a@x err "le code n'est pas lisible directement dans la table" "select code from transfers;"
SHOW=1 as a@x ok "l'expéditeur lit son code via my_transfers()" "select code from my_transfers();"; SHOW=
as b@x ok "un autre client ne voit pas le transfert" "do \$\$ begin if (select count(*) from my_transfers())+(select count(*) from transfers)<>0 then raise exception 'fuite'; end if; end \$\$;"
as caisse@x ok "le caissier voit la liste (sans les codes)" "select ref, kmf from transfers where status=1;"
as caisse@x err "le caissier ne peut pas lire les codes" "select code from transfers;"
as liv@x ok "un livreur ne voit pas les transferts" "do \$\$ begin if (select count(*) from transfers)<>0 then raise exception 'fuite'; end if; end \$\$;"
as caisse@x err "paiement refusé avec un mauvais code" "select pay_transfer('33333333-3333-3333-3333-333333333333','000000','CNI 12345');"
as caisse@x err "paiement refusé sans pièce d'identité" "select pay_transfer('33333333-3333-3333-3333-333333333333','482913','');"
as liv@x err "un livreur ne peut pas payer un transfert" "select pay_transfer('33333333-3333-3333-3333-333333333333','482913','CNI 12345');"
as caisse@x ok "paiement avec le bon code et la pièce" "select pay_transfer('33333333-3333-3333-3333-333333333333','482913','CNI 12345');"
as caisse@x err "un transfert ne peut pas être payé deux fois" "select pay_transfer('33333333-3333-3333-3333-333333333333','482913','CNI 12345');"
as liv@x ok "find_transfer_by_code ne renvoie rien à un non-caissier" "do \$\$ begin if (select count(*) from find_transfer_by_code('482913'))<>0 then raise exception 'fuite'; end if; end \$\$;"

echo "Installation"
if $PS -c "update public.profiles set role='admin' where id='$B'; update public.profiles set role='client' where id='$B';" >/dev/null 2>&1; then pass=$((pass+1)); echo "  ✓ l'éditeur SQL (connexion directe, sans jeton) peut nommer le premier admin"; else fail=$((fail+1)); echo "  ✗ l'éditeur SQL ne peut pas nommer d'admin"; fi

echo; echo "Résultat : $pass réussis, $fail échoués"; [ $fail = 0 ]
