// Xuất video hướng dẫn tuỳ biến notch (màn hướng dẫn lần đầu) vào Resources/Guide.
//   node design/video/render-guide.mjs [vi|en|all] [--at 1,4.5]   (--at: chỉ chụp vài khung PNG để xem nhanh)
// Cần playwright-core cạnh file này (cd design/video && npm i --no-save playwright-core) và ffmpeg.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { chromium } from 'playwright-core';

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '../..');
const args = process.argv.slice(2);
const which = ['vi', 'en'].includes(args[0]) ? [args[0]] : ['vi', 'en'];
const at = (() => { const i = args.indexOf('--at'); return i >= 0 ? args[i + 1] : null; })();
const FPS = 30;

const server = http.createServer((req, res) => {
  const p = path.join(root, decodeURIComponent(new URL(req.url, 'http://x').pathname));
  if (!p.startsWith(root) || !fs.existsSync(p) || fs.statSync(p).isDirectory()) { res.writeHead(404); return res.end(); }
  res.writeHead(200, { 'content-type': p.endsWith('.html') ? 'text/html' : 'application/octet-stream' });
  fs.createReadStream(p).pipe(res);
}).listen(0, '127.0.0.1');
await new Promise((r) => server.once('listening', r));
const port = server.address().port;

const browser = await chromium.launch();
for (const lang of which) {
  // Vẽ 2x để video nét trên màn Retina (hiện ở 584x300 điểm trong cửa sổ hướng dẫn).
  const page = await browser.newPage({ viewport: { width: 1168, height: 600 }, deviceScaleFactor: 1 });
  page.on('pageerror', (e) => console.error('pageerror:', e.message));
  await page.goto(`http://127.0.0.1:${port}/design/video/notch-guide.html?capture=1&lang=${lang}`);
  await page.waitForFunction(() => window.__ready === true);
  const duration = await page.evaluate(() => window.__duration);
  const stage = page.locator('#stage');
  const dir = path.join(root, `design/video/frames-guide-${lang}`);
  fs.mkdirSync(dir, { recursive: true });
  for (const f of fs.readdirSync(dir)) fs.unlinkSync(path.join(dir, f));
  if (at) {
    for (const t of at.split(',').map(Number)) {
      await page.evaluate((t) => window.__seek(t), t);
      await stage.screenshot({ path: path.join(dir, `t${t.toFixed(2)}.png`) });
    }
    console.log('frames in', dir);
  } else {
    const n = Math.round(duration * FPS);
    for (let i = 0; i < n; i++) {
      await page.evaluate((t) => window.__seek(t), i / FPS);
      await stage.screenshot({ path: path.join(dir, String(i).padStart(5, '0') + '.jpg'), type: 'jpeg', quality: 92 });
    }
    const out = path.join(root, `Resources/Guide/notch-guide-${lang}.mp4`);
    fs.mkdirSync(path.dirname(out), { recursive: true });
    execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(dir, '%05d.jpg'),
      '-c:v', 'libx264', '-preset', 'slow', '-crf', '24', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', '-an', out], { stdio: 'inherit' });
    for (const f of fs.readdirSync(dir)) fs.unlinkSync(path.join(dir, f));
    fs.rmdirSync(dir);
    console.log('video:', out);
  }
  await page.close();
}
await browser.close();
server.close();
