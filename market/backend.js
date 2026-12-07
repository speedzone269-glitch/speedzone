/* =========================================================
   SPEEDZONE Market — accès au serveur (Supabase)
   Utilisé par l'appli client (index.html) et le back-office (admin.html).
   Si config.js est vide, SZ.remote = false et les applis restent en mode démo.

   Les données du serveur sont converties au même format que celui du mode
   démo, pour que l'affichage soit identique dans les deux modes.
   ========================================================= */
const SZ = (() => {
  const cfg = window.SZ_CONFIG || {};
  const remote = !!(cfg.supabaseUrl && cfg.supabaseAnonKey);
  let sb = null;

  const ready = !remote ? Promise.resolve() : new Promise((resolve, reject) => {
    const s = document.createElement('script');
    s.src = 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2';
    s.onload = () => { sb = window.supabase.createClient(cfg.supabaseUrl, cfg.supabaseAnonKey); resolve(); };
    s.onerror = () => reject(new Error('Connexion au serveur impossible'));
    document.head.appendChild(s);
  });

  const ok = ({ data, error }) => { if (error) throw new Error(error.message); return data; };
  const ts = v => v ? Date.parse(v) : null;

  /* ---------- Catalogue (zones, relais, produits, stock, réglages) ---------- */
  async function loadCatalog(){
    const [zones, relays, products, stock, settings] = await Promise.all([
      sb.from('zones').select('*').eq('active', true).order('sort').then(ok),
      sb.from('relays').select('name').eq('active', true).order('id').then(ok),
      sb.from('products').select('*').eq('active', true).order('sort').then(ok),
      sb.from('stock').select('product_id, qty, low').then(ok),
      sb.from('settings').select('key, value').then(ok),
    ]);
    // On remplace le contenu des structures de shared.js (mêmes noms de champs).
    CONFIG.ZONES.splice(0, CONFIG.ZONES.length, ...zones.map(z => ({ id:z.id, route:z.route, n:z.name, fee:+z.fee, d:z.delay })));
    CONFIG.RELAYS.splice(0, CONFIG.RELAYS.length, ...relays.map(r => r.name));
    PRODUCTS.splice(0, PRODUCTS.length, ...products.map(p => ({
      id:p.id, cat:p.cat, e:p.emoji, n:p.name, u:p.unit, p:+p.price, old:p.old_price ? +p.old_price : undefined, best:p.best, stock:true,
    })));
    window.SZ_STOCK = Object.fromEntries(stock.map(s => [s.product_id, s.qty]));
    window.SZ_LOW = Object.fromEntries(stock.map(s => [s.product_id, s.low]));
    const set = Object.fromEntries(settings.map(s => [s.key, s.value]));
    if (set.free_delivery_from != null) CONFIG.FREE_DELIVERY_FROM = +set.free_delivery_from;
    if (set.kmf_per_eur != null) CONFIG.KMF_PER_EUR = +set.kmf_per_eur;
    if (set.island) CONFIG.ISLAND = set.island;
    return set;
  }

  /* ---------- Comptes ---------- */
  const session = async () => (await sb.auth.getSession()).data.session;
  const onAuth = cb => sb.auth.onAuthStateChange((_e, s) => cb(s));
  const signInEmail = email => sb.auth.signInWithOtp({ email, options: { emailRedirectTo: location.origin + location.pathname } }).then(ok);
  const signInPassword = (email, password) => sb.auth.signInWithPassword({ email, password }).then(ok);
  const signOut = () => sb.auth.signOut();
  async function profile(){
    const s = await session(); if (!s) return null;
    const p = await sb.from('profiles').select('*').eq('id', s.user.id).single().then(ok);
    return { ...p, email: s.user.email };
  }

  /* ---------- Conversions serveur → format des applis ---------- */
  async function signedUrls(paths){
    if (!paths.length) return {};
    const { data } = await sb.storage.from('proofs').createSignedUrls(paths, 3600);
    return Object.fromEntries((data || []).filter(d => d.signedUrl).map(d => [d.path, d.signedUrl]));
  }
  function mapOrder(o, urls){
    const lines = (o.order_lines || []).map(l => ({ id:l.product_id, q:l.qty, p:+l.unit_price }));
    const zone = CONFIG.ZONES.find(z => z.id === o.zone);
    return {
      id:o.id, type:'order', ref:o.ref, date:ts(o.created_at), total:+o.total,
      to:o.to_name, phone:o.to_phone, island:CONFIG.ISLAND, zone:o.zone, city:o.landmark,
      mode:o.mode, relay:o.relay, place: o.mode === 'relay' ? o.relay : (zone ? zone.n : ''),
      msg:o.msg, lines, items: lines.map(l => `${l.q}× ${PRODUCTS.find(p => p.id === l.id)?.n || l.id}`),
      payment:o.payment_status, status:o.status, ready:o.ready, driver:o.driver, note:o.note,
      prepAt:ts(o.prep_at), readyAt:ts(o.ready_at), outAt:ts(o.out_at), paidAt:null,
      proof: o.proof_at ? { photo: urls[o.proof_path] || null, receiver:o.proof_receiver, at:ts(o.proof_at) } : null,
    };
  }
  function mapTransfer(t){
    return {
      id:t.id, type:'money', ref:t.ref, date:ts(t.created_at), total:+t.amount_eur + +t.fee_eur,
      to:t.to_name, phone:t.to_phone, island:CONFIG.ISLAND, zone:t.zone, kmf:+t.kmf, mode:t.mode,
      reason:t.reason, code:t.code, status:t.status, paidAt:ts(t.paid_at),
    };
  }
  const ORDER_SELECT = '*, order_lines(product_id, qty, unit_price)';

  /* ---------- Côté client (diaspora) ---------- */
  async function myRecipients(){
    const rows = await sb.from('recipients').select('*').order('created_at').then(ok);
    return rows.map(r => ({ id:r.id, name:r.name, phone:r.phone, island:CONFIG.ISLAND, zone:r.zone, city:r.landmark }));
  }
  async function addRecipient(r){
    const row = await sb.from('recipients').insert({ name:r.name, phone:r.phone, zone:r.zone, landmark:r.city || '' }).select().single().then(ok);
    return { id:row.id, name:row.name, phone:row.phone, island:CONFIG.ISLAND, zone:row.zone, city:row.landmark };
  }
  async function myHistory(){
    const s = await session(); if (!s) return [];
    const [orders, transfers] = await Promise.all([
      sb.from('orders').select(ORDER_SELECT).eq('customer', s.user.id).neq('payment_status', 'failed').order('created_at', { ascending:false }).limit(100).then(ok),
      sb.rpc('my_transfers').then(ok),
    ]);
    const urls = await signedUrls(orders.filter(o => o.proof_path).map(o => o.proof_path));
    return [...orders.map(o => mapOrder(o, urls)), ...transfers.map(mapTransfer)].sort((a, b) => b.date - a.date);
  }
  async function checkout(payload){
    const { data, error } = await sb.functions.invoke('create-checkout', { body: payload });
    if (error) {
      let msg = error.message;
      try { msg = (await error.context.json()).error || msg; } catch (e) { /* réponse non JSON */ }
      throw new Error(msg);
    }
    return data; // { url, ref }
  }
  function subscribeMine(userId, cb){
    return sb.channel('mine-' + userId)
      .on('postgres_changes', { event:'*', schema:'public', table:'orders', filter:`customer=eq.${userId}` }, cb)
      .on('postgres_changes', { event:'*', schema:'public', table:'stock' }, cb)
      .subscribe();
  }

  /* ---------- Côté back-office ---------- */
  async function loadBackoffice(){
    const since = new Date(Date.now() - 45 * 864e5).toISOString();
    const [orders, transfers, stock, moves, drivers, settings] = await Promise.all([
      sb.from('orders').select(ORDER_SELECT).eq('payment_status', 'paid')
        .or(`status.in.(0,1,2),created_at.gte."${since}"`).order('created_at', { ascending:false }).limit(500).then(ok),
      sb.from('transfers').select('id, ref, to_name, to_phone, zone, amount_eur, fee_eur, kmf, mode, reason, status, paid_at, created_at')
        .order('created_at', { ascending:false }).limit(300).then(r => r.error ? [] : r.data), // vide si l'employé n'est pas caissier
      sb.from('stock').select('product_id, qty, low').then(ok),
      sb.from('stock_moves').select('product_id, delta, reason, at').order('at', { ascending:false }).limit(50).then(ok),
      sb.from('drivers').select('*').eq('active', true).order('name').then(ok),
      sb.from('settings').select('key, value').then(ok),
    ]);
    const urls = await signedUrls(orders.filter(o => o.proof_path).map(o => o.proof_path));
    const set = Object.fromEntries(settings.map(s => [s.key, s.value]));
    return {
      history: [...orders.map(o => mapOrder(o, urls)), ...transfers.map(mapTransfer)],
      stock: Object.fromEntries(stock.map(s => [s.product_id, s.qty])),
      moves: moves.map(m => ({ at:ts(m.at), id:m.product_id, delta:m.delta, why:m.reason })),
      drivers: drivers.map(d => ({ id:d.id, name:d.name, phone:d.phone, vehicle:d.vehicle })),
      low: +(set.low_stock_default ?? 5),
    };
  }
  // Conversion des champs modifiés par le back-office vers les colonnes SQL.
  const ORDER_COLS = { status:'status', ready:'ready', driver:'driver', note:'note', readyAt:'ready_at', outAt:'out_at' };
  async function updateOrder(id, patch){
    const row = {};
    for (const [k, v] of Object.entries(patch)) {
      if (k === 'proof') { row.proof_receiver = v.receiver; row.proof_at = new Date(v.at).toISOString(); row.proof_path = v.path || null; continue; }
      if (!(k in ORDER_COLS)) continue;
      row[ORDER_COLS[k]] = /At$/.test(k) && v ? new Date(v).toISOString() : v;
    }
    await sb.from('orders').update(row).eq('id', id).then(ok);
  }
  const startPreparation = ids => sb.rpc('start_preparation', { p_orders: ids && ids.length ? ids : null }).then(ok);
  const cancelOrder = (id, reason) => sb.rpc('cancel_order', { p_order: id, p_reason: reason }).then(ok);
  const moveStock = (pid, delta, why) => sb.rpc('move_stock', { p_product: pid, p_delta: delta, p_reason: why }).then(ok);
  const payTransfer = (id, code, doc) => sb.rpc('pay_transfer', { p_transfer: id, p_code: code, p_id_doc: doc }).then(ok);
  async function findTransferByCode(code){
    const rows = await sb.rpc('find_transfer_by_code', { p_code: code }).then(ok);
    return rows.length ? mapTransfer(rows[0]) : null;
  }
  async function uploadProof(orderId, dataUrl){
    const blob = await (await fetch(dataUrl)).blob();
    const path = `${orderId}/${Date.now()}.jpg`;
    await sb.storage.from('proofs').upload(path, blob, { contentType:'image/jpeg', upsert:false }).then(ok);
    return path;
  }
  const addDriver = d => sb.from('drivers').insert({ name:d.name, phone:d.phone, vehicle:d.vehicle }).then(ok);
  const removeDriver = id => sb.from('drivers').update({ active:false }).eq('id', id).then(ok);
  const setLowDefault = n => sb.from('settings').upsert({ key:'low_stock_default', value:n }).then(ok);
  function subscribeAll(cb){
    return sb.channel('backoffice')
      .on('postgres_changes', { event:'*', schema:'public', table:'orders' }, cb)
      .on('postgres_changes', { event:'*', schema:'public', table:'transfers' }, cb)
      .on('postgres_changes', { event:'*', schema:'public', table:'stock' }, cb)
      .subscribe();
  }

  return {
    remote, ready, get client(){ return sb; },
    loadCatalog, session, onAuth, signInEmail, signInPassword, signOut, profile,
    myRecipients, addRecipient, myHistory, checkout, subscribeMine,
    loadBackoffice, updateOrder, startPreparation, cancelOrder, moveStock, payTransfer, findTransferByCode,
    uploadProof, addDriver, removeDriver, setLowDefault, subscribeAll,
  };
})();
