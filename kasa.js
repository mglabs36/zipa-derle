// Zipa ile Mac arasındaki kilitli alışveriş. Biçim: 12 bayt sayı + şifreli veri + 16 bayt mühür (AES-256-GCM).
const fs = require('fs'), crypto = require('crypto'), E = process.env;
const [is, ...a] = process.argv.slice(2);
const anahtar = () => { const k = Buffer.from((E.ZIPA_ANAHTAR || '').trim(), 'base64'); return k.length === 32 ? k : null; };
const kilitle = (v) => { const n = crypto.randomBytes(12), c = crypto.createCipheriv('aes-256-gcm', anahtar(), n); return Buffer.concat([n, c.update(v), c.final(), c.getAuthTag()]); };
const ac = (v) => { const d = crypto.createDecipheriv('aes-256-gcm', anahtar(), v.subarray(0, 12)); d.setAuthTag(v.subarray(-16)); return Buffer.concat([d.update(v.subarray(12, -16)), d.final()]); };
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
const yukle = (ad, v) => istek(`https://uploads.github.com/repos/${E.GITHUB_REPOSITORY}/releases/${no()}/assets?name=${ad}`, { method: 'POST', body: v, headers: { 'Content-Type': 'application/octet-stream' } });
(async () => {
  if (is === 'kilitle') return fs.writeFileSync(a[1], kilitle(fs.readFileSync(a[0])));
  if (is === 'ac') return fs.writeFileSync(a[1], ac(fs.readFileSync(a[0])));
  if (is === 'haber') { // daha belirgin bir haber yazılmışsa üstüne yazılmaz
    const { body } = await (await istek(`${kok}/${no()}`)).json();
    return ['bekliyor', 'derleniyor'].includes(body) ? durum(a[0] === 'cancelled' ? 'iptal' : 'durdu') : undefined;
  }
  if (is === 'al') {
    if (!anahtar()) { await durum('anahtar-yok'); throw new Error('ZIPA_ANAHTAR eklenmemiş ya da eksik'); }
    await durum('derleniyor');
    const r = await (await istek(`${kok}/${no()}`)).json(), p = r.assets.find((x) => x.name === 'proje'); if (!p) throw new Error('Proje yok');
    const v = Buffer.from(await (await istek(p.url, { headers: { Accept: 'application/octet-stream' } })).arrayBuffer());
    try { fs.writeFileSync(a[0], ac(v)); } catch { await durum('anahtar-yanlis'); throw new Error('Kilit açılamadı'); }
    return;
  }
  if (is === 'ver') {
    const s = `${a[0]}/sonuc.zip`;
    if (fs.existsSync(s)) await yukle('sonuc', kilitle(fs.readFileSync(s)));
    else { // günlüğün tamamı önce gider; telefon 'hata'yı görünce ikisini birden alır
      const g = fs.readFileSync(a[1], 'utf8'), ust = 6e6;
      await yukle('gunluk', kilitle(Buffer.from(g.length > ust ? g.slice(0, 1e6) + '\n\n[… ortası çıkarıldı …]\n\n' + g.slice(-5e6) : g))).catch(() => {});
      await yukle('hata', kilitle(Buffer.from(hatalar(g))));
    }
  }
})().catch((e) => { console.log('::error::' + e.message); process.exitCode = 1; });
// Uzun Xcode günlüğünden yalnızca işe yarayan satırlar
function hatalar(g) {
  const l = g.split('\n').map((x) => x.replace(/\x1b\[[0-9;]*m/g, '').replace(/\/Users\/runner\/\S*?\/is\/kaynak\//g, '')), s = [];
  l.forEach((x, i) => { if (/(^|\s)(fatal )?error:|^HATA|Undefined symbols|^ld: /i.test(x) && !s.includes(x)) { s.push(x); if (/Undefined symbols/.test(x)) s.push(...l.slice(i + 1, i + 6)); } });
  return (s.length ? s.slice(0, 80) : l.filter((x) => x.trim()).slice(-40)).join('\n').slice(0, 20000);
}
