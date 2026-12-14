import React from 'react';
import {
  AbsoluteFill, Audio, Composition, Easing, Img, OffthreadVideo, Sequence, interpolate, spring, staticFile, useCurrentFrame,
} from 'remotion';
import { M, Mask, MaskView } from './Real';

// Video Roost cho Threads (tiếng Việt), dựng từ bản quay thật (public/guide-src60.mp4, 3414x2222, 60 fps).
// Kịch bản tính theo khung 30 fps (BEAT 15, BAR 60), xuất 60 fps: useF() trả khung 30 fps có phần lẻ nên mọi chuyển động mượt gấp đôi.
// Chiều sâu: thẻ notch nổi khỏi màn hình trong khi màn phía sau mờ đi; nền trắng có quầng màu trôi chậm; zoom nhanh tự nhoè theo tốc độ.
// Nhịp hình: lao vào notch, quẹt ngang, giật zoom; xen cảnh cận tràn khung có chữ trên thẻ kính.

export const FPS = 30, OUT_FPS = 60, S = OUT_FPS / FPS;
// Nhịp mặc định 134,83 BPM (The Last Point, raspberrymusic, Pixabay). Entry riêng đặt globalThis.ROOST_BPM trước khi nạp file này (xem tempo100.ts).
export const BPM: number = (globalThis as { ROOST_BPM?: number }).ROOST_BPM ?? 134.83, BEAT = (FPS * 60) / BPM, BAR = 4 * BEAT;
export const R = BAR / 60;   // kịch bản viết theo ô nhịp 60 khung, co lại theo nhịp bài
export const SW = 3414, SH = 2222;
export const W = 1920, H = 1080;
const TOP = 400;   // mép trên màn hình (px trong khung) ở bố cục thường
const NY = 35;     // tâm notch theo chiều dọc trong bản quay
const XF = 10;     // số khung hai cảnh chồng lên nhau lúc chuyển
export const C = { ink: '#1d1d1f', mute: '#6e6e73', acc: '#ff7a35' };
export const FONT = '"SF Pro Display", system-ui, -apple-system, "Helvetica Neue", sans-serif';
const MONO = 'ui-monospace, "SF Mono", Menlo, monospace';
export const clamp = { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' } as const;
export const soft = Easing.bezier(0.2, 0, 0, 1);
export const out = Easing.bezier(0.05, 0.7, 0.1, 1);
const easeIn = Easing.bezier(0.6, 0, 0.9, 0.4);
export const lerp = (a: number, b: number, k: number) => a + (b - a) * k;
const pos = (left: number, top: number): React.CSSProperties => ({ position: 'absolute', left, top });
export const useF = () => useCurrentFrame() / S;
export const q = (n: number) => Math.round(n * S);
const NOTCH_X = 1706;

// ---------- Sân khấu: trắng, tối rất nhẹ ở mép ----------
const Stage: React.FC = () => (
  <AbsoluteFill style={{ background: 'radial-gradient(ellipse 85% 75% at 50% 40%, #ffffff 0%, #ffffff 60%, #f0f0f2 100%)' }} />
);

// ---------- Ảnh bìa nét ----------
// Bản quay nén làm ảnh bìa mờ. Những đoạn ảnh bìa nằm yên đúng ô của app (so khác biệt với một khung mẫu, đo bằng ffmpeg)
// thì phủ ảnh bìa gốc (Apple, 600 px) lên. Toạ độ theo px bản quay (retina 2x).
// big: bảng nhạc mở, ô 104 pt bo 18 pt, huy hiệu Spotify ở góc dưới phải. small: notch thu gọn, ô 25 pt bo 6 pt.
type ArtSpot = { x: number; y: number; s: number; r: number; badge?: { cx: number; cy: number; icon: number }; spans: [number, number][] };
const ART_SPOTS: ArtSpot[] = [
  { x: 1153, y: 112, s: 208, r: 36, badge: { cx: 1348, cy: 307.5, icon: 51 }, spans: [[7.033, 8.183], [19.483, 20.95], [24.0, 24.983], [29.383, 30.3],
    [31.483, 32.583], [40.233, 40.817], [49.167, 49.85], [121.067, 121.767], [135.0, 136.45], [179.583, 180.333], [189.917, 191.3]] },
  { x: 1434, y: 11, s: 50, r: 12, spans: [[0, 6.433], [18.467, 18.9], [30.767, 30.9], [33.05, 37.167], [41.317, 43.65], [50.333, 55.7], [59.467, 68.017],
    [79.65, 88.067], [92.55, 93.167], [102.833, 116.367], [122.25, 132.167], [132.983, 134.4], [151.483, 158.417], [161.6, 166.933], [171.083, 177.033],
    [178.533, 179.0], [183.367, 189.35], [191.767, 193.033], [200.967, 201.817], [207.283, 212.35], [227.617, 229.283]] },
];
// đầu đoạn tính từ khung khớp đầu tiên, cuối đoạn là khung đầu tiên hết khớp
const SharpArt: React.FC<{ t: number }> = ({ t }) => (
  <>
    {ART_SPOTS.filter((a) => a.spans.some(([s0, s1]) => t >= s0 - 0.001 && t < s1 - 0.001)).map((a, i) => (
      <React.Fragment key={i}>
        <Img src={staticFile('cover/love-options.jpg')} style={{ position: 'absolute', left: a.x, top: a.y, width: a.s, height: a.s, borderRadius: a.r }} />
        {a.badge && <Img src={staticFile('apps/spotify.png')} style={{ position: 'absolute', left: a.badge.cx - a.badge.icon / 2, top: a.badge.cy - a.badge.icon / 2,
          width: a.badge.icon, height: a.badge.icon }} />}
      </React.Fragment>
    ))}
  </>
);

// ---------- Màn hình ----------
export const Film: React.FC<{ src: number; rate: number; masks?: Mask[] }> = ({ src, rate, masks }) => {
  const f = useF();
  return (
    <>
      <OffthreadVideo src={staticFile('guide-src60.mp4')} startFrom={Math.round(src * OUT_FPS)} playbackRate={rate} muted
        style={{ position: 'absolute', left: 0, top: 0, width: SW, height: SH }} />
      <SharpArt t={src + (f / FPS) * rate} />
      {(masks ?? []).map((m, i) => <MaskView key={i} m={m} t={(f / FPS) * rate} />)}
    </>
  );
};
// Khung máy quay: tâm ngang cx, bề ngang nhìn thấy vw (px nguồn), mép trên màn hình top. Nội suy vw theo log;
// nội suy vị trí notch (không phải mép trên) để khi lao vào notch, notch đi thẳng tới giữa khung.
export type Key = { f: number; cx: number; vw: number; top?: number; e?: (t: number) => number };
// Giữa các mốc dùng đường Hermite (tiếp tuyến kiểu Catmull-Rom) nên máy quay không khựng lại ở từng mốc;
// đoạn có `e` riêng (lao vào notch, bật ra) giữ easing của nó và hai đầu nối dừng hẳn.
export const view = (keys: Key[], f: number) => {
  const ny = (k: Key) => (k.top ?? TOP) + (NY * W) / k.vw;
  const at = (vw: number, cx: number, y: number) => ({ cx, vw, top: y - (NY * W) / vw });
  if (f <= keys[0].f) return at(keys[0].vw, keys[0].cx, ny(keys[0]));
  for (let i = 1; i < keys.length; i++) {
    if (f > keys[i].f) continue;
    const a = keys[i - 1], b = keys[i];
    const t = (f - a.f) / (b.f - a.f);
    if (b.e) {
      const k = b.e(t);
      return at(Math.exp(lerp(Math.log(a.vw), Math.log(b.vw), k)), lerp(a.cx, b.cx, k), lerp(ny(a), ny(b), k));
    }
    const ch = (g: (k: Key) => number) => {
      const sl = (u: Key, v: Key) => (g(v) - g(u)) / (v.f - u.f);
      const tan = (j: number) => {
        const k = keys[j], p = keys[j - 1], n = keys[j + 1];
        if (k.e || n?.e) return 0;
        if (!p) return 0.5 * sl(k, n);
        if (!n) return 0.5 * sl(p, k);
        const s0 = sl(p, k), s1 = sl(k, n);
        if (s0 * s1 <= 0) return 0;
        const m = (s0 + s1) / 2;
        return Math.sign(m) * Math.min(Math.abs(m), 3 * Math.min(Math.abs(s0), Math.abs(s1)));
      };
      const dt = b.f - a.f, m0 = tan(i - 1) * dt, m1 = tan(i) * dt, t2 = t * t, t3 = t2 * t;
      return (2 * t3 - 3 * t2 + 1) * g(a) + (t3 - 2 * t2 + t) * m0 + (-2 * t3 + 3 * t2) * g(b) + (t3 - t2) * m1;
    };
    return at(Math.exp(ch((k) => Math.log(k.vw))), ch((k) => k.cx), ch(ny));
  }
  const z = keys[keys.length - 1];
  return at(z.vw, z.cx, ny(z));
};
// Thẻ nổi: một vùng của bản quay (px nguồn) tách khỏi màn hình, phóng lên, đổ bóng; `inner` nổi thêm một tầng nữa.
type Lift = { x: number; y: number; w: number; h: number; at: number; scale: number; dy?: number; r?: number; round?: boolean; rot?: number; inner?: Lift };
const liftK = (L: Lift, f: number) => soft(interpolate(f, [L.at, L.at + 16], [0, 1], clamp));
const LiftView: React.FC<{ L: Lift; f: number; s: number; ox: number; oy: number; film: React.ReactNode }> = ({ L, f, s, ox, oy, film }) => {
  const k = liftK(L, f);
  if (k <= 0.001) return null;
  const r = (L.r ?? 36) * s, t = 20 * k;
  return (
    <div style={{ position: 'absolute', left: ox + L.x * s, top: oy + L.y * s, width: L.w * s, height: L.h * s, transformOrigin: L.round ? '50% 50%' : '50% 0%',
      transform: `translateY(${k * (L.dy ?? 22)}px) scale(${1 + (L.scale - 1) * k}) rotate(${(L.rot ?? 0) * k}deg)` }}>
      <div style={{ position: 'absolute', inset: 0, overflow: 'hidden', borderRadius: L.round ? r : `${t}px ${t}px ${r}px ${r}px`, background: '#000',
        boxShadow: `0 ${k * 44}px ${k * 100}px rgba(12,8,24,${0.4 * k}), 0 ${k * 10}px ${k * 26}px rgba(12,8,24,${0.24 * k}), 0 0 0 ${k * 1.5}px rgba(255,255,255,${0.12 * k})` }}>
        <div style={{ position: 'absolute', left: -L.x * s, top: -L.y * s, width: SW * s, height: SH * s }}>{film}</div>
      </div>
      {L.inner && <LiftView L={L.inner} f={f} s={s} ox={-L.x * s} oy={-L.y * s} film={film} />}
    </div>
  );
};
export type Part = { src: number; rate: number; len: number; keys: Key[]; masks?: Mask[]; lift?: Lift; children?: React.ReactNode; rot?: number[] };   // rot: rx0, ry0, rx1, ry1 (độ)
export const Screen: React.FC<Part & { drop?: number }> = ({ src, rate, keys, masks, lift, children, rot, drop = 0 }) => {
  const f = useF();
  const v = view(keys, f), v2 = view(keys, f + 0.5);
  const s = W / v.vw;
  const left = W / 2 - v.cx * s, top = v.top + drop;
  // nhoè theo tốc độ zoom / lia
  void v2;
  // nghiêng 3D như máy quay lượn quanh màn hình; độ nghiêng trôi đều suốt đoạn
  const z = keys[keys.length - 1].f, tk = soft(interpolate(f, [keys[0].f, z > keys[0].f ? z : keys[0].f + 1], [0, 1], clamp));
  const [rx0, ry0, rx1, ry1] = rot ?? [0, 0, 0, 0];
  const rx = lerp(rx0, rx1, tk), ry = lerp(ry0, ry1, tk);
  const k = lift ? liftK(lift, f) : 0;
  const b = 14;
  const film = (
    <div style={{ position: 'absolute', left: 0, top: 0, width: SW, height: SH, transform: `scale(${s})`, transformOrigin: '0 0' }}>
      <Film src={src} rate={rate} masks={masks} />
      {children}
    </div>
  );
  return (
    <div style={{ position: 'absolute', inset: 0, transform: rx || ry ? `perspective(2600px) rotateX(${rx}deg) rotateY(${ry}deg)` : undefined, transformOrigin: '50% 45%' }}>
      <div style={{ position: 'absolute', inset: 0, filter: k > 0.01 ? `brightness(${1 - 0.14 * k})` : undefined }}>
        <div style={{ position: 'absolute', left: left - b, top: top - b, width: SW * s + 2 * b, height: SH * s + 2 * b, borderRadius: 26 + 30 * s, background: '#0c0c0d',
          boxShadow: '0 0 0 1.5px #3b3b3f, 0 40px 120px rgba(0,0,0,.22), 0 10px 30px rgba(0,0,0,.12)' }} />
        <div style={{ position: 'absolute', left, top, width: SW * s, height: SH * s, overflow: 'hidden', borderRadius: 12 + 26 * s }}>{film}</div>
      </div>
      {lift && <LiftView L={lift} f={f} s={s} ox={left} oy={top} film={film} />}
    </div>
  );
};
// Cảnh vào: mờ chồng (fade), quẹt ngang có nhoè ngang (whip), cắt thẳng trên phách kèm giật zoom (cut), hoặc hiện ngay sau cú lao vào notch (dive).
type Enter = 'fade' | 'whip' | 'dive' | 'cut' | 'notch';
type Exit = 'none' | 'whip' | 'drop' | 'hard';
// Quẹt: hai cảnh đi chung một đường ease-in-out quanh phách như một cú lia máy liền, nhoè ngang theo tốc độ.
const WIN = 14;
const whipP = (g: number) => Easing.inOut(Easing.cubic)(interpolate(g, [XF - WIN / 2, XF + WIN / 2], [0, 1], clamp));
const whipV = (g: number) => (whipP(g + 0.5) - whipP(g - 0.5)) * W * 0.3;
const Trans: React.FC<{ first: boolean; enter: Enter; exit: Exit; len: number; id: string; children: React.ReactNode }> = ({ first, enter, exit, len, id, children }) => {
  const f = useF();
  const lead = first ? 0 : XF;
  const g = f - (lead + len - XF);   // khung tính từ đầu đoạn chồng với cảnh sau
  let op = 1, x = 0, bl = 0, hb = 0, sc = 1;
  if (!first) {
    if (enter === 'fade') op = soft(interpolate(f, [0, XF], [0, 1], clamp));
    if (enter === 'whip') { x = (1 - whipP(f)) * W; hb = whipV(f); }
    if (enter === 'dive' || enter === 'notch') op = f < lead ? 0 : 1;
    if (enter === 'cut') { op = f < lead ? 0 : 1; const k = out(interpolate(f, [lead, lead + 12], [0, 1], clamp)); sc = 1.025 - 0.025 * k; }
  }
  if (exit === 'whip') { x -= whipP(g) * W; hb += whipV(g); }
  // cảnh cũ mờ dần sau phách, không biến mất đột ngột sau cảnh mới trong suốt
  if (exit === 'none') op *= 1 - soft(interpolate(g, [XF, 2 * XF], [0, 1], clamp));
  if (exit === 'hard' && g >= XF) op = 0;   // cảnh sau cắt thẳng trên phách: cảnh cũ tắt ngay, không bóng mờ
  const filt = [hb > 0.5 ? `url(#${id})` : '', bl > 0.2 ? `blur(${bl}px)` : ''].join(' ').trim();
  return (
    <AbsoluteFill style={{ opacity: op, transform: x || sc !== 1 ? `translateX(${x}px) scale(${sc})` : undefined, filter: filt || undefined }}>
      <svg width={0} height={0} style={{ position: 'absolute' }}><filter id={id} x="-20%" width="140%"><feGaussianBlur stdDeviation={`${hb} 0`} /></filter></svg>
      {children}
    </AbsoluteFill>
  );
};
// Chuyển cảnh kiểu notch: một khối notch đen mở từ mép trên phủ kín khung đúng phách, rồi thu lại để lộ cảnh mới.
const NW = 12;
const NotchWipe: React.FC<{ half?: boolean }> = ({ half }) => {
  const f = useF();
  if (half && f < NW) return null;   // cảnh trước đã đen: chỉ thu notch lại
  const io = Easing.inOut(Easing.cubic);
  const e = f < NW ? io(f / NW) : 1 - io(Math.min(1, (f - NW) / NW));
  if (e <= 0.002) return null;
  const w = lerp(240, 2600, e), h = lerp(34, 1560, e), r = lerp(20, 220, e);
  return <div style={{ position: 'absolute', left: 960 - w / 2, top: -20, width: w, height: h + 20, background: '#000', borderRadius: `0 0 ${r}px ${r}px`,
    boxShadow: `0 ${40 * e}px ${90 * e}px rgba(0,0,0,${0.3 * e})` }} />;
};
// Các đoạn trong một cảnh nối nhau bằng hoà mờ ngắn (PX khung) thay vì cắt cứng.
const PX = 6;
const PartIn: React.FC<{ on: boolean; children: React.ReactNode }> = ({ on, children }) => {
  const f = useF();
  if (!on) return <>{children}</>;
  const k = soft(interpolate(f, [0, PX], [0, 1], clamp));
  return <AbsoluteFill style={{ opacity: k }}>{children}</AbsoluteFill>;
};
const Shots: React.FC<{ parts: Part[]; first: boolean; exit: Exit; len: number }> = ({ parts, first, exit, len }) => {
  const f = useF();
  const lead = first ? 0 : XF;
  const drop = exit === 'drop' ? Easing.in(Easing.cubic)(interpolate(f, [lead + len - 16, lead + len + XF], [0, 1], clamp)) * 900 : 0;
  let acc = 0;
  return (
    <>
      {parts.map((p, i) => {
        const sh = i === 0 ? lead : PX;
        const from = i === 0 ? 0 : lead + acc - PX;
        const dur = sh + p.len + (i === parts.length - 1 ? XF : 0);
        acc += p.len;
        const lift = p.lift && { ...p.lift, at: p.lift.at + sh, inner: p.lift.inner && { ...p.lift.inner, at: p.lift.inner.at + sh } };
        return (
          <Sequence key={i} from={q(from)} durationInFrames={q(dur)} layout="none">
            <PartIn on={i > 0}>
              <Screen {...p} lift={lift} keys={p.keys.map((k) => ({ ...k, f: k.f + sh }))} drop={drop} />
            </PartIn>
          </Sequence>
        );
      })}
    </>
  );
};
// Một vùng của bản quay (px nguồn) đứng riêng như tấm thẻ nổi giữa sân khấu trắng, hơi nghiêng, bóng đổ dài.
export type Crop = { x: number; y: number; w: number; h: number };
export const CropFilm: React.FC<{ src: number; rate: number; crop: Crop; width: number; masks?: Mask[]; radius?: number }> = ({ src, rate, crop, width, masks, radius = 30 }) => {
  const sc = width / crop.w;
  return (
    <div style={{ position: 'relative', width, height: crop.h * sc, overflow: 'hidden', borderRadius: radius, background: '#000' }}>
      <div style={{ position: 'absolute', left: -crop.x * sc, top: -crop.y * sc, width: SW, height: SH, transform: `scale(${sc})`, transformOrigin: '0 0' }}>
        <Film src={src} rate={rate} masks={masks} />
      </div>
    </div>
  );
};
type CardSpec = { src: number; rate: number; crop: Crop; width: number; masks?: Mask[] };
const CardShot: React.FC<{ c: CardSpec; text: 'left' | 'right'; lead: number; len: number }> = ({ c, text, lead, len }) => {
  const f = useF() - lead;
  const k = out(interpolate(f, [-lead, 20], [0, 1], clamp));
  const dir = text === 'left' ? -1 : 1;
  const cx = text === 'left' ? 1340 : 580;
  const h = c.crop.h * (c.width / c.crop.w);
  const drift = f / len;
  return (
    <AbsoluteFill style={{ perspective: 1900 }}>
      <div style={{ position: 'absolute', left: cx - c.width * 0.42, top: 540 + h / 2 + 50, width: c.width * 0.84, height: 60, borderRadius: '50%', background: 'rgba(20,16,30,.22)', filter: 'blur(28px)', opacity: k }} />
      <div style={{ position: 'absolute', left: cx - c.width / 2, top: 540 - h / 2, width: c.width, height: h, opacity: k,
        transform: `translateY(${(1 - k) * 90 + Math.sin(f / 34) * 5}px) rotateY(${dir * (lerp(16, 6, k) - 2 * drift)}deg) rotateX(${lerp(8, 3, k)}deg) scale(${lerp(0.9, 1, k) + 0.04 * drift})`,
        borderRadius: 30, boxShadow: '0 70px 130px rgba(20,16,30,.30), 0 20px 44px rgba(20,16,30,.20)' }}>
        <CropFilm src={c.src} rate={c.rate} crop={c.crop} width={c.width} masks={c.masks} />
      </div>
    </AbsoluteFill>
  );
};
// Một ô nhịp chữ to trên nền đen, mỗi phách một từ, cắt thẳng theo trống.
const Beats: React.FC<{ words: string[]; top?: boolean }> = ({ words, top: high }) => {
  const f = useF();
  return (
    <AbsoluteFill style={high ? { display: 'grid', placeItems: 'center', height: TOP - 40 } : { display: 'grid', placeItems: 'center' }}>
      <div style={{ ...base(high ? 128 : 190, 700), display: 'flex', gap: '0.24em', letterSpacing: '-0.04em', color: C.ink }}>
        {words.map((w, i) => <Slot key={i} w={w} at={i * BEAT - 2} grad={i === words.length - 1} />)}
      </div>
    </AbsoluteFill>
  );
};
// Bốn giao diện: bốn tấm thẻ cùng một bảng nhạc, nối nhau vào trên từng phách, xếp thành hình quạt.
const THEMES: { src: number; crop: Crop; name: string }[] = [
  { src: 189.6, crop: { x: 1115, y: 0, w: 1180, h: 372 }, name: 'Mặc định' },
  { src: 195.05, crop: { x: 1111, y: 0, w: 1190, h: 385 }, name: 'Pixel 8-bit' },
  { src: 199.75, crop: { x: 1116, y: 0, w: 1176, h: 388 }, name: 'Cassette' },
  { src: 202.82, crop: { x: 1115, y: 0, w: 1180, h: 380 }, name: 'Béret' },
];
const ThemeFan: React.FC<{ lead: number; len: number }> = ({ lead, len }) => {
  const f = useF() - lead;
  const CW = 400;
  return (
    <AbsoluteFill style={{ perspective: 2200 }}>
      {THEMES.map((t, i) => {
        const at = i * BEAT;
        const k = out(interpolate(f, [at, at + 14], [0, 1], clamp));
        const p = i - 1.5;
        const spread = soft(interpolate(f, [0, len], [0, 1], clamp));
        const x = 960 + p * (CW + 30 + 14 * spread) - CW / 2;
        return (
          <div key={i} style={{ position: 'absolute', left: x, top: 470, width: CW, opacity: k,
            transform: `translateY(${(1 - k) * 160 + Math.sin(f / 30 + i) * 4}px) rotateY(${-p * 9}deg) rotateZ(${(1 - k) * p * 4}deg) scale(${lerp(0.85, 1, k)})` }}>
            <div style={{ borderRadius: 22, boxShadow: '0 50px 90px rgba(20,16,30,.28), 0 14px 30px rgba(20,16,30,.18)' }}>
              <Sequence from={q(lead + at)} layout="none"><CropFilm src={t.src} rate={0.25} crop={t.crop} width={CW} radius={22} /></Sequence>
            </div>
            <div style={{ marginTop: 26, textAlign: 'center', font: `600 30px ${FONT}`, color: C.ink, letterSpacing: '-0.02em' }}>{t.name}</div>
          </div>
        );
      })}
    </AbsoluteFill>
  );
};
// Giật zoom: đoạn mới hiện ra hơi to và nhoè rồi về đúng cỡ trong 8 khung.

// ---------- Chữ ----------
// Kiểu chữ keynote: SF Pro (system-ui), chữ đen trơn, từng từ trồi lên từ sau một đường cắt rồi đứng yên.
// type: một câu; punch: câu đậm, to; swap: câu đầu trôi lên biến mất, câu sau trồi lên thay; body: nhiều dòng, từ trong [ ] đen, còn lại xám; roll: tên lăn.
type Style = 'type' | 'punch' | 'swap' | 'body' | 'roll';
export type Ln = { align?: 'left' | 'center'; t: string; s: Style; at: number; until?: number; size?: number; hot?: boolean; roll?: string[]; gap?: number; color?: string; weight?: number; punch?: string; pAt?: number; pSize?: number; abs?: boolean };
const GREY = '#86868b';
export const base = (size: number, weight = 600): React.CSSProperties => ({ font: `${weight} ${size}px/1.12 ${FONT}`, letterSpacing: '-0.025em', whiteSpace: 'pre' });
let ctx: CanvasRenderingContext2D | null = null;
const measure = (t: string, size: number, weight = 600) => {
  if (typeof document === 'undefined') return t.length * size * 0.55;
  ctx = ctx ?? document.createElement('canvas').getContext('2d');
  if (!ctx) return t.length * size * 0.55;
  ctx.font = `${weight} ${size}px ${FONT}`;
  return ctx.measureText(t).width - 0.025 * size * t.length;
};
// Một từ trong khe cắt: vào từ dưới (at), ra lên trên (outAt). Khe có lề trên cho dấu tiếng Việt.
const GRAD = 'linear-gradient(90deg, #0a5cf5 0%, #2f8bff 55%, #6db9ff 100%)';
export const Slot: React.FC<{ w: string; at: number; outAt?: number; color?: string; grad?: boolean }> = ({ w, at, outAt, color, grad }) => {
  const f = useF();
  const k = out(interpolate(f, [at, at + 14], [0, 1], clamp));
  const e = outAt === undefined ? 0 : easeIn(interpolate(f, [outAt, outAt + 9], [0, 1], clamp));
  return (
    <span style={{ display: 'inline-block', overflow: 'hidden', padding: '0.24em 0.03em 0.16em', margin: '-0.24em -0.03em -0.16em', verticalAlign: 'top' }}>
      <span style={{ display: 'inline-block', transform: `translateY(${(1 - k) * 140 - e * 140}%)`, opacity: Math.min(1, k * 3) * (1 - e),   // ẩn hẳn ngoài khe: dấu nặng, chân chữ g, y không còn sót lại
        ...(grad ? { backgroundImage: GRAD, WebkitBackgroundClip: 'text', backgroundClip: 'text', color: 'transparent' } : { color }) }}>{w}</span>
    </span>
  );
};
const Reveal: React.FC<{ t: string; at: number; outAt?: number; size: number; weight?: number; color?: string; align?: 'left' | 'center'; grad?: boolean }> = ({ t, at, outAt, size, weight = 600, color = C.ink, align = 'center', grad }) => (
  <div style={{ ...base(size, weight), color, display: 'flex', gap: '0.24em', justifyContent: align === 'left' ? 'flex-start' : 'center' }}>
    {t.split(' ').map((w, i) => <Slot key={i} w={w} at={at + i * 1.6} outAt={outAt === undefined ? undefined : outAt + i * 0.8} grad={grad} />)}
  </div>
);
const Type: React.FC<Ln & { outAt?: number }> = ({ t, at, outAt, size = 96, color, weight, align }) => <Reveal t={t} at={at} outAt={outAt} size={size} weight={weight} color={color} align={align} />;
const Punch: React.FC<Ln> = ({ t, at, size = 140, color, weight = 700, align }) => <Reveal t={t} at={at} size={size} weight={weight} color={color} align={align} grad={color !== '#fff'} />;
const Swap: React.FC<Ln> = (l) => {
  const pAt = l.pAt ?? l.at + 26;
  return (
    <div style={{ display: 'grid', placeItems: l.align === 'left' ? 'center start' : 'center' }}>
      <div style={{ gridArea: '1 / 1' }}><Type {...l} outAt={pAt} /></div>
      <div style={{ gridArea: '1 / 1' }}><Punch {...l} t={l.punch ?? ''} at={pAt + 3} size={l.pSize ?? 140} /></div>
    </div>
  );
};
const Body: React.FC<Ln> = ({ t, at, size = 88, color = C.ink, align }) => {
  const light = color === '#fff';
  const anyAcc = t.includes('[');
  const rows: { w: string; acc: boolean; i: number }[][] = [[]];
  let acc = false, i = 0;
  for (const w of t.split(' ')) {
    if (w === '/') { rows.push([]); continue; }
    if (w.startsWith('[')) acc = true;
    rows[rows.length - 1].push({ w: w.replace(/[*[\]_]/g, ''), acc, i: i++ });
    if (w.includes(']')) acc = false;
  }
  const dim = light ? 'rgba(255,255,255,.62)' : GREY;
  return (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: align === 'left' ? 'flex-start' : 'center' }}>
      {rows.map((r, ri) => (
        <div key={ri} style={{ ...base(size), display: 'flex', gap: '0.24em' }}>
          {r.map((w) => <Slot key={w.i} w={w.w} at={at + w.i * 1.8} color={!anyAcc || w.acc ? color : dim} grad={anyAcc && w.acc && !light} />)}
        </div>
      ))}
    </div>
  );
};
// Ô chữ lăn lên, dừng ở từ cuối; khung co giãn theo bề ngang từ.
const Roll: React.FC<Ln> = ({ roll = [], at, size = 120, gap = 7, color = C.ink, weight = 600 }) => {
  const f = useF();
  const raw = (f - at) / gap;
  const j = Math.max(0, Math.min(roll.length - 1, Math.floor(raw)));
  const k = soft(Math.min(1, Math.max(0, ((raw - j) * gap) / 8)));
  const prev = j > 0 ? roll[j - 1] : '';
  const wid = lerp(measure(prev, size, weight), measure(roll[j], size, weight), j === 0 ? 1 : k) + size * 0.12;
  const appear = out(interpolate(f, [at, at + 12], [0, 1], clamp));
  return (
    <div style={{ ...base(size, weight), color, position: 'relative', width: wid, height: size * 1.25, overflow: 'hidden' }}>
      {j > 0 && k < 1 && <div style={{ position: 'absolute', left: 0, right: 0, textAlign: 'center', transform: `translateY(${-k * 100}%)` }}>{prev}</div>}
      <div style={{ position: 'absolute', left: 0, right: 0, textAlign: 'center', transform: `translateY(${(1 - (j === 0 ? appear : k)) * 100}%)` }}>{roll[j]}</div>
    </div>
  );
};
const LINE: Record<Style, React.FC<Ln>> = { type: Type, punch: Punch, swap: Swap, body: Body, roll: Roll };
// Mọi dòng chồng cùng một ô; dòng có `until` mờ đi để dòng sau thay chỗ.
// Bố cục thường: chữ giữa khoảng trống phía trên màn hình. Cảnh cận (pill): chữ nằm trên một thẻ kính mờ ở dưới khung.
export const Words: React.FC<{ lines: Ln[]; len: number; pill?: boolean; side?: 'left' | 'right' }> = ({ lines, len, pill, side }) => {
  const f = useF();
  const x = interpolate(f, [len - 8, len], [0, 1], clamp);
  const stack = lines.map((l, i) => {
    const X = LINE[l.s];
    const o = l.until === undefined ? 1 : interpolate(f, [l.until, l.until + 6], [1, 0], clamp);
    if (o <= 0) return null;
    return <div key={i} style={{ gridArea: '1 / 1', opacity: o }}><X {...l} color={pill ? '#fff' : l.color} align={side ? 'left' : l.align} /></div>;
  });
  if (pill) {
    const k = soft(interpolate(f, [0, 14], [0, 1], clamp));
    return (
      <AbsoluteFill style={{ opacity: 1 - x }}>
        <AbsoluteFill style={{ background: 'linear-gradient(to top, rgba(0,0,0,.62) 0%, rgba(0,0,0,.25) 30%, rgba(0,0,0,0) 52%)', opacity: k }} />
        <div style={{ position: 'absolute', left: 0, right: 0, bottom: 84, display: 'grid', placeItems: 'center' }}>{stack}</div>
      </AbsoluteFill>
    );
  }
  if (side) {
    return (
      <div style={{ position: 'absolute', left: side === 'left' ? 140 : 1170, width: 680, top: 0, bottom: 0, display: 'grid', placeItems: 'center start', opacity: 1 - x, transform: `translateY(${-x * 16}px)` }}>
        {stack}
      </div>
    );
  }
  return (
    <div style={{ position: 'absolute', left: 0, right: 0, top: 0, height: TOP, display: 'grid', placeItems: 'center', opacity: 1 - x, transform: `translateY(${-x * 16}px)` }}>
      {stack}
    </div>
  );
};

