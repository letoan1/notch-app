import React from 'react';
import {
  AbsoluteFill, Audio, Img, OffthreadVideo, Sequence, interpolate, spring, staticFile, useCurrentFrame, useVideoConfig, Easing,
} from 'remotion';

// Bản dựng từ clip quay màn hình thật, đặt lên màn hình 3D. Ảnh gốc 3414x2222; các đoạn dùng được cắt sẵn
// vào public/rec-cut.mp4 theo đúng thứ tự các clip bên dưới. Chữ riêng tư (tên file, bài hát, ảnh bìa) che và viết đè.

export const FPS = 30;
const SW = 3414, SH = 2222, CX = 1707;
const C = { paper: '#f4f0e8', ink: '#16130f', mute: '#6f675c', accent: '#ff6a1f', mark: '#ffb43a' };
const FONT = 'system-ui, "SF Pro Display", "Helvetica Neue", sans-serif';
const MONO = 'ui-monospace, "SF Mono", Menlo, monospace';
const clamp = { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' } as const;
const ease = Easing.bezier(0.65, 0, 0.25, 1);

// --- Lớp che (toạ độ clip gốc); to = hết hiệu lực sau bao nhiêu giây của đoạn ---
export type Mask =
  | { k: 'art'; x: number; y: number; w: number; r: number; from?: number; to?: number }
  | { k: 'text'; x: number; y: number; w: number; h: number; bg: string; t: string; font: string; color: string; align?: 'left' | 'center'; from?: number; to?: number }
  | { k: 'blur'; x: number; y: number; w: number; h: number; from?: number; to?: number };
export const art = (x: number, y: number, w: number, r: number, to?: number): Mask => ({ k: 'art', x, y, w, r, to });
export const txt = (x: number, y: number, w: number, h: number, t: string, font: string, color = '#fff', bg = '#000', align: 'left' | 'center' = 'left'): Mask =>
  ({ k: 'text', x, y, w, h, t, font, color, bg, align });

export const M = {
  music: [art(1150, 108, 216, 26), txt(1398, 104, 250, 52, 'Golden Hour', `700 38px ${FONT}`), txt(1398, 154, 200, 42, 'Roost Radio', `500 30px ${FONT}`, '#9b9b9b')],
  pixel: [art(1152, 110, 212, 0), txt(1396, 96, 262, 52, 'GOLDEN HOUR', `600 36px ${MONO}`), txt(1396, 148, 200, 44, 'ROOST RADIO', `500 30px ${MONO}`, '#a8a8a8')],
  cassette: [txt(1148, 156, 200, 48, 'Golden Hour', `700 36px "Marker Felt", "Chalkboard SE", ${FONT}`, '#2a2018', '#f2e8d2'),
    txt(1512, 168, 96, 34, '— Roost', `600 22px "Marker Felt", ${FONT}`, '#3a3028', '#f2e8d2')],
  beret: [art(1146, 121, 215, 26), txt(1383, 130, 240, 56, 'Golden Hour', `600 38px "Chalkboard SE", ${FONT}`, '#f1ead8'),
    txt(1383, 180, 170, 42, 'Roost Radio', `500 28px "Chalkboard SE", ${FONT}`, '#bfb6a3')],
  tray: [txt(1150, 283, 182, 36, 'notes.txt', `500 27px ${FONT}`, '#e6e6e6', '#000', 'center'),
    txt(1346, 283, 182, 36, 'ideas.txt', `500 27px ${FONT}`, '#e6e6e6', '#000', 'center')],
};

export const MaskView: React.FC<{ m: Mask; t: number }> = ({ m, t }) => {
  if (m.to !== undefined && t > m.to) return null;
  if (m.from !== undefined && t < m.from) return null;
  if (m.k === 'blur') return <div style={{ position: 'absolute', left: m.x, top: m.y, width: m.w, height: m.h, backdropFilter: 'blur(22px)', background: 'rgba(28,28,30,.55)' }} />;
  return m.k === 'art' ? (
    <div style={{ position: 'absolute', left: m.x, top: m.y, width: m.w, height: m.w, borderRadius: m.r, overflow: 'hidden',
      background: 'linear-gradient(150deg, #ffd29e 0%, #ff8a63 45%, #b4569e 75%, #5a3fa8 100%)' }}>
      <div style={{ position: 'absolute', left: '28%', top: '30%', width: '44%', height: '44%', borderRadius: '50%', background: '#fff4d6' }} />
      <div style={{ position: 'absolute', left: 0, right: 0, top: '62%', bottom: 0, background: 'linear-gradient(180deg, #3e2a7a, #23184d)' }} />
    </div>
  ) : (
    <div style={{ position: 'absolute', left: m.x, top: m.y, width: m.w, height: m.h, background: m.bg, color: m.color, font: m.font,
      display: 'flex', alignItems: 'center', justifyContent: m.align === 'center' ? 'center' : 'flex-start', whiteSpace: 'nowrap', overflow: 'hidden' }}>{m.t}</div>
  );
};

// --- Kịch bản ---
type Pop = { x0: number; x1: number; b: number; at: number };   // khung bảng nổi lên, at = giây trong đoạn
type Clip = { src: number; len: number; rate?: number; pop: Pop; masks?: Mask[]; chip?: string };
type Scene = { cap?: string; big?: string; hold?: number; clips?: Clip[] };

const WIDE = (b: number, at = 0): Pop => ({ x0: 1113, x1: 2297, b, at });
const SCENES: Scene[] = [
  { big: 'Your MacBook notch|is [wasted space].', hold: 58 },
  { cap: 'Approve Claude Code|right from the [notch].', clips: [{ src: 36.6, len: 3.0, rate: 0.8, pop: WIDE(372, 0.8), masks: [art(1433, 9, 55, 11, 0.75)] }] },
  { cap: 'Answer its|[questions] too.', clips: [{ src: 43.5, len: 5.3, rate: 1.45, pop: WIDE(522) }] },
  { cap: 'Long jobs, live|[on the notch].', clips: [
    { src: 88.4, len: 3.2, rate: 1.5, pop: { x0: 1313, x1: 2097, b: 224, at: 0 } },
    { src: 93.5, len: 2.4, rate: 1.4, pop: { x0: 1313, x1: 2097, b: 224, at: 0 } },
    { src: 101.7, len: 1.6, rate: 1.0, pop: { x0: 1422, x1: 2065, b: 74, at: 0 }, masks: [art(1433, 9, 55, 11)] },
  ] },
  { cap: 'Claude and Codex|limits [at a glance].', clips: [{ src: 13.9, len: 2.0, rate: 0.9, pop: WIDE(392) }] },
  { cap: 'Your Mac\'s vitals,|[one hover] away.', clips: [{ src: 9.7, len: 1.7, rate: 0.9, pop: WIDE(392) }] },
  { cap: 'Drop files|[on the notch].', clips: [{ src: 158.2, len: 1.8, rate: 0.85, pop: WIDE(392), masks: M.tray }] },
  { cap: 'Music and|your [calendar].', clips: [{ src: 189.6, len: 1.4, rate: 0.8, pop: WIDE(392), masks: M.music }] },
  { cap: 'Four looks.|[Pick yours].', clips: [
    { src: 194.4, len: 1.3, rate: 1.0, pop: { x0: 1106, x1: 2304, b: 392, at: 0 }, masks: M.pixel, chip: 'Pixel 8-bit' },
    { src: 199.4, len: 0.9, rate: 0.75, pop: WIDE(412), masks: M.cassette, chip: 'Cassette' },
    { src: 202.4, len: 1.6, rate: 1.1, pop: WIDE(412), masks: M.beret, chip: 'Béret' },
  ] },
];
const CTA_LEN = 130;

const clipFrames = (c: Clip) => Math.round((c.len * FPS) / (c.rate ?? 1));
const sceneFrames = (s: Scene) => s.hold ?? (s.clips ?? []).reduce((a, c) => a + clipFrames(c), 0);
const STARTS = SCENES.reduce<number[]>((a, _s, i) => [...a, i ? a[i - 1] + sceneFrames(SCENES[i - 1]) : 0], []);
const CTA_AT = STARTS[STARTS.length - 1] + sceneFrames(SCENES[SCENES.length - 1]);
export const DURATION = CTA_AT + CTA_LEN;

// Dòng thời gian từng đoạn: khung bắt đầu, vị trí trong rec-cut.mp4, cảnh chứa nó.
type Item = { c: Clip; from: number; dur: number; cut: number; scene: number; first: boolean };
const ITEMS: Item[] = [];
{
  let cut = 0;
  SCENES.forEach((s, si) => {
    let f = STARTS[si];
    (s.clips ?? []).forEach((c, ci) => {
      ITEMS.push({ c, from: f, dur: clipFrames(c), cut, scene: si, first: ci === 0 });
      f += clipFrames(c);
      cut += Math.round((c.len + 0.2) * 60) / 60;
    });
  });
}
const SHOW_FROM = ITEMS[0].from, SHOW_TO = CTA_AT;

type Layout = { W: number; H: number; capY: number; cap: number; big: number; bigY: number; cy: number; fillW: number; maxH: number; chipY: number; wideS: number; wideLift: number };
const layoutFor = (W: number, H: number): Layout => H > W
  ? { W, H, capY: 470, cap: 92, big: 150, bigY: 470, cy: 1060, fillW: 930, maxH: 640, chipY: 1520, wideS: 0.24, wideLift: 120 }
  : { W, H, capY: 130, cap: 68, big: 120, bigY: 235, cy: 610, fillW: 1250, maxH: 700, chipY: 930, wideS: 0.18, wideLift: -20 };

// --- Camera ---
type Cam = { s: number; fx: number; fy: number; rx: number; ry: number; rz: number; blur: number; lift: number };
const closeCam = (L: Layout, p: Pop, k: number, dir: number): Cam => {
  const s = Math.min(L.fillW / (p.x1 - p.x0), L.maxH / Math.max(p.b, 260), 1.9);
  return { s: s * (1 + 0.05 * k), fx: (p.x0 + p.x1) / 2, fy: p.b / 2, rx: 18 - 5 * k, ry: dir * (-10 + 20 * k), rz: dir * (-0.8 + 1.6 * k), blur: 0, lift: 0 };
};
const wideCam = (L: Layout, f = 0): Cam => ({ s: L.wideS, fx: CX, fy: SH / 2, rx: 16, ry: -30 + f * 0.12, rz: 1.5, blur: 0, lift: L.wideLift });
const mix = (a: Cam, b: Cam, k: number): Cam => {
  const r = { ...a };
  (Object.keys(a) as (keyof Cam)[]).forEach((key) => { r[key] = a[key] + (b[key] - a[key]) * k; });
  return r;
};
const dirOf = (it: Item) => (it.scene % 2 ? 1 : -1);
const WHIP = 7;
const camAt = (L: Layout, f: number): Cam => {
  if (f < ITEMS[0].from) return wideCam(L, f);
  let i = ITEMS.findIndex((it) => f < it.from + it.dur);
  if (i < 0) i = ITEMS.length - 1;
  const it = ITEMS[i];
  const dir = dirOf(it);
  const k = Math.max(0, Math.min(1, (f - it.from) / it.dur));
  let cam = closeCam(L, it.c.pop, k, dir);
  // Mở màn: bay từ cảnh rộng vào notch.
  if (i === 0) cam = mix(wideCam(L, it.from), cam, ease(interpolate(f - it.from, [0, 42], [0, 1], clamp)));
  // Sang cảnh mới: camera quay nhanh (whip) kèm nhoè ở cả hai phía chỗ cắt.
  const inS = f - it.from, toEnd = it.from + it.dur - f;
  if (it.first && i > 0 && inS < WHIP) {
    const b = (1 - inS / WHIP) ** 2;
    cam = { ...cam, ry: cam.ry - dir * 40 * b, s: cam.s * (1 - 0.2 * b), blur: 24 * b };
  }
  const next = ITEMS[i + 1];
  if (next && next.first && toEnd <= WHIP) {
    const b = (1 - toEnd / WHIP) ** 2;
    cam = { ...cam, ry: cam.ry + dirOf(next) * 40 * b, s: cam.s * (1 - 0.2 * b), blur: 24 * b };
  }
  // Đổi đoạn trong cùng cảnh: nảy nhẹ.
  if (!it.first && inS < 8) cam = { ...cam, s: cam.s * (1 + 0.06 * (1 - inS / 8) ** 2) };
  // Kết: lùi ra xa trước màn CTA.
  if (i === ITEMS.length - 1) cam = mix(cam, { ...wideCam(L), ry: 28, rz: -1.5 }, ease(interpolate(f, [SHOW_TO - 18, SHOW_TO], [0, 1], clamp)));
  return cam;
};

// Nội dung màn hình của đoạn đang chiếu (video + lớp che).
const Content: React.FC<{ it: Item }> = ({ it }) => {
  const f = useCurrentFrame();
  const t = (f / FPS) * (it.c.rate ?? 1);
  return (
    <>
      <OffthreadVideo src={staticFile('rec-cut.mp4')} startFrom={Math.round(it.cut * FPS)} playbackRate={it.c.rate ?? 1} muted
        style={{ position: 'absolute', left: 0, top: 0, width: SW, height: SH }} />
      {(it.c.masks ?? []).map((m, i) => <MaskView key={i} m={m} t={t} />)}
      {/* góc phải màn hình: che mèo và icon desktop (lộ ở cảnh rộng) */}
      <div style={{ position: 'absolute', left: 2880, top: 1700, width: 700, height: 640, background: 'linear-gradient(90deg, #2b1ba2, #27116e)',
        WebkitMaskImage: 'radial-gradient(closest-side, #000 72%, transparent)', maskImage: 'radial-gradient(closest-side, #000 72%, transparent)' }} />
      <div style={{ position: 'absolute', left: 2760, top: -250, width: 1100, height: 1000, background: 'linear-gradient(180deg, #1f1c6e 30%, #2a3aa0 75%)',
        WebkitMaskImage: 'radial-gradient(closest-side, #000 82%, transparent)', maskImage: 'radial-gradient(closest-side, #000 82%, transparent)' }} />
    </>
  );
};

// Bảng notch tách khỏi màn hình, nổi lên theo trục Z.
const PopOut: React.FC<{ it: Item }> = ({ it }) => {
  const f = useCurrentFrame();
  const p = it.c.pop;
  const startF = (p.at * FPS) / (it.c.rate ?? 1);
  const up = spring({ frame: f - startF, fps: FPS, config: { damping: 12, mass: 0.8, stiffness: 120 } });
  const down = interpolate(f, [it.dur - 6, it.dur], [0, 1], clamp);
  const lift = up * (1 - down);
  const z = 200 * lift;
  const w = p.x1 - p.x0, r = p.b > 120 ? 44 : 30;
  if (lift < 0.01) return null;
  return (
    <>
      {/* chỗ bảng vừa rời khỏi màn hình */}
      <div style={{ position: 'absolute', left: p.x0, top: 0, width: w, height: p.b, borderRadius: `0 0 ${r}px ${r}px`, background: '#050505', opacity: Math.min(1, lift * 1.5) }} />
      <div style={{ position: 'absolute', left: p.x0 - 160, top: -80, width: w + 320, height: p.b + 260, opacity: lift * 0.9,
        background: 'radial-gradient(closest-side, rgba(255,150,70,.75), rgba(150,110,255,.45) 55%, rgba(120,170,255,0))', filter: 'blur(50px)',
        transform: `translateZ(${z * 0.5}px)` }} />
      <div style={{ position: 'absolute', left: p.x0 + 20, top: 10, width: w - 40, height: p.b, borderRadius: `0 0 ${r}px ${r}px`,
        background: 'rgba(0,0,0,.6)', filter: `blur(${16 + z * 0.15}px)`, opacity: lift, transform: `translateY(${z * 0.4}px)` }} />
      <div style={{ position: 'absolute', left: p.x0, top: 0, width: w, height: p.b, borderRadius: `0 0 ${r}px ${r}px`, overflow: 'hidden',
        transform: `translateZ(${z}px) scale(${1 + 0.03 * lift})`, transformOrigin: `${w / 2}px 0`,
        boxShadow: `0 0 0 2px rgba(255,255,255,${0.16 * lift}), 0 ${20 + z * 0.3}px ${40 + z * 0.5}px rgba(0,0,0,.45)` }}>
        <div style={{ position: 'absolute', left: -p.x0, top: 0, width: SW, height: SH }}><Content it={it} /></div>
      </div>
    </>
  );
};

// Thân máy (bàn phím + trackpad), gắn ở bản lề dưới nắp. Chỉ hiện khi camera ở xa.
const BASE_W = SW + 128, BASE_D = 2400;
const Base: React.FC<{ o: number }> = ({ o }) => {
  if (o < 0.01) return null;
  const keys = 'repeating-linear-gradient(90deg, transparent 0 6px, #0d0d0f 6px 14px), repeating-linear-gradient(0deg, transparent 0 6px, #0d0d0f 6px 14px)';
  return (
    <div style={{ position: 'absolute', left: -64, top: SH + 64, width: BASE_W, height: BASE_D, transformOrigin: '50% 0', transform: 'rotateX(70deg)', transformStyle: 'preserve-3d' }}>
      <div style={{ position: 'absolute', inset: -80, borderRadius: 200, background: 'rgba(40,50,90,.45)', filter: 'blur(70px)', transform: 'translateZ(-40px)', opacity: o }} />
      <div style={{ position: 'absolute', inset: 0, borderRadius: '30px 30px 90px 90px', opacity: o,
        background: 'linear-gradient(180deg, #b9bdc4 0%, #dcdfe4 18%, #e8eaee 60%, #d4d7dc 100%)', boxShadow: 'inset 0 0 0 4px rgba(255,255,255,.6)' }}>
        <div style={{ position: 'absolute', left: '0%', right: '0%', top: 0, height: 60, background: 'linear-gradient(180deg, #6f737a, #a9adb4)' }} />
        <div style={{ position: 'absolute', left: '9%', right: '9%', top: 150, height: 1000, borderRadius: 26, background: '#2a2b2f', padding: 26, boxSizing: 'border-box' }}>
          <div style={{ width: '100%', height: '100%', borderRadius: 14, background: `${keys}, #3b3c41` }} />
        </div>
        <div style={{ position: 'absolute', left: '31%', right: '31%', top: 1260, height: 980, borderRadius: 50, background: 'linear-gradient(180deg, #d0d3d8, #c6c9cf)',
          boxShadow: 'inset 0 0 0 3px rgba(0,0,0,.06)' }} />
      </div>
      <div style={{ position: 'absolute', left: 0, top: BASE_D, width: BASE_W, height: 70, transformOrigin: '50% 0', transform: 'rotateX(-90deg)', opacity: o,
        borderRadius: '0 0 60px 60px', background: 'linear-gradient(180deg, #a8acb3, #7d8188)' }} />
    </div>
  );
};

const Screen3D: React.FC<{ L: Layout }> = ({ L }) => {
  const f = useCurrentFrame();
  if (f >= SHOW_TO) return null;
  const c = camAt(L, f);
  const baseO = interpolate(c.s, [0.32, 0.55], [1, 0], clamp);
  return (
    <AbsoluteFill style={{ perspective: 2200, perspectiveOrigin: `50% ${L.cy}px`, filter: c.blur > 0.5 ? `blur(${c.blur * 0.4}px)` : undefined }}>
      <div style={{ position: 'absolute', left: 0, top: 0, width: SW, height: SH, transformOrigin: '0 0', transformStyle: 'preserve-3d',
        transform: `translate(${L.W / 2}px, ${L.cy + c.lift}px) rotateX(${c.rx}deg) rotateY(${c.ry}deg) rotateZ(${c.rz}deg) scale3d(${c.s}, ${c.s}, ${c.s}) translate(${-c.fx}px, ${-c.fy}px)` }}>
        <Base o={baseO} />
        {/* nắp: lưng nhôm mỏng, viền nhôm, kính đen */}
        <div style={{ position: 'absolute', left: -72, top: -72, width: SW + 144, height: SH + 144, borderRadius: 112, transform: 'translateZ(-22px)',
          background: 'linear-gradient(160deg, #e3e5e9, #a9adb4)', boxShadow: '0 60px 160px rgba(40,50,90,.35)' }} />
        <div style={{ position: 'absolute', left: -64, top: -64, width: SW + 128, height: SH + 128, borderRadius: 104, background: '#0a0a0b',
          boxShadow: '0 0 0 5px #9a9ea5, 0 0 0 9px #dfe2e6' }} />
        <div style={{ position: 'absolute', left: 0, top: 0, width: SW, height: SH, borderRadius: 40, overflow: 'hidden', background: '#000' }}>
          {ITEMS.map((it, i) => (
            <Sequence key={i} from={it.from} durationInFrames={it.dur} layout="none"><Content it={it} /></Sequence>
          ))}
          <div style={{ position: 'absolute', inset: 0, background: `linear-gradient(${115 + c.ry}deg, rgba(255,255,255,0) 35%, rgba(255,255,255,.10) 48%, rgba(255,255,255,0) 60%)` }} />
        </div>
        {/* notch thật của máy khi màn còn tắt */}
        <div style={{ position: 'absolute', left: CX - 190, top: -2, width: 380, height: 74, borderRadius: '0 0 26px 26px', background: '#000', opacity: f < ITEMS[0].from ? 1 : 0 }} />
        <div style={{ position: 'absolute', left: 0, top: 0, width: SW, height: SH, transformStyle: 'preserve-3d' }}>
          {ITEMS.map((it, i) => (
            <Sequence key={i} from={it.from} durationInFrames={it.dur} layout="none"><PopOut it={it} /></Sequence>
          ))}
        </div>
      </div>
    </AbsoluteFill>
  );
};

// --- Chữ: từng từ bật lên có xoay 3D; [..] tô bút dạ ---
const Words: React.FC<{ text: string; size: number; dur: number; delay?: number }> = ({ text, size, dur, delay = 3 }) => {
  const f = useCurrentFrame();
  const out = interpolate(f, [dur - 6, dur], [0, 1], clamp);
  let i = 0;
  return (
    <>
      {text.split('|').map((line, li) => {
        const parts = line.split(/(\[[^\]]+\])/).filter(Boolean).flatMap((p) =>
          p.startsWith('[') ? [{ w: p.slice(1, -1), mk: true, p: false }]
            : p.trim().split(/\s+/).filter(Boolean).map((w) => ({ w, mk: false, p: /^[.,!?]+$/.test(w) })));
        return (
          <div key={li} style={{ perspective: 800, paddingBottom: size * 0.1, marginBottom: -size * 0.06 }}>
            {parts.map((p, pi) => {
              const k = spring({ frame: f - delay - i * 2.4, fps: FPS, config: { damping: 11, mass: 0.6, stiffness: 160 } });
              const mk = spring({ frame: f - delay - i * 2.4 - 8, fps: FPS, config: { damping: 18, stiffness: 160 } });
              i++;
              return (
                <span key={pi} style={{ display: 'inline-block', marginRight: '0.22em', marginLeft: p.p ? '-0.22em' : 0, position: 'relative',
                  opacity: Math.min(1, k * 2) * (1 - out),
                  transform: `translateY(${(1 - k) * 70 - out * 40}%) rotateX(${(1 - k) * -80 + out * 60}deg) scale(${0.7 + 0.3 * k})`,
                  filter: k < 0.6 ? `blur(${(0.6 - k) * 14}px)` : undefined }}>
                  {p.mk && <span style={{ position: 'absolute', left: '-0.08em', right: '-0.08em', top: '0.18em', bottom: '0.02em', background: C.mark,
                    borderRadius: '0.12em', transformOrigin: 'left', transform: `scaleX(${mk}) skewX(-7deg)`, zIndex: -1 }} />}
                  {p.w}
                </span>
              );
            })}
          </div>
        );
      })}
    </>
  );
};

