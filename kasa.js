// Zipa ile Mac arasındaki kilitli alışveriş. Biçim: 12 bayt sayı + şifreli veri + 16 bayt mühür (AES-256-GCM).
const fs = require('fs'), crypto = require('crypto'), E = process.env;
const [is, ...a] = process.argv.slice(2);
const anahtar = () => { const k = Buffer.from((E.ZIPA_ANAHTAR || '').trim(), 'base64'); return k.length === 32 ? k : null; };
const kilitle = (v, k = anahtar()) => { const n = crypto.randomBytes(12), c = crypto.createCipheriv('aes-256-gcm', k, n); return Buffer.concat([n, c.update(v), c.final(), c.getAuthTag()]); };
const ac = (v, k = anahtar()) => { const d = crypto.createDecipheriv('aes-256-gcm', k, v.subarray(0, 12)); d.setAuthTag(v.subarray(-16)); return Buffer.concat([d.update(v.subarray(12, -16)), d.final()]); };
// Mac'in sonucu kilitlediği anahtar: her çalıştırmada başkadır, asıl anahtardan türer ama ondan geriye dönülemez
const donus = () => crypto.createHmac('sha256', anahtar()).update(`zipa-donus:${E.GITHUB_RUN_ID}:${E.GITHUB_RUN_ATTEMPT}`).digest();
const kok = `https://api.github.com/repos/${E.GITHUB_REPOSITORY}/releases`;
async function istek(u, o = {}) {
  for (let i = 0; ; i++) {
    const r = await fetch(u, { ...o, headers: { Authorization: `Bearer ${E.GH_TOKEN}`, 'User-Agent': 'zipa', Accept: 'application/vnd.github+json', ...o.headers } }).catch((e) => ({ ok: false, status: 0, text: async () => e.message }));
    if (r.ok) return r; if (i === 4 || (r.status >= 400 && r.status < 500 && r.status !== 429)) throw new Error(`GitHub ${r.status}`);
    await new Promise((s) => setTimeout(s, 4000 * (i + 1)));
  }
}
const no = () => { if (!/^\d+$/.test(E.IS || '')) throw new Error('İş numarası yok'); return E.IS; };
const durum = (body) => istek(`${kok}/${no()}`, { method: 'PATCH', body: JSON.stringify({ body, draft: true }) });
// Zipa'da iptal edilince taslak sürüm silinir. Bir anlık yanıta güvenilmez, iki kez bakılır.
const yokMu = () => istek(`${kok}/${no()}`).then(() => false, (e) => e.message === 'GitHub 404');
const iptalMi = async () => (await yokMu()) && (await new Promise((s) => setTimeout(s, 6000)), yokMu());
const calisma = `https://api.github.com/repos/${E.GITHUB_REPOSITORY}/actions/runs/${E.GITHUB_RUN_ID}`;
const isBitti = async (ad) => (await (await istek(`${calisma}/attempts/${E.GITHUB_RUN_ATTEMPT}/jobs`)).json()).jobs.some((x) => x.name === ad && x.status === 'completed');
const durdur = () => istek(`${calisma}/cancel`, { method: 'POST' });
const yukle = (ad, v) => istek(`https://uploads.github.com/repos/${E.GITHUB_REPOSITORY}/releases/${no()}/assets?name=${ad}`, { method: 'POST', body: v, headers: { 'Content-Type': 'application/octet-stream' } });
(async () => {
  if (is === 'kilitle') return fs.writeFileSync(a[1], kilitle(fs.readFileSync(a[0])));
  if (is === 'ac') return fs.writeFileSync(a[1], ac(fs.readFileSync(a[0])));
  if (is === 'bildir') return durum(a[0]);
  if (is === 'haber') { // daha belirgin bir haber yazılmışsa üstüne yazılmaz
    if (await yokMu()) return; // Zipa'da iptal edildi
    const { body } = await (await istek(`${kok}/${no()}`)).json();
    // Derlenirken kesildiyse sıra bulunamamış değil, süre dolmuş ya da makine kopmuştur
    return body === 'bekliyor' ? durum(a[0] === 'cancelled' ? 'iptal' : 'durdu') : body === 'derleniyor' ? durum('durdu') : undefined;
  }
  if (is === 'al') {
    if (!anahtar()) { await durum('anahtar-yok'); throw new Error('ZIPA_ANAHTAR eklenmemiş ya da eksik'); }
    const r = await (await istek(`${kok}/${no()}`)).json(), p = r.assets.find((x) => x.name === 'proje'); if (!p) throw new Error('Proje yok');
    const v = Buffer.from(await (await istek(p.url, { headers: { Accept: 'application/octet-stream' } })).arrayBuffer());
    try { fs.writeFileSync(a[0], ac(v)); } catch { await durum('anahtar-yanlis'); throw new Error('Kilit açılamadı'); }
    return;
  }
  if (is === 'bekle') { // öteki işin bıraktığı dosya görünene ya da o iş bitene kadar
    for (let i = 0; ; i++) {
      if (a[1] === 'mac' && i % 4 === 3 && await iptalMi()) { await durdur(); throw new Error('Zipa\'da iptal edildi'); }
      const bitti = i % 6 === 5 && await isBitti(a[1]);
      if ((await (await istek(`${calisma}/artifacts?name=${a[0]}`)).json()).artifacts.length) return;
      if (bitti) throw new Error(`${a[1]} işi dosyayı bırakmadan bitti`);
      await new Promise((s) => setTimeout(s, i < 24 ? 5000 : 15000));
    }
  }
  if (is === 'nobet') { // derleme bitene kadar: Zipa'da iptal edilirse çalıştırmanın tamamı durur
    for (;;) {
      await new Promise((s) => setTimeout(s, 15000));
      if (await isBitti('mac')) return;
      if (await iptalMi()) { console.log('::notice::Zipa\'da iptal edildi, derleme durduruldu'); return durdur(); }
    }
  }
  if (is === 'uret') {
    const { publicKey, privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 3072, publicKeyEncoding: { type: 'spki', format: 'pem' }, privateKeyEncoding: { type: 'pkcs8', format: 'pem' } });
    fs.writeFileSync(a[0], privateKey, { mode: 0o600 }); return fs.writeFileSync(a[1], publicKey);
  }
  if (is === 'devret') { // zarf: RSA ile kilitli iki anahtar (proje + dönüş, 384 bayt) + kilitli proje
    const k = crypto.randomBytes(32), zarf = crypto.publicEncrypt({ key: fs.readFileSync(a[1]), oaepHash: 'sha256' }, Buffer.concat([k, donus()]));
    fs.writeFileSync(a[2], Buffer.concat([zarf, kilitle(fs.readFileSync(a[0]), k)]));
    return durum('derleniyor');
  }
  if (is === 'teslim') {
    const v = fs.readFileSync(a[0]), k = crypto.privateDecrypt({ key: fs.readFileSync(a[1]), oaepHash: 'sha256' }, v.subarray(0, 384));
    fs.writeFileSync(a[2], ac(v.subarray(384), k.subarray(0, 32))); fs.writeFileSync(a[3], k.subarray(32), { mode: 0o600 });
    return fs.rmSync(a[1]);
  }
  if (is === 'topla') { // ilk bayt türü söyler: S sonuç, G günlük
    const s = `${a[0]}/sonuc.zip`, var_ = fs.existsSync(s);
    return fs.writeFileSync(a[3], kilitle(Buffer.concat([Buffer.from(var_ ? 'S' : 'G'), fs.readFileSync(var_ ? s : a[1])]), fs.readFileSync(a[2])));
  }
  if (is === 'ver') {
    const v = ac(fs.readFileSync(a[0]), donus()), icerik = v.subarray(1);
    if (v[0] === 0x53) await yukle('sonuc', kilitle(icerik));
    else { // günlüğün tamamı önce gider; telefon 'hata'yı görünce ikisini birden alır
      const g = icerik.toString('utf8'), ust = 6e6;
      await yukle('gunluk', kilitle(Buffer.from(g.length > ust ? g.slice(0, 1e6) + '\n\n[… ortası çıkarıldı …]\n\n' + g.slice(-5e6) : g))).catch(() => {});
      await yukle('hata', kilitle(Buffer.from(hatalar(g))));
    }
  }
})().catch((e) => { console.log('::error::' + e.message); process.exitCode = 1; });
// Uzun Xcode günlüğünden yalnızca işe yarayan satırlar
function hatalar(g) {
  const l = g.split('\n').map((x) => x.replace(/\x1b\[[0-9;]*m/g, '').replace(/(file:\/\/)?\/(Users|home)\/runner\/\S*?\/is\/kaynak\//g, '')), s = [];
  l.forEach((x, i) => { if (/(^|\s)(fatal )?error:|^HATA|Undefined symbols|^ld: /i.test(x) && !s.includes(x)) { s.push(x); if (/Undefined symbols/.test(x)) s.push(...l.slice(i + 1, i + 6)); }
    // Gradle asıl nedeni bu başlığın altına yazar
    else if (/^e: /.test(x) && !s.includes(x)) s.push(x);
    else if (/What went wrong/.test(x)) s.push(...l.slice(i + 1, i + 9).filter((y) => y.trim() && !s.includes(y) && !/^\* Try/.test(y))); });
  return (s.length ? s.slice(0, 80) : l.filter((x) => x.trim()).slice(-40)).join('\n').slice(0, 20000);
}