// ---------- Mở đầu: icon thật của các app trôi quanh máy rồi xoáy vào notch; máy quay lao thẳng vào notch ----------
export const T = 132;
// Icon xuất bằng NSWorkspace vào public/apps. Ảnh có lề trong suốt quanh khung icon nên vẽ to hơn ô một chút.
const APPS = ['calendar', 'music', 'finder', 'notes', 'claude', 'terminal', 'activity-monitor', 'zalo', 'spotify', 'chatgpt', 'visual-studio-code', 'notion'];
export const ICONS: React.ReactNode[] = APPS.map((n) => (
  <Img src={staticFile(`apps/${n}.png`)} style={{ position: 'absolute', left: -T * 0.12, top: -T * 0.12, width: T * 1.24, height: T * 1.24,
    filter: 'drop-shadow(0 16px 20px rgba(30,24,50,.18)) drop-shadow(0 2px 4px rgba(30,24,50,.14))' }} />
));
export const seed = (i: number, k: number) => { const x = Math.sin(i * 91.7 + k * 47.3) * 43758.5; return x - Math.floor(x); };
export const HOME: [number, number][] = [[300, 430], [1590, 820], [1420, 620], [520, 800], [700, 560], [140, 700], [430, 610], [1770, 560], [1220, 840], [1610, 400], [1180, 470], [260, 960]];
const SUCK = 48;   // khung bắt đầu cuốn
const DIVE_VW = 110, DIVE_TOP = H / 2 - (NY * W) / DIVE_VW;   // notch phủ kín khung
const INTRO_KEYS: Key[] = [
  { f: 0, cx: SW / 2, vw: SW * 1.5, top: 1100 }, { f: 24, cx: SW / 2, vw: SW * 1.45, top: TOP }, { f: 84, cx: SW / 2, vw: SW * 1.32 },
  { f: 98, cx: NOTCH_X, vw: 1950 }, { f: 120, cx: NOTCH_X, vw: DIVE_VW, top: DIVE_TOP, e: easeIn }];