const Chip: React.FC<{ text: string; top: number; W: number }> = ({ text, top, W }) => {
  const f = useCurrentFrame();
  const k = spring({ frame: f - 2, fps: FPS, config: { damping: 10, stiffness: 220 } });
  return (
    <div style={{ position: 'absolute', left: 0, width: W, top, display: 'flex', justifyContent: 'center', perspective: 600 }}>
      <div style={{ padding: '16px 40px', borderRadius: 60, background: C.ink, color: '#fff', font: `800 46px ${FONT}`,
        transform: `rotateX(${(1 - k) * 90}deg) scale(${0.8 + k * 0.2})`, opacity: k, boxShadow: '0 14px 30px rgba(0,0,0,.2)' }}>{text}</div>
    </div>
  );
};

const Cta: React.FC<{ H: number }> = ({ H }) => {
  const f = useCurrentFrame();
  const sp = (d: number, cfg = { damping: 13, mass: 0.7, stiffness: 140 }) => spring({ frame: f - d, fps: FPS, config: cfg });
  const icon = sp(4, { damping: 10, mass: 0.8, stiffness: 120 });
  const t = [sp(12), sp(20), sp(28), sp(36)];
  const cy = H / 2 - (H > 1200 ? 140 : 60);
  const s = H > 1200 ? 1 : 0.78;
  const rise = (k: number) => ({ opacity: k, transform: `perspective(800px) translateY(${(1 - k) * 60}px) rotateX(${(1 - k) * -50}deg)` });
  return (
    <AbsoluteFill style={{ alignItems: 'center' }}>
      <Img src={staticFile('icon.png')} style={{ position: 'absolute', top: cy - 330 * s, width: 250 * s, height: 250 * s,
        transform: `perspective(900px) rotateY(${(1 - icon) * 180}deg) scale(${0.4 + icon * 0.6})` }} />
      <div style={{ position: 'absolute', top: cy - 60 * s, font: `800 ${170 * s}px ${FONT}`, letterSpacing: -7 * s, color: C.ink, ...rise(t[0]) }}>Roost</div>
      <div style={{ position: 'absolute', top: cy + 150 * s, font: `600 ${48 * s}px ${FONT}`, color: C.mute, ...rise(t[1]) }}>Your notch, finally useful.</div>
      <div style={{ position: 'absolute', top: cy + 250 * s, padding: '16px 36px', borderRadius: 50, background: C.ink, color: '#fff', font: `700 ${40 * s}px ${FONT}`, ...rise(t[2]) }}>
        Free and open source
      </div>
      <div style={{ position: 'absolute', top: cy + 380 * s, textAlign: 'center', ...rise(t[3]) }}>
        <div style={{ font: `800 ${60 * s}px ${FONT}`, color: C.accent }}>getroost.site</div>
        <div style={{ marginTop: 18, font: `500 ${29 * s}px ${MONO}`, color: C.mute }}>brew install --cask letoan1/tap/roost</div>
      </div>
    </AbsoluteFill>
  );
};

