// Xuất video giới thiệu: node design/video/render.mjs [h|v] [--fps 60] [--at 1,4.5,...] [--out file.mp4]
// Cần ffmpeg và playwright-core cài cạnh file này (cd design/video && npm i --no-save playwright-core)
// cùng trình duyệt của nó (npx playwright-core install chromium). --at 1,4.5 chỉ chụp vài khung PNG để xem nhanh.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { chromium } from 'playwright-core';

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '../..');
const args = process.argv.slice(2);
const fmt = args[0] === 'v' ? 'v' : 'h';
const opt = (k) => { const i = args.indexOf(k); return i >= 0 ? args[i + 1] : null; };
const at = opt('--at');
const outDir = opt('--dir') || path.join(root, 'design/video/frames-' + fmt);
const out = opt('--out') || path.join(root, `design/video/roost-intro-${fmt === 'v' ? '9x16' : '16x9'}.mp4`);
const FPS = Number(opt('--fps')) || 60;
const [W, H] = fmt === 'v' ? [1080, 1920] : [1920, 1080];

const types = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.png': 'image/png', '.webp': 'image/webp', '.json': 'application/json' };
const server = http.createServer((req, res) => {
  const p = path.join(root, decodeURIComponent(new URL(req.url, 'http://x').pathname));
  if (!p.startsWith(root) || !fs.existsSync(p) || fs.statSync(p).isDirectory()) { res.writeHead(404); return res.end(); }
  res.writeHead(200, { 'content-type': types[path.extname(p)] || 'application/octet-stream' });
  fs.createReadStream(p).pipe(res);
}).listen(0, '127.0.0.1');
await new Promise((r) => server.once('listening', r));
const port = server.address().port;

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1 });
page.on('pageerror', (e) => console.error('pageerror:', e.message));
page.on('console', (m) => { if (m.type() === 'error') console.error('console:', m.text()); });
await page.goto(`http://127.0.0.1:${port}/design/video/roost-intro.html?capture=1${fmt === 'v' ? '&v=1' : ''}`);
await page.waitForFunction(() => window.__ready === true, null, { timeout: 30000 });
const duration = await page.evaluate(() => window.__duration);
const stage = page.locator('#stage');

fs.mkdirSync(outDir, { recursive: true });
if (at) {
  for (const t of at.split(',').map(Number)) {
    await page.evaluate((t) => window.__seek(t), t);
    await stage.screenshot({ path: path.join(outDir, `t${t.toFixed(2)}.png`) });
  }
  console.log('frames in', outDir);
} else {
  for (const f of fs.readdirSync(outDir)) fs.unlinkSync(path.join(outDir, f));
  const n = Math.round(duration * FPS);
  for (let i = 0; i < n; i++) {
    await page.evaluate((t) => window.__seek(t), i / FPS);
    await stage.screenshot({ path: path.join(outDir, String(i).padStart(5, '0') + '.jpg'), type: 'jpeg', quality: 94 });
    if (i % 60 === 0) process.stdout.write(`\r${i}/${n}`);
  }
  console.log(`\r${n}/${n} frames`);
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(outDir, '%05d.jpg'),
    '-c:v', 'libx264', '-preset', 'slow', '-crf', '18', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', out], { stdio: 'inherit' });
  console.log('video:', out);
}
await browser.close();
server.close();