// Notch thật lúc 5,8 s: x 1421..1989, cao 73 px nguồn. Cuối phần dạo, viên đen đổi dáng đúng bằng notch đó ở tỉ lệ PS,
// rồi cảnh kế cắt thẳng vào bản quay với notch nằm đúng chỗ (cắt khớp trên drop).
const PS = 1.25, PILL_W = 568 * PS, PILL_H = 73 * PS;
const IconStorm: React.FC = () => {
  const f = useF() / R;
  const nx = 960, ny = 540;
  const items = ICONS.map((icon, i) => {
    const [px, py] = HOME[i];
    const depth = 0.88 + seed(i, 4) * 0.36;
    const hx = px + Math.sin(f / 30 + i) * 18 * depth, hy = py + Math.cos(f / 25 + i * 2) * 14 * depth - (1 - Math.min(1, f / 40)) * 60 * depth;
    const enter = out(interpolate(f, [i * 1.6, i * 1.6 + 24], [0, 1], clamp));
    const s0 = SUCK + i * 2.6;
    const p = Easing.in(Easing.cubic)(interpolate(f, [s0, s0 + 20], [0, 1], clamp));
    const dx = hx - nx, dy = hy - ny;
    const r = Math.hypot(dx, dy) * (1 - p), ph = Math.atan2(dy, dx) + p * 0.9 * (i % 2 ? 1 : -1);
    const x = lerp(nx + (hx - nx) * 1.3, nx + Math.cos(ph) * r, enter), y = lerp(ny + (hy - ny) * 1.3, ny + Math.sin(ph) * r, enter);
    const sc = depth * lerp(0.6, 1, enter) * (1 - 0.85 * p);
    const op = enter * (1 - interpolate(p, [0.75, 1], [0, 1], clamp));
    const rot = Math.sin(f / 22 + i * 1.3) * 4 + (i % 2 ? 1 : -1) * p * 90;
    return { icon, x, y, sc, op, rot, depth, i, done: p };
  }).sort((a, b) => a.depth - b.depth);
  // viên notch: hiện ra, phình nhẹ mỗi lần nuốt một icon, rồi đổi dáng thành notch thật
  const appear = spring({ frame: f - 8, fps: 30, config: { damping: 15, stiffness: 120 } });
  const eaten = items.reduce((a, it) => a + interpolate(it.done, [0.9, 1], [0, 1], clamp), 0);
  const gulp = items.reduce((a, it) => a + Math.sin(Math.PI * interpolate(it.done, [0.9, 1], [0, 1], clamp)), 0);
  const m = Easing.inOut(Easing.cubic)(interpolate(f, [94, 118], [0, 1], clamp));
  const w0 = 230 + eaten * 12 + gulp * 18, h0 = 70 + gulp * 6;
  const w = lerp(w0, PILL_W, m), h = lerp(h0, PILL_H, m);
  const rt = lerp(h0 / 2, 0, m), rb = lerp(h0 / 2, 16 * PS, m);
  return (
    <>
      {items.map((it) => it.op > 0.01 && (
        <div key={it.i} style={{ ...pos(it.x - T / 2, it.y - T / 2), width: T, height: T, opacity: it.op, transform: `rotate(${it.rot}deg) scale(${it.sc})` }}>{it.icon}</div>
      ))}
      <div style={{ position: 'absolute', left: nx - w / 2, top: ny - h / 2, width: w, height: h, background: '#000', borderRadius: `${rt}px ${rt}px ${rb}px ${rb}px`,
        transform: `scale(${appear})`, boxShadow: `0 ${24 * (1 - m)}px ${50 * (1 - m)}px rgba(0,0,0,${0.22 * (1 - m)})` }} />
    </>
  );
};

