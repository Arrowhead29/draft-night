// Runs Draft Night on a computer, with the same addresses the app serves, for trying changes and
// for Tools/play.mjs. Phones: http://localhost:8080   TV: http://localhost:8080/tv
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import vm from 'node:vm'; import { fileURLToPath } from 'node:url'; import { execFileSync } from 'node:child_process';
const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'DraftNight');
vm.runInThisContext(fs.readFileSync(root + '/Game/rules.js.txt', 'utf8'));
const D = globalThis.Draft, PORT = +process.env.PORT || 8080; D.topics(JSON.parse(fs.readFileSync(root + '/Game/topics.json')));
const live = new Set(); let sent = 0; const heard = [];
const types = { '.html': 'text/html; charset=utf-8', '.woff2': 'font/woff2', '.mp4': 'video/mp4' };
let qr = ''; try { qr = execFileSync('python3', ['-c', `import segno;print(segno.make("http://192.168.86.24:8080",error="m").svg_data_uri(scale=10,border=0,dark="#071A21"),end="")`]).toString(); } catch {}
function push() { if (D.version === sent) return; sent = D.version; for (const c of live) c.res.write('data: ' + JSON.stringify(D.view(c.key, Date.now())) + '\n\n'); }
setInterval(() => { D.tick(Date.now()); heard.push(...D.events()); push(); }, 100);
setInterval(() => { for (const c of live) c.res.write(':\n\n'); }, 5000);
http.createServer((q, res) => {
  const u = new URL(q.url, 'http://x');
  if (q.method === 'POST') {
    let b = ''; q.on('data', c => b += c); q.on('end', () => { const m = JSON.parse(b), r = D.handle(u.pathname === '/host' ? 'host' : m.key, u.pathname === '/host' ? m : m.msg, Date.now()); res.setHeader('content-type', 'application/json'); res.end(JSON.stringify(r)); push(); }); return;
  }
  if (u.pathname === '/events') {
    const c = { key: u.searchParams.get('key'), res }; res.writeHead(200, { 'content-type': 'text/event-stream', 'cache-control': 'no-store' });
    live.add(c); D.connected(c.key, true); res.write('retry: 1000\n\ndata: ' + JSON.stringify(D.view(c.key, Date.now())) + '\n\n');
    q.on('close', () => { live.delete(c); if (![...live].some(x => x.key === c.key)) D.connected(c.key, false); push(); }); push(); return;
  }
  if (u.pathname === '/room') return res.end(JSON.stringify({ qr, address: '192.168.86.24:8080' }));
  if (u.pathname === '/heard') return res.end(JSON.stringify(heard));
  if (u.pathname === '/state') return res.end(JSON.stringify(D.view(u.searchParams.get('key') || 'host', Date.now())));
  const f = u.pathname === '/' ? 'phone.html' : u.pathname === '/tv' ? 'tv.html' : path.basename(u.pathname), p = root + '/Web/' + f;
  if (!fs.existsSync(p)) { res.statusCode = 404; return res.end(); }
  res.setHeader('content-type', types[path.extname(f)] || 'application/octet-stream'); res.setHeader('cache-control', 'no-store'); fs.createReadStream(p).pipe(res);
}).listen(PORT, () => console.log('Draft Night on http://localhost:' + PORT));