const BLOBS = [
  { c: '#7fb2ff', x: 18, y: 22, r: 62, sx: 9, sy: 7, ph: 0 },
  { c: '#b69cff', x: 78, y: 18, r: 58, sx: 8, sy: 9, ph: 1.7 },
  { c: '#ff9fcf', x: 85, y: 78, r: 60, sx: 10, sy: 6, ph: 3.1 },
  { c: '#ffc48a', x: 22, y: 82, r: 56, sx: 7, sy: 8, ph: 4.4 },
  { c: '#8ee6d8', x: 52, y: 55, r: 45, sx: 12, sy: 10, ph: 2.3 },
];
const RIBBONS = [
  { d: 'M -200 700 C 300 300, 700 1100, 1200 600 S 2000 300, 2300 700', g: ['#5b8cff', '#c06bff'], w: 260, y: -120, ph: 0 },
  { d: 'M -200 900 C 400 600, 800 1300, 1300 850 S 2000 600, 2300 950', g: ['#ff7ab6', '#ffb36b'], w: 220, y: 60, ph: 2 },
  { d: 'M -200 400 C 350 150, 900 800, 1350 380 S 2050 150, 2300 450', g: ['#6fe0ff', '#8f7dff'], w: 180, y: 0, ph: 4 },
];
const DOTS = Array.from({ length: 26 }, (_, i) => ({ x: (i * 37.7) % 100, y: (i * 61.3) % 100, r: 6 + ((i * 13) % 22), sp: 0.15 + ((i * 7) % 10) / 30, ph: i * 1.3 }));

