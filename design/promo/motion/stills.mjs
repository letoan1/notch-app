// Chụp nhiều khung của một composition với một lần bundle: node motion/stills.mjs <entry> <id> <thư mục ra> <scale> <frame...>
import { bundle } from '@remotion/bundler';
import { renderStill, selectComposition } from '@remotion/renderer';
import path from 'node:path';
const [entry, id, out, scale, ...frames] = process.argv.slice(2);
const serveUrl = await bundle({ entryPoint: path.resolve(entry) });
const composition = await selectComposition({ serveUrl, id });
await Promise.all(frames.map(async (fr) => {
  await renderStill({ serveUrl, composition, frame: Number(fr), output: path.join(out, `s_${String(fr).padStart(5, '0')}.png`), scale: Number(scale), timeoutInMilliseconds: 120000 });
}));
console.log('ok', frames.length);
