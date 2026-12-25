// Althaeion, 24/12: a stand-in for the paired computer, for the end-to-end test of "My computer" on an iOS simulator
// (.github/workflows/althaeion-test-iphone.yml). It speaks the same requests as Althaeion on the computer: the page, the orders held open,
// the answers, the pictures of the screen with the gestures in return. Usage: node althaeion-mock-computer.mjs <folder> ; prints the link to open.
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import https from 'node:https';
import os from 'node:os';
import path from 'node:path';

const D = process.argv[2] || 'build/computer', PORT = 47697; fs.mkdirSync(D, { recursive: true });
const ip = Object.values(os.networkInterfaces()).flat().find((a) => a && a.family === 'IPv4' && !a.internal && /^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(a.address))?.address || '127.0.0.1';
const key = path.join(D, 'key.pem'), cert = path.join(D, 'cert.pem');
execFileSync('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2', '-subj', '/CN=Althaeion test', '-addext', `subjectAltName=IP:${ip}`, '-keyout', key, '-out', cert], { stdio: 'ignore' });
const print = new crypto.X509Certificate(fs.readFileSync(cert)).fingerprint256.replace(/:/g, '').toLowerCase();
const token = crypto.randomBytes(24).toString('base64url'), seen = { ip, orders: [], done: {}, pictures: 0, gestures: [], page: null, wrongToken: 0, sait: '' };
const save = () => fs.writeFileSync(path.join(D, 'seen.json'), JSON.stringify(seen, null, 1));
const queue = [{ type: 'notif', appli: 'Mail', titre: 'Test', texte: 'From the computer' }, { type: 'sonner' }, { type: 'taire' }, { type: 'photos', debut: 0 }, { type: 'camera' }, { type: 'inconnu' }, { type: 'ecran' }].map((o, i) => ({ id: i + 1, ...o }));
const PAGE = `<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1,viewport-fit=cover"><style>body{background:#000;color:#fff;font:20px -apple-system;padding:30px}</style><h1>Althaeion test page</h1><p id=t>…</p><script>
const say=(o)=>fetch('/test',{method:'POST',body:JSON.stringify(o)});const A=window.OmiApp;const t=(/jeton=([^&]+)/.exec(location.hash)||[])[1]||localStorage.t;if(t)localStorage.t=t;
window.__telOrdre=(o)=>{say({order:o.type});document.getElementById('t').textContent='Asked for: '+o.type;return{ok:true}};window.__telReglages=()=>say({state:[A.partageEcran(),A.partagePhotos(),A.resteLie(),A.mainsActives()]});
if(A&&t){A.lier(t);A.lierPC('02:00:00:00:00:01')}
const M=navigator.mediaDevices;(M?M.getUserMedia({audio:true}).then(f=>'granted '+f.getAudioTracks().length,e=>e.name):Promise.resolve('no mediaDevices')).then(m=>say({app:!!A,version:A&&A.version(),secure:isSecureContext,mic:m,wake:'x'}));</script>`;
const json = (r, c, o) => { r.writeHead(c, { 'content-type': 'application/json' }); r.end(JSON.stringify(o)); };
const body = (q) => new Promise((ok) => { const l = []; q.on('data', (d) => l.push(d)); q.on('end', () => ok(Buffer.concat(l))); });
https.createServer({ key: fs.readFileSync(key), cert: fs.readFileSync(cert) }, async (q, r) => {
  const u = new URL(q.url, 'https://x');
  if (u.pathname === '/') { r.writeHead(200, { 'content-type': 'text/html' }); r.end(q.method === 'HEAD' ? '' : PAGE); return; }
  if (u.pathname === '/test') { Object.assign(seen.page = seen.page || {}, JSON.parse(await body(q))); save(); json(r, 200, {}); return; }
  if (q.headers.authorization !== `Bearer ${token}`) { seen.wrongToken += 1; save(); json(r, 401, { ok: false }); return; }
  if (u.pathname === '/api/ordres') { seen.sait = u.searchParams.get('sait') || ''; const o = queue.shift(); if (!o) { setTimeout(() => json(r, 200, { ok: true, ordres: [] }), 5000); return; } await new Promise((ok) => setTimeout(ok, o.type === 'taire' ? 3000 : 1200)); seen.orders.push(o.type); save(); json(r, 200, { ok: true, ordres: [o] }); return; }
  if (u.pathname === '/api/ordres/fait') { const b = JSON.parse(await body(q)); if (b.photos) b.photos = b.photos.map((p) => ({ nom: p.nom, small: (p.jpeg || '').length })); seen.done[u.searchParams.get('id')] = b; save(); json(r, 200, { ok: true }); return; }
  if (u.pathname === '/api/ecran-tel') {
    const b = await body(q); if (b.length) { seen.pictures += 1; fs.writeFileSync(path.join(D, `screen-${Math.min(seen.pictures, 4)}.jpg`), b); } seen.size = [u.searchParams.get('l'), u.searchParams.get('h')]; if (u.searchParams.get('raison')) seen.reason = u.searchParams.get('raison');
    const g = seen.pictures === 1 && !seen.gestures.length ? [{ type: 'home' }] : []; seen.gestures.push(...g.map((x) => x.type)); save(); json(r, 200, { ok: true, encore: seen.pictures < 12, gestes: g }); return;
  }
  await body(q); json(r, 200, { ok: true });
}).listen(PORT, '0.0.0.0', () => { save(); fs.writeFileSync(path.join(D, 'link'), `http://${ip}:${PORT}/i/test#jeton=${token}&c=${Buffer.from(print, 'hex').toString('base64url')}`); fs.writeFileSync(path.join(D, 'wrong-link'), `omi://${ip}:${PORT}/#jeton=${token}&c=${'0'.repeat(64)}`); console.log('ready', ip); });