const Background: React.FC = () => {
  const f = useCurrentFrame();
  const { width: W, height: H } = useVideoConfig();
  return (
    <AbsoluteFill style={{ background: 'linear-gradient(160deg, #f3f5ff 0%, #f7f1fb 50%, #fff4ec 100%)', overflow: 'hidden' }}>
      {BLOBS.map((b, i) => (
        <div key={i} style={{ position: 'absolute', left: `${b.x + Math.sin(f / 70 + b.ph) * b.sx}%`, top: `${b.y + Math.cos(f / 85 + b.ph) * b.sy}%`,
          width: `${b.r * 1.5}vmax`, height: `${b.r * 1.5}vmax`, transform: 'translate(-50%,-50%)', borderRadius: '50%',
          background: `radial-gradient(closest-side, ${b.c}, ${b.c}00)`, opacity: 0.75 }} />
      ))}
      <svg viewBox="0 0 2100 1300" preserveAspectRatio="xMidYMid slice" style={{ position: 'absolute', inset: 0, width: '100%', height: '100%', filter: 'blur(38px)', opacity: 0.7 }}>
        <defs>{RIBBONS.map((r, i) => (
          <linearGradient key={i} id={`rg${i}`} x1="0" x2="1"><stop offset="0" stopColor={r.g[0]} /><stop offset="1" stopColor={r.g[1]} /></linearGradient>
        ))}</defs>
        {RIBBONS.map((r, i) => (
          <path key={i} d={r.d} fill="none" stroke={`url(#rg${i})`} strokeWidth={r.w} strokeLinecap="round"
            transform={`translate(${Math.sin(f / 60 + r.ph) * 120}, ${r.y + Math.cos(f / 75 + r.ph) * 60})`} />
        ))}
      </svg>
      {DOTS.map((d, i) => {
        const y = (((d.y - f * d.sp * 0.25) % 100) + 100) % 100;
        return <div key={i} style={{ position: 'absolute', left: `${d.x + Math.sin(f / 40 + d.ph) * 1.5}%`, top: `${y}%`, width: d.r, height: d.r, borderRadius: '50%',
          background: 'rgba(255,255,255,.85)', boxShadow: `0 0 ${d.r * 2}px rgba(255,255,255,.9)`, opacity: 0.35 + 0.35 * Math.sin(f / 20 + d.ph) ** 2,
          filter: d.r > 18 ? 'blur(3px)' : undefined }} />;
      })}
      <AbsoluteFill style={{ background: `radial-gradient(${W}px ${H * 0.8}px at 50% 45%, rgba(255,255,255,.35), rgba(255,255,255,0))` }} />
    </AbsoluteFill>
  );
};

