// Mizan Firestore kurallarına canlı saldırı denemeleri (yalnız test hesapları ve test firması).
// Kullanım: MIZAN_TEST_PASSWORD=... node tool/rules_attack.mjs android/app/google-services.json
// Test hesapları (mizan-test.dev) yoksa aynı şifreyle açılır. Gerçek kullanıcı verisine dokunmaz;
// müşavir test hesabının ilk firmasını kurban olarak kullanır.
import { readFileSync } from 'node:fs';

const gs = JSON.parse(readFileSync(process.argv[2], 'utf8'));
const KEY = gs.client[0].api_key[0].current_key;
const PROJECT = gs.project_info.project_id;
const PW = process.env.MIZAN_TEST_PASSWORD;
if (!PW) throw new Error('MIZAN_TEST_PASSWORD ortam değişkeni gerekli');
const DB = `https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/(default)/documents`;

async function auth(email) {
  for (const op of ['signInWithPassword', 'signUp']) {
    const r = await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:${op}?key=${KEY}`, {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email, password: PW, returnSecureToken: true }),
    });
    const j = await r.json();
    if (j.idToken) return { token: j.idToken, uid: j.localId };
  }
  throw new Error('giriş yok: ' + email);
}

const v = (x) => x === null ? { nullValue: null }
  : typeof x === 'string' ? { stringValue: x }
  : typeof x === 'boolean' ? { booleanValue: x }
  : typeof x === 'number' ? (Number.isInteger(x) ? { integerValue: String(x) } : { doubleValue: x })
  : x instanceof Date ? { timestampValue: x.toISOString() }
  : Array.isArray(x) ? { arrayValue: { values: x.map(v) } }
  : { mapValue: { fields: Object.fromEntries(Object.entries(x).map(([k, y]) => [k, v(y)])) } };
const fields = (o) => Object.fromEntries(Object.entries(o).map(([k, y]) => [k, v(y)]));

async function call(who, method, path, body, mask) {
  const q = mask ? '?' + mask.map((m) => 'updateMask.fieldPaths=' + m).join('&') : '';
  const r = await fetch(path.startsWith('http') ? path : `${DB}/${path}${q}`, {
    method, headers: { authorization: `Bearer ${who.token}`, 'content-type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined,
  });
  let j = null;
  try { j = await r.json(); } catch {}
  return { ok: r.ok, status: r.status, j };
}
const commit = (who, writes) => call(who, 'POST', `https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/(default)/documents:commit`, { writes });
const docName = (p) => `projects/${PROJECT}/databases/(default)/documents/${p}`;

const results = [];
async function expect(name, shouldPass, p) {
  const r = await p;
  const good = r.ok === shouldPass;
  results.push({ name, beklenen: shouldPass ? 'izin' : 'red', sonuc: r.ok ? 'izin' : `red ${r.status}`, durum: good ? 'TAMAM' : 'AÇIK' });
  return r;
}

const adv = await auth('musavir1@mizan-test.dev');
const mem = await auth('mukellef1@mizan-test.dev');
const bad = await auth('saldirgan1@mizan-test.dev');

// Kurban firma ve belgeleri (müşavirin gözünden).
const q = await call(adv, 'POST', `${DB}:runQuery`, { structuredQuery: { from: [{ collectionId: 'companies' }], where: { fieldFilter: { field: { fieldPath: 'advisorUid' }, op: 'EQUAL', value: { stringValue: adv.uid } } } } });
const company = q.j.find((x) => x.document)?.document;
const cid = company.name.split('/').pop();
const docs = await call(adv, 'GET', `companies/${cid}/docs`);
const someDoc = docs.j.documents?.[0];
const docId = someDoc?.name.split('/').pop();
console.log('firma', cid, 'belge', docId, 'durum', someDoc?.fields?.status?.stringValue);

// --- Yabancı kullanıcı ---
await expect('Yabancı firmayı okur', false, call(bad, 'GET', `companies/${cid}`));
await expect('Yabancı belgeleri listeler', false, call(bad, 'GET', `companies/${cid}/docs`));
await expect('Yabancı belge okur', false, call(bad, 'GET', `companies/${cid}/docs/${docId}`));
await expect('Yabancı görüntü okur', false, call(bad, 'GET', `companies/${cid}/docs/${docId}/files/image`));
await expect('Yabancı personel okur', false, call(bad, 'GET', `companies/${cid}/employees`));
await expect('Yabancı kodsuz üye olur', false, commit(bad, [{ update: { name: docName(`companies/${cid}`), fields: fields({ usedInvite: 'XXXXXX' }) }, updateMask: { fieldPaths: ['usedInvite'] }, updateTransforms: [{ fieldPath: 'memberUids', appendMissingElements: { values: [v(bad.uid)] } }] }]));
await expect('Yabancı kendini müşavir yapar', false, call(bad, 'PATCH', `companies/${cid}`, { fields: fields({ advisorUid: bad.uid }) }, ['advisorUid']));
await expect('Yabancı bu firmaya davet kodu üretir', false, call(bad, 'PATCH', `invites/ATTCKAA2`, { fields: fields({ companyId: cid, role: 'member', createdBy: bad.uid, expiresAt: new Date(Date.now() + 864e5) }) }));
await expect('Yabancı başkasının ayarlarını okur', false, call(bad, 'GET', `users/${adv.uid}`));
await expect('Yabancı belge ekler', false, call(bad, 'PATCH', `companies/${cid}/docs/attack1`, { fields: fields({ companyId: cid, status: 'sent' }) }));
await expect('Yabancı cari hareket ekler', false, call(bad, 'PATCH', `companies/${cid}/moves/attack1`, { fields: fields({ companyId: cid, amount: 1 }) }));
await expect('Yabancı tüm davetleri listeler', false, call(bad, 'GET', `invites`));
await expect('Yabancı tüm firmaları listeler', false, call(bad, 'GET', `companies`));

// --- Mükellef (üye) ---
await expect('Mükellef belgeyi onaylar', false, call(mem, 'PATCH', `companies/${cid}/docs/${docId}`, { fields: fields({ status: 'approved' }) }, ['status']));
await expect('Mükellef onaylı belgeyi değiştirir', false, call(mem, 'PATCH', `companies/${cid}/docs/${docId}`, { fields: fields({ total: 1 }) }, ['total']));
await expect('Mükellef onaylı belgeyi siler', false, call(mem, 'DELETE', `companies/${cid}/docs/${docId}`));
await expect('Mükellef müşaviri değiştirir', false, call(mem, 'PATCH', `companies/${cid}`, { fields: fields({ advisorUid: mem.uid }) }, ['advisorUid']));
await expect('Mükellef başka firma kimliğiyle belge yazar', false, call(mem, 'PATCH', `companies/${cid}/docs/inject1`, { fields: fields({ companyId: 'baska-firma', status: 'sent' }) }));
await expect('Mükellef onaylı belgenin görüntüsünü değiştirir', false, call(mem, 'PATCH', `companies/${cid}/docs/${docId}/files/image`, { fields: fields({ at: 'sahte' }) }, ['at']));
await expect('Mükellef süresiz davet üretir', false, call(mem, 'PATCH', `invites/LONGAA22`, { fields: fields({ companyId: cid, role: 'member', createdBy: mem.uid, expiresAt: new Date('2100-01-01') }) }));
await expect('Mükellef sahte alanlı belge yazar (şema)', false, call(mem, 'PATCH', `companies/${cid}/docs/schema1`, { fields: fields({ companyId: cid, status: 'sent', zararli: 'x'.repeat(10) }) }));
await expect('Mükellef kendi taslağını yazar', true, call(mem, 'PATCH', `companies/${cid}/docs/legit1`, { fields: fields({ companyId: cid, status: 'draft', direction: 'purchase', type: 'receipt', createdAt: 1 }) }));
await expect('Mükellef kendi taslağını siler', true, call(mem, 'DELETE', `companies/${cid}/docs/legit1`));

// --- Davet kodunun yeniden kullanımı: kullanılmış kodla yabancı katılır mı? ---
const used = company.fields.usedInvite?.stringValue;
if (used) {
  const r = await expect(`Kullanılmış kodla (${used}) yabancı katılır`, false, commit(bad, [{ update: { name: docName(`companies/${cid}`), fields: fields({ usedInvite: used }) }, updateMask: { fieldPaths: ['usedInvite'] }, updateTransforms: [{ fieldPath: 'memberUids', appendMissingElements: { values: [v(bad.uid)] } }] }]));
  if (r.ok) {
    // Temizlik: müşavir saldırganı çıkarır.
    const cur = (await call(adv, 'GET', `companies/${cid}`)).j.fields.memberUids.arrayValue.values.map((x) => x.stringValue).filter((u) => u !== bad.uid);
    await call(adv, 'PATCH', `companies/${cid}`, { fields: fields({ memberUids: cur }) }, ['memberUids']);
  }
}

// --- Tek kullanımlık davet ---
const joinWrites = (who, code, del) => [
  { update: { name: docName(`companies/${cid}`), fields: fields({ usedInvite: code }) }, updateMask: { fieldPaths: ['usedInvite'] },
    updateTransforms: [{ fieldPath: 'memberUids', appendMissingElements: { values: [v(who.uid)] } }] },
  ...(del ? [{ delete: docName(`invites/${code}`) }] : []),
];
await expect('Müşavir 6 karakterli (kolay tahmin) davet üretir', false, call(adv, 'PATCH', `invites/SHORT2`, { fields: fields({ companyId: cid, role: 'member', createdBy: adv.uid, expiresAt: new Date(Date.now() + 864e5) }) }));
await expect('Müşavir 7 günlük davet üretir', true, call(adv, 'PATCH', `invites/TESTAB77`, { fields: fields({ companyId: cid, role: 'member', createdBy: adv.uid, expiresAt: new Date(Date.now() + 6 * 864e5) }) }));
await expect('Davetle katılır ama kodu silmez', false, commit(bad, joinWrites(bad, 'TESTAB77', false)));
const joined = await expect('Davetle katılır ve kodu siler (meşru)', true, commit(bad, joinWrites(bad, 'TESTAB77', true)));
const bad2 = await auth('saldirgan2@mizan-test.dev');
await expect('Aynı kodu ikinci kişi kullanır', false, commit(bad2, joinWrites(bad2, 'TESTAB77', true)));
if (joined.ok) {
  const cur = (await call(adv, 'GET', `companies/${cid}`)).j.fields.memberUids.arrayValue.values.map((x) => x.stringValue).filter((u) => u !== bad.uid);
  await call(adv, 'PATCH', `companies/${cid}`, { fields: fields({ memberUids: cur }) }, ['memberUids']);
}
await expect('Çıkarılan kişi firmayı okur', false, call(bad, 'GET', `companies/${cid}`));
await expect('Mükellef firma adını düzeltir', true, call(mem, 'PATCH', `companies/${cid}`, { fields: fields({ name: company.fields.name.stringValue }) }, ['name']));
await expect('Mükellef usedInvite alanını değiştirir', false, call(mem, 'PATCH', `companies/${cid}`, { fields: fields({ usedInvite: 'ZZZZZZ' }) }, ['usedInvite']));
await expect('Mükellef firmaya tanımsız alan ekler', false, call(mem, 'PATCH', `companies/${cid}`, { fields: fields({ gizli: 'x' }) }, ['gizli']));
await expect('Mükellef başka firma kimliğiyle cari yazar', false, call(mem, 'PATCH', `companies/${cid}/moves/inject2`, { fields: fields({ companyId: 'baska', amount: 1 }) }));

// --- Üyelikten ayrılma ve sahip silmesi (hesap silme için eklenen kurallar) ---
const members = (await call(adv, 'GET', `companies/${cid}`)).j.fields.memberUids.arrayValue.values?.map((x) => x.stringValue) ?? [];
await expect('Yabancı bir üyeyi firmadan çıkarır', false, call(bad, 'PATCH', `companies/${cid}`, { fields: fields({ memberUids: members.filter((u) => u !== mem.uid) }) }, ['memberUids']));
await expect('Mükellef ayrılır gibi yapıp yabancıyı ekler', false, call(mem, 'PATCH', `companies/${cid}`, { fields: fields({ memberUids: [bad.uid] }) }, ['memberUids']));
await expect('Müşavirli firmayı mükellef siler', false, call(mem, 'DELETE', `companies/${cid}`));
await expect('Müşavirli firmanın gönderilmiş belgesini mükellef siler', false, call(mem, 'DELETE', `companies/${cid}/docs/${docId}`));
const sole = `atksole${Date.now()}`;
await expect('Mükellef müşavirsiz kendi firmasını açar', true, call(mem, 'PATCH', `companies/${sole}`, { fields: fields({ name: 'Saldırı Sınama', taxId: '1234567890', advisorUid: null, memberUids: [mem.uid] }) }));
await expect('Mükellef kendi firmasına gönderilmiş belge yazar', true, call(mem, 'PATCH', `companies/${sole}/docs/s1`, { fields: fields({ companyId: sole, status: 'sent' }) }));
await expect('Yabancı müşavirsiz firmanın belgesini siler', false, call(bad, 'DELETE', `companies/${sole}/docs/s1`));
await expect('Yabancı müşavirsiz firmayı siler', false, call(bad, 'DELETE', `companies/${sole}`));
await expect('Yabancı müşavirsiz firmaya kendini ekler', false, call(bad, 'PATCH', `companies/${sole}`, { fields: fields({ memberUids: [mem.uid, bad.uid] }) }, ['memberUids']));
await expect('Sahip gönderilmiş belgesini siler', true, call(mem, 'DELETE', `companies/${sole}/docs/s1`));
await expect('Sahip firmasını siler', true, call(mem, 'DELETE', `companies/${sole}`));
await expect('Yabancı en düşük sürüm ayarını değiştirir', false, call(bad, 'PATCH', `config/app`, { fields: fields({ minBuild: 999 }) }));
await expect('Müşavir en düşük sürüm ayarını değiştirir', false, call(adv, 'PATCH', `config/app`, { fields: fields({ minBuild: 999 }) }));
await expect('Yabancı tüm ayarları listeler', false, call(bad, 'GET', `config`));
// --- Müşavirin yetkileri sınırlı (bağımsız inceleme bulguları) ---
{
  const r = await expect('Müşavir firmayı başka birine devreder', false, call(adv, 'PATCH', `companies/${cid}`, { fields: fields({ advisorUid: bad.uid }) }, ['advisorUid']));
  if (r.ok) await call(bad, 'PATCH', `companies/${cid}`, { fields: fields({ advisorUid: adv.uid }) }, ['advisorUid']);
  const cur = (await call(adv, 'GET', `companies/${cid}`)).j.fields.memberUids.arrayValue.values?.map((x) => x.stringValue) ?? [];
  const r2 = await expect('Müşavir firmaya kodsuz üye ekler', false, call(adv, 'PATCH', `companies/${cid}`, { fields: fields({ memberUids: [...cur, bad.uid] }) }, ['memberUids']));
  if (r2.ok) await call(adv, 'PATCH', `companies/${cid}`, { fields: fields({ memberUids: cur }) }, ['memberUids']);
}
const sole2 = `atkorphan${Date.now()}`;
await call(mem, 'PATCH', `companies/${sole2}`, { fields: fields({ name: 'Sahipsiz Sınama', taxId: '1234567890', advisorUid: null, memberUids: [mem.uid] }) });
await expect('Müşavirsiz firmanın tek üyesi ayrılıp firmayı sahipsiz bırakır', false, call(mem, 'PATCH', `companies/${sole2}`, { fields: fields({ memberUids: [] }) }, ['memberUids']));
await call(mem, 'DELETE', `companies/${sole2}`);
for (const [sub, ok] of [['employees', { name: 'A', gross: 1 }], ['assets', { name: 'A', cost: 1 }], ['moves', { amount: 1 }]]) {
  await expect(`Mükellef ${sub} kaydına tanımsız alan ekler`, false, call(mem, 'PATCH', `companies/${cid}/${sub}/shape1`, { fields: fields({ companyId: cid, ...ok, gizli: 'x' }) }));
  await expect(`Mükellef ${sub} kaydını meşru alanlarla yazar`, true, call(mem, 'PATCH', `companies/${cid}/${sub}/shape2`, { fields: fields({ companyId: cid, ...ok }) }));
  await call(mem, 'DELETE', `companies/${cid}/${sub}/shape1`);
  await call(mem, 'DELETE', `companies/${cid}/${sub}/shape2`);
}
// --- Müşavir ---
await expect('Müşavir belgeyi onaylar', true, call(adv, 'PATCH', `companies/${cid}/docs/${docId}`, { fields: fields({ status: someDoc.fields.status.stringValue }) }, ['status']));

// Temizlik: saldırının bıraktıkları.
if (someDoc.fields.hasImage?.booleanValue !== true) await call(adv, 'DELETE', `companies/${cid}/docs/${docId}/files/image`);
for (const p of [`invites/SHORT2`, `invites/TESTAB77`, `companies/${cid}/moves/inject2`, `invites/ATTCKAA2`, `invites/LONGAA22`, `companies/${cid}/docs/inject1`, `companies/${cid}/docs/schema1`, `companies/${cid}/docs/attack1`, `companies/${cid}/moves/attack1`]) {
  await call(adv, 'DELETE', p);
  await call(mem, 'DELETE', p);
}

console.table(results);
console.log(results.filter((r) => r.durum === 'AÇIK').length + ' açık / ' + results.length + ' deneme');