// ---------- Chi tiết riêng ----------
const PERM_SRC = 37.383, PERM_RATE = 0.5, CLICK = 82;   // bấm Allow ở 38.75 s; tốc độ 0.5 để mỗi khung gốc lặp đúng hai lần, không khựng
const ALLOW = { x: 2205, y: 333 };
const ClickRing: React.FC = () => {
  const f = useF();
  const r = interpolate(f, [CLICK, CLICK + 16], [0, 1], clamp);
  if (r <= 0 || r >= 1) return null;
  const k = out(r);
  return <div style={{ position: 'absolute', left: ALLOW.x - 120, top: ALLOW.y - 120, width: 240, height: 240, borderRadius: '50%', opacity: 1 - r,
    transform: `scale(${0.45 + k * 0.9})`, background: 'radial-gradient(circle, rgba(255,170,110,.75) 0%, rgba(255,122,53,.35) 38%, rgba(255,122,53,0) 70%)' }} />;
};

export const Cta: React.FC = () => {
  const f = useF();
  const k = out(interpolate(f, [2, 26], [0, 1], clamp));
  const icon = spring({ frame: f - BEAT * 2, fps: FPS, config: { damping: 200, mass: 1, stiffness: 90 } });
  const url = 'getroost.site';
  const typed = Math.floor(interpolate(f, [BEAT * 4, BEAT * 4 + 16], [0, url.length], clamp));
  const caret = f >= BEAT * 4 - 4 && Math.floor(f / 8) % 2 === 0;
  const free = soft(interpolate(f, [BEAT * 5, BEAT * 5 + 16], [0, 1], clamp));
  const zs = 0.95 + 0.08 * (f / (BAR * 3));
  return (
    <AbsoluteFill style={{ background: '#fff', opacity: soft(interpolate(f, [0, 8], [0, 1], clamp)) }}>
      {/* chữ Roost khoét lộ hình nền thật của máy: lớp trắng hoà trộn kiểu screen, chữ đen thành ô cửa */}
      <AbsoluteFill style={{ isolation: 'isolate' }}>
        <div style={{ position: 'absolute', left: 960 - 2000 * zs, top: 470 - 1350 * zs, width: SW, height: SH, transform: `scale(${zs})`, transformOrigin: '0 0' }}>
          <Film src={2.2} rate={0.3} />
        </div>
        <AbsoluteFill style={{ background: '#fff', mixBlendMode: 'screen', display: 'grid', placeItems: 'center' }}>
          <div style={{ ...base(330, 800), color: '#000', letterSpacing: `${lerp(0.04, -0.055, k)}em`, transform: `translateY(${-70 + (1 - k) * 40}px) scale(${lerp(1.25, 1, k)})`, opacity: k }}>Roost</div>
        </AbsoluteFill>
      </AbsoluteFill>
      <Img src={staticFile('icon.png')} style={{ position: 'absolute', left: 960 - 60, top: 120, width: 120, height: 120, opacity: icon, transform: `translateY(${(1 - icon) * 30}px)`,
        filter: 'drop-shadow(0 20px 34px rgba(0,0,0,.22))' }} />
      <div style={{ position: 'absolute', left: 0, right: 0, top: 650 }}><Reveal t="Notch MacBook, dùng cho đáng." at={BEAT * 2.5} size={52} weight={600} /></div>
      <div style={{ position: 'absolute', left: 0, right: 0, top: 760, textAlign: 'center', font: `600 38px ${MONO}`, color: C.ink }}>
        {url.slice(0, typed)}<span style={{ opacity: caret ? 1 : 0, color: C.mute }}>▍</span>
      </div>
      <div style={{ position: 'absolute', left: 0, right: 0, top: 830, textAlign: 'center', font: `500 28px ${FONT}`, color: C.mute, opacity: free }}>Miễn phí, mã nguồn mở</div>
    </AbsoluteFill>
  );
};