// Vệt sáng quét qua khung hình ở mỗi lần chuyển cảnh.
const Sweep: React.FC = () => {
  const f = useCurrentFrame();
  const { width: W } = useVideoConfig();
  const cut = [...STARTS.slice(2), CTA_AT].find((s) => Math.abs(f - s) <= 8);
  if (cut === undefined) return null;
  const k = (f - cut + 8) / 16;
  return (
    <AbsoluteFill style={{ pointerEvents: 'none', mixBlendMode: 'screen' }}>
      <div style={{ position: 'absolute', top: '-20%', height: '140%', width: W * 0.35, left: -W * 0.4 + k * W * 1.5, transform: 'skewX(-18deg)',
        background: 'linear-gradient(90deg, rgba(255,255,255,0), rgba(255,255,255,.75), rgba(255,255,255,0))', opacity: Math.sin(k * Math.PI) }} />
    </AbsoluteFill>
  );
};

export const RealPromo: React.FC = () => {
  const { width: W, height: H } = useVideoConfig();
  const L = layoutFor(W, H);
  return (
    <AbsoluteFill style={{ fontFamily: FONT, overflow: 'hidden' }}>
      <Background />
      <Audio src={staticFile('music.mp3')} volume={(f) => interpolate(f, [0, 12, DURATION - 40, DURATION], [0, 0.75, 0.75, 0], clamp)} />
      <Screen3D L={L} />
      <Sweep />
      {SCENES.map((s, i) => (
        <Sequence key={i} from={STARTS[i]} durationInFrames={sceneFrames(s)}>
          {s.big ? (
            <div style={{ position: 'absolute', left: 60, right: 60, top: L.bigY, transform: 'translateY(-50%)', textAlign: 'center', textShadow: '0 2px 30px rgba(255,255,255,.8)',
              font: `800 ${L.big}px/1.02 ${FONT}`, letterSpacing: -L.big * 0.04, color: C.ink, isolation: 'isolate' }}>
              <Words text={s.big} size={L.big} dur={sceneFrames(s)} delay={2} />
            </div>
          ) : (
            <div style={{ position: 'absolute', left: 50, right: 50, top: L.capY, transform: 'translateY(-50%)', textAlign: 'center', textShadow: '0 2px 30px rgba(255,255,255,.8)',
              font: `700 ${L.cap}px/1.06 ${FONT}`, letterSpacing: -L.cap * 0.03, color: C.ink, isolation: 'isolate' }}>
              <Words text={s.cap ?? ''} size={L.cap} dur={sceneFrames(s)} delay={i === 1 ? 18 : 3} />
            </div>
          )}
        </Sequence>
      ))}
      {ITEMS.filter((it) => it.c.chip).map((it, i) => (
        <Sequence key={i} from={it.from} durationInFrames={it.dur}><Chip text={it.c.chip!} top={L.chipY} W={W} /></Sequence>
      ))}
      <Sequence from={CTA_AT} durationInFrames={CTA_LEN}><Cta H={H} /></Sequence>
    </AbsoluteFill>
  );
};