// Mèo trên bàn phím: ba trạng thái theo Claude Code, mỗi thẻ vào sau hai phách.
export const PET_CROP: Crop = { x: 2990, y: 1790, w: 440, h: 440 };
const TRAY_M = M.tray.map((m) => ({ ...m, from: 1.35 }));   // khay mở sau 1,35 s của đoạn kéo thả
export const PETS = [{ src: 39.6, name: 'Đang nghĩ' }, { src: 37.0, name: 'Gọi bạn' }, { src: 43.4, name: 'Xong rồi!' }];
export const PetTrio: React.FC<{ lead: number }> = ({ lead }) => {
  const f = useF() - lead;
  const CW = 440;
  return (
    <AbsoluteFill style={{ perspective: 2000 }}>
      {PETS.map((p, i) => {
        const at = i * BEAT * 2;
        const k = out(interpolate(f, [at, at + 16], [0, 1], clamp));
        if (k <= 0) return null;
        return (
          <div key={i} style={{ position: 'absolute', left: 960 + (i - 1) * (CW + 70) - CW / 2, top: 420, width: CW, opacity: k,
            transform: `translateY(${(1 - k) * 120 + Math.sin(f / 28 + i * 1.7) * 5}px) rotateY(${(1 - i) * 8}deg) scale(${lerp(0.88, 1, k)})` }}>
            <div style={{ borderRadius: 34, boxShadow: '0 50px 90px rgba(20,16,30,.28), 0 14px 30px rgba(20,16,30,.18)' }}>
              <Sequence from={q(lead + at)} layout="none"><CropFilm src={p.src} rate={0.5} crop={PET_CROP} width={CW} radius={34} /></Sequence>
            </div>
            <div style={{ marginTop: 28, textAlign: 'center', font: `600 38px ${FONT}`, color: C.ink, letterSpacing: '-0.02em' }}>{p.name}</div>
          </div>
        );
      })}
    </AbsoluteFill>
  );
};
// Đoạn dồn trước drop 2: bảng deploy thật nổi phía trên, chữ khổng lồ phía dưới đổi theo từng chặng, đếm ngược ở ô nhịp cuối.
// Bản quay chạy liền một mạch (tốc độ 1): notch mở bảng Deploy, Building, Tests passed, rồi thu về vòng 100% ngay trước drop.
const SHIP_CROP: Crop = { x: 1300, y: 0, w: 800, h: 220 };
const SHIP_WORDS = [
  { at: 0, t: 'Build.' }, { at: 2 * BAR, t: 'Test.' }, { at: 4 * BAR, t: 'Deploy.' }, { at: 6 * BAR, t: 'Sắp' }, { at: 6 * BAR + 2 * BEAT, t: 'xong…' },
  { at: 7 * BAR, t: '3' }, { at: 7 * BAR + BEAT, t: '2' }, { at: 7 * BAR + 2 * BEAT, t: '1' }];
const Ship: React.FC<{ lead: number; len: number }> = ({ lead, len }) => {
  const f = useF() - lead;
  const g = interpolate(f, [-lead, len], [0, 1], clamp);
  const pulse = f > 6 * BAR ? Math.exp(-(f % BEAT) / 4) * (f > 7 * BAR ? 1 : 0.5) : 0;
  const k = out(interpolate(f, [-lead, 16], [0, 1], clamp));
  const CW = 1240, ch = (SHIP_CROP.h * CW) / SHIP_CROP.w;
  return (
    <AbsoluteFill style={{ perspective: 1800 }}>
      <div style={{ position: 'absolute', left: 960 - CW / 2, top: 120, width: CW, borderRadius: 34, opacity: k,
        transform: `translateY(${(1 - k) * -80}px) rotateX(${lerp(16, 3, soft(g))}deg) scale(${lerp(0.9, 1.06, soft(g)) + pulse * 0.025}) translateX(${pulse * (Math.floor(f / BEAT) % 2 ? 5 : -5)}px)`,
        boxShadow: '0 60px 120px rgba(20,16,30,.32), 0 16px 36px rgba(20,16,30,.2)' }}>
        <CropFilm src={88.73} rate={1} crop={SHIP_CROP} width={CW} radius={34} />
      </div>
      <div style={{ position: 'absolute', left: 150, right: 150, top: 120 + ch + 130, height: 380, display: 'grid', alignItems: 'end' }}>
        {SHIP_WORDS.map((w, i) => {
          const nx = SHIP_WORDS[i + 1];
          if (f < w.at - 2 || (nx && f > nx.at + 12)) return null;
          return <div key={i} style={{ gridArea: '1 / 1', ...base(w.t.length < 3 ? 340 : 290, 700), color: C.ink, letterSpacing: '-0.05em' }}>
            <Slot w={w.t} at={w.at} outAt={nx ? nx.at - 1 : undefined} />
          </div>;
        })}
      </div>
      {/* vạch tiến độ của chính đoạn dồn */}
      <div style={{ position: 'absolute', left: 150, bottom: 70, height: 6, width: 1620 * g, background: C.ink, borderRadius: 3 }} />
    </AbsoluteFill>
  );
};
// Drop 2: deploy xong, mèo tung pháo giấy.
const Done: React.FC<{ lead: number }> = ({ lead }) => {
  const f = useF() - lead;
  const k = out(interpolate(f, [0, 12], [0, 1], clamp));
  return (
    <AbsoluteFill>
      <div style={{ position: 'absolute', left: 150, top: 0, bottom: 0, display: 'grid', alignItems: 'center' }}>
        <div style={{ ...base(330, 700), color: C.ink, letterSpacing: '-0.05em' }}><Slot w="Xong." at={0} /></div>
      </div>
      <div style={{ position: 'absolute', left: 1060, top: 190, width: 700, borderRadius: 48, opacity: k, transform: `scale(${lerp(1.15, 1, k)}) rotate(${(1 - k) * 4}deg)`,
        boxShadow: '0 60px 120px rgba(20,16,30,.32), 0 16px 36px rgba(20,16,30,.2)' }}>
        <Sequence from={q(lead)} layout="none"><CropFilm src={43.45} rate={0.5} crop={PET_CROP} width={700} radius={48} /></Sequence>
      </div>
    </AbsoluteFill>
  );
};

// ---------- Kịch bản ----------
const NV = 1680;   // khung nhìn thường cho bảng notch
const top = (vw0: number, vw1: number, len: number, cx = 1705): Key[] => [{ f: 0, cx, vw: vw0 }, { f: len, cx, vw: vw1 }];
// Cảnh cận: đẩy máy quay từ bố cục thường lên sát notch, màn hình tràn khung.
const push = (vw: number, vw1: number, len: number, cx = 1705): Key[] => [{ f: 0, cx, vw: 1750 }, { f: 26, cx, vw, top: 0 }, { f: len, cx, vw: vw1, top: 0 }];
const panel = (h: number, at: number, scale: number, x = 1115, w = 1180): Lift => ({ x, y: 0, w, h, at, scale });
type Scene = { bars: number; text: Ln[]; parts: Part[]; enter?: Enter; drop?: boolean; pill?: boolean;
  card?: CardSpec; side?: 'left' | 'right'; beats?: string[]; fan?: boolean; pets?: boolean; ship?: boolean; done?: boolean };
const top0 = (k: Key): Key => ({ ...k, top: 0 });
// Theo bài: 2 ô nhịp dạo, drop 1 (17 ô), nghỉ (7 ô, cảnh chậm), dồn (8 ô, chồng thẻ), drop 2 (logo).
// Tốc độ phát chỉ dùng 0.5, 1, 2 để khung gốc lặp đều.
const SCENES: Scene[] = [
  { bars: 2, text: [{ t: 'Lịch, nhạc, tệp, Claude…', s: 'swap', at: 6, size: 84, punch: 'Gom hết vào notch.', pAt: 56, pSize: 116 }], parts: [] },
  // drop: cắt khớp từ viên notch sang notch thật, máy quay lùi ra thấy cả màn hình nghiêng
  { bars: 1, enter: 'cut', text: [], beats: ['Không', 'cần', 'mở', 'app.'],
    parts: [{ src: 5.2, rate: 1, len: 60, rot: [0, 0, 22, -10],
      keys: [{ f: 0, cx: 1705, vw: W / PS, top: 540 - PILL_H / 2 }, { f: 36, cx: 1705, vw: 3900, top: 430, e: out }, { f: 60, cx: 1705, vw: 4050, top: 430 }] }] },
  { bars: 3, text: [
      { t: 'Khi Claude Code cần', s: 'swap', at: 12, punch: 'xin quyền?', pAt: 36, until: CLICK - 4, abs: true },
      { t: 'Duyệt.', s: 'punch', at: CLICK - 1, abs: true }],
    parts: [{ src: PERM_SRC, rate: PERM_RATE, len: 180, children: <ClickRing />, lift: panel(376, 46, 1.05),
      keys: [{ f: 0, cx: 1705, vw: 2500 }, { f: 40, cx: 1705, vw: NV },
        { f: 84, cx: 1990, vw: 1300 }, { f: 180, cx: 2000, vw: 1240 }] }] },
  { bars: 2, enter: 'cut', side: 'left', card: { src: 45.0, rate: 0.5, crop: { x: 1115, y: 0, w: 1180, h: 516 }, width: 1000 }, parts: [],
    text: [{ t: 'Claude hỏi, / bạn chọn / [ngay trên notch.]', s: 'body', at: 8, size: 86 }] },
  { bars: 2, enter: 'fade', pill: true, text: [{ t: 'CPU, RAM, pin,', s: 'swap', at: 4, size: 76, punch: 'cả máy Mac.', pAt: 36, pSize: 104 }],
    parts: [{ src: 139.2, rate: 0.5, len: 120, keys: [{ f: 0, cx: 1705, vw: 1560, top: 0 }, { f: 120, cx: 1705, vw: 1360, top: 0 }] }] },
  { bars: 2, enter: 'cut', side: 'right', card: { src: 13.9, rate: 0.5, crop: { x: 1115, y: 0, w: 1180, h: 373 }, width: 920 }, parts: [],
    text: [{ t: 'Hạn mức / [Claude và Codex,] / luôn trong tầm mắt.', s: 'body', at: 8, size: 80 }] },
  { bars: 2, enter: 'fade', pill: true, text: [{ t: 'Kéo một tệp,', s: 'swap', at: 8, size: 76, punch: 'thả vào notch.', pAt: 54, pSize: 100 }],
    parts: [{ src: 165.9, rate: 1, len: 120, masks: [{ k: 'blur', x: 1140, y: 1000, w: 1390, h: 670 }, ...TRAY_M],
      keys: [{ f: 0, cx: 1707, vw: 3000, top: 0 }, { f: 34, cx: 1707, vw: 2860, top: 0 }, { f: 66, cx: 1705, vw: 1500, top: 0 }, { f: 120, cx: 1705, vw: 1400, top: 0 }] }] },
  { bars: 2, enter: 'fade', text: [{ t: 'Bài đang nghe,', s: 'swap', at: 6, punch: 'kèm cả lời.', pAt: 58 }],
    parts: [
      { src: 189.6, rate: 0.5, len: 60, lift: { ...panel(372, 8, 1.05), inner: { x: 1150, y: 108, w: 216, h: 216, at: 20, scale: 1.45, dy: 6, r: 26, round: true, rot: -4 } },
        keys: top(1900, NV, 60) },
      { src: 222.3, rate: 1, len: 60, keys: [{ f: 0, cx: 1460, vw: 1150 }, { f: 60, cx: 1460, vw: 1050 }] }] },
  { bars: 1, enter: 'cut', pill: true, text: [{ t: 'Hẹn giờ tắt nhạc.', s: 'punch', at: 4, size: 92 }],
    parts: [{ src: 219.2, rate: 0.5, len: 60, keys: [{ f: 0, cx: 1760, vw: 1500, top: 0 }, { f: 60, cx: 1760, vw: 1380, top: 0 }] }] },
  { bars: 1, enter: 'cut', text: [], parts: [], beats: ['Còn', 'có', 'cả', 'mèo.'] },
  // nghỉ
  { bars: 3, enter: 'fade', pets: true, parts: [], text: [{ t: 'Mèo theo nhịp', s: 'swap', at: 6, size: 92, punch: 'Claude Code.', pAt: 74, pSize: 110 }] },
  { bars: 2, pill: true, text: [{ t: 'Đổi giao diện,', s: 'swap', at: 8, size: 76, punch: 'notch đổi theo ngay.', pAt: 52, pSize: 96 }],
    parts: [{ src: 195.3, rate: 2, len: 120, keys: [{ f: 0, cx: 1720, vw: 3000, top: 0 }, { f: 120, cx: 1720, vw: 2700, top: 0 }] }] },
  { bars: 3, fan: true, parts: [], text: [{ t: 'Một notch,', s: 'swap', at: 2, size: 96, punch: 'bốn giao diện.', pAt: 40, pSize: 110 }] },
  // dồn tới drop 2
  { bars: 8, enter: 'fade', ship: true, parts: [], text: [] },
  { bars: 1, enter: 'cut', done: true, parts: [], text: [] },
];
// Co mọi mốc khung của kịch bản (viết theo ô nhịp 60 khung) theo nhịp bài. Dòng `abs` bám theo bản quay nên giữ nguyên.
const sk = (k: Key): Key => ({ ...k, f: k.f * R });
const sl = (L?: Lift): Lift | undefined => L && { ...L, at: L.at * R, inner: sl(L.inner) };
const tilt = (sc: Scene, i: number): Scene => {
  const tot = sc.parts.reduce((a, p) => a + p.len, 0);
  let acc = 0;
  const sg = i % 2 ? 1 : -1;
  return { ...sc, parts: sc.parts.map((p) => {
    const macro = p.keys.some((k) => k.top === 0);
    const [ax, ay, bx, by] = macro ? [9, 6 * sg, 4, 2 * sg] : [15, 10 * sg, 7, 4 * sg];
    const t0 = acc / tot, t1 = (acc + p.len) / tot;
    acc += p.len;
    return p.rot ? p : { ...p, rot: [lerp(ax, bx, t0), lerp(ay, by, t0), lerp(ax, bx, t1), lerp(ay, by, t1)] };
  }) };
};
const SC: Scene[] = SCENES.map(tilt).map((sc) => ({ ...sc,
  parts: sc.parts.map((p) => ({ ...p, len: p.len * R, keys: p.keys.map(sk), lift: sl(p.lift) })),
  text: sc.text.map((l) => l.abs ? l : { ...l, at: l.at * R, pAt: l.pAt && l.pAt * R, until: l.until && l.until * R, gap: l.gap && l.gap * R }) }));
const CTA_BARS = 3;
const STARTS = SC.reduce<number[]>((a, s, i) => [...a, i ? a[i - 1] + SC[i - 1].bars * BAR : 0], []);
const CTA_AT = STARTS[STARTS.length - 1] + SC[SC.length - 1].bars * BAR;
export const GUIDE_DURATION = CTA_AT + CTA_BARS * BAR;   // khung 30 fps

export const GuideCut: React.FC = () => {
  const f = useF();
  return (
    <AbsoluteFill style={{ fontFamily: FONT, overflow: 'hidden' }}>
      <Audio src={staticFile('guide-music.m4a')} volume={(x) => interpolate(x / S, [0, 4], [0, 1], clamp)} />
      <Audio src={staticFile('guide-sfx.m4a')} volume={0.7} />
      <Stage />
      {SC.map((s, i) => {
        const len = s.bars * BAR;
        const lead = i === 0 ? 0 : XF;
        const next = SC[i + 1];
        const exit: Exit = s.drop ? 'drop' : next?.enter === 'whip' ? 'whip' : next?.enter === 'cut' || next?.enter === 'notch' ? 'hard' : 'none';
        return (
          <Sequence key={`s${i}`} from={q(STARTS[i] - lead)} durationInFrames={q(lead + len + XF)}>
            <Trans id={`hb${i}`} first={i === 0} enter={s.enter ?? 'fade'} exit={exit} len={len}>
              {s.card ? <CardShot c={s.card} text={s.side ?? 'left'} lead={lead} len={len} />
                : s.fan ? <ThemeFan lead={lead} len={len} />
                : s.pets ? <PetTrio lead={lead} />
                : s.ship ? <Ship lead={lead} len={len} />
                : s.done ? <Done lead={lead} />
                : s.parts.length ? <Shots parts={s.parts} first={i === 0} exit={exit} len={len} /> : null}
              {s.beats && <Sequence from={q(lead)} layout="none"><Beats words={s.beats} top={s.parts.length > 0} /></Sequence>}
              <Sequence from={q(lead)} durationInFrames={q(len)} layout="none">
                <Words lines={s.text} len={len} pill={s.pill} side={s.card ? s.side : undefined} />
              </Sequence>
            </Trans>
          </Sequence>
        );
      })}
      <Sequence from={0} durationInFrames={q(SC[0].bars * BAR)}><IconStorm /></Sequence>
      {SC.map((s, i) => s.enter === 'notch' && <Sequence key={`w${i}`} from={q(STARTS[i] - NW)} durationInFrames={q(2 * NW)}><NotchWipe half={!!SC[i - 1]?.beats} /></Sequence>)}
      <Sequence from={q(CTA_AT)}><Cta /></Sequence>
      <AbsoluteFill style={{ background: '#ffffff', opacity: interpolate(f, [0, 10], [1, 0], clamp) }} />
    </AbsoluteFill>
  );
};

export const GuideCutCompositions = () => (
  <Composition id="Guide169" component={GuideCut} durationInFrames={q(GUIDE_DURATION)} fps={OUT_FPS} width={W} height={H} />
);
