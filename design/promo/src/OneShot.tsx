import React from 'react';
import { AbsoluteFill, Audio, Composition, Easing, Sequence, interpolate, spring, staticFile } from 'remotion';
import {
  BAR, C, Cta, FONT, FPS, HOME, ICONS, Key, PetTrio, R, Screen, Slot, T, W, base, clamp, lerp, out, q, seed, soft, useF, view,
} from './GuideCut';
import { M, Mask } from './Real';

// "Một cú máy": cả video là một cú zoom liền. Mỗi cảnh kết thúc trên một chi tiết của giao diện (nút, icon, vòng, ảnh bìa),
// máy quay lao vào chi tiết đó và cảnh sau mở ra từ chính nó. Nền sáng, bản quay đặt trong một khung cửa sổ bo góc.
// Thời gian tính theo khung 30 fps (useF), xuất 60 fps; cùng nhạc và nhịp với GuideCut.

const H = 1080;
const D = 22;                 // số khung của một cú lao vào cổng, kết thúc đúng phách
const VIOLET = '#5b3df5';     // màu nhấn của Roost (icon tím)
const WIN = { x: 56, y: 56, w: W - 112, h: H - 112, r: 44 };
const zoomEase = Easing.bezier(0.55, 0, 0.25, 1);

type Portal = { x: number; y: number; w: number; h: number; top?: boolean };   // px nguồn (cảnh bản quay) hoặc px khung (cảnh tự dựng)
type Cap = { a: string; b?: string; at: number; until?: number; side?: 'left' | 'right' };
type Shot = {
  kind: 'film'; bars: number; src: number; rate: number; keys: Key[]; portal?: Portal; cap?: Cap; masks?: Mask[]; free?: boolean; glow?: number;
};
type Own = { kind: 'intro' | 'pets' | 'cta'; bars: number; portal?: Portal };
type Scene = Shot | Own;

// ---------- Chú thích: thẻ trắng nổi trên khung, chữ đen, dòng hai màu tím ----------
const Caption: React.FC<{ c: Cap }> = ({ c }) => {
  const f = useF();
  const k = soft(interpolate(f, [c.at - 2, c.at + 14], [0, 1], clamp));
  const x = c.until === undefined ? 0 : soft(interpolate(f, [c.until, c.until + 10], [0, 1], clamp));
  if (k <= 0 || x >= 1) return null;
  const words = (t: string, at: number, color: string) => t.split(' ').map((w, i) => <Slot key={i} w={w} at={at + i * 1.6} color={color} />);
  const right = c.side === 'right';
  return (
    <div style={{ position: 'absolute', bottom: 104, [right ? 'right' : 'left']: 104, padding: '30px 44px 32px', borderRadius: 30, background: '#fff',
      boxShadow: '0 30px 70px rgba(20,14,40,.22), 0 6px 18px rgba(20,14,40,.12)', opacity: k * (1 - x),
      transform: `translateY(${(1 - k) * 40 + x * 24}px)`, display: 'flex', flexDirection: 'column', gap: 6, alignItems: right ? 'flex-end' : 'flex-start' }}>
      <div style={{ ...base(60, 700), display: 'flex', gap: '0.24em', letterSpacing: '-0.03em' }}>{words(c.a, c.at, C.ink)}</div>
      {c.b && <div style={{ ...base(60, 700), display: 'flex', gap: '0.24em', letterSpacing: '-0.03em' }}>{words(c.b, c.at + 6, VIOLET)}</div>}
    </div>
  );
};

// Tiêu đề trên cùng: dòng đen, rồi dòng tím thay chỗ
const Headline: React.FC<{ a: string; b: string; at: number; bAt: number; y?: number }> = ({ a, b, at, bAt, y = 70 }) => {
  const row = (t: string, t0: number, t1: number | undefined, color: string, size: number) => (
    <div style={{ position: 'absolute', left: 0, right: 0, top: y, display: 'flex', justifyContent: 'center', gap: '0.24em', ...base(size, 700), letterSpacing: '-0.035em' }}>
      {t.split(' ').map((w, i) => <Slot key={i} w={w} at={t0 + i * 1.8} outAt={t1 === undefined ? undefined : t1 + i * 0.8} color={color} />)}
    </div>
  );
  return <>{row(a, at, bAt - 6, C.ink, 84)}{row(b, bAt, undefined, VIOLET, 96)}</>;
};

// Quầng sáng lúc bấm Allow (toạ độ nguồn, nằm trong lớp bản quay)
const Glow: React.FC<{ at: number }> = ({ at }) => {
  const f = useF();
  const r = interpolate(f, [at, at + 16], [0, 1], clamp);
  if (r <= 0 || r >= 1) return null;
  return <div style={{ position: 'absolute', left: 2205 - 120, top: 333 - 120, width: 240, height: 240, borderRadius: '50%', opacity: 1 - r,
    transform: `scale(${0.45 + out(r) * 0.9})`, background: 'radial-gradient(circle, rgba(255,170,110,.75) 0%, rgba(255,122,53,.35) 38%, rgba(255,122,53,0) 70%)' }} />;
};

const lead = (k: number) => (k ? D : 0);
const shiftKeys = (s: Shot, k: number) => s.keys.map((x) => ({ ...x, f: x.f * R + lead(k) }));
const filmSrc = (s: Shot, k: number) => s.src - (lead(k) / FPS) * s.rate;   // bản quay bắt đầu từ lúc cảnh còn nằm trong cổng

// ---------- Mở đầu: máy Mac nhỏ giữa nền trắng, icon app trôi quanh rồi xoáy vào notch ----------
const INTRO_KEYS: Key[] = [{ f: 0, cx: 1707, vw: 6300, top: 380 }, { f: 100, cx: 1707, vw: 5800, top: 360 }];
const IntroIcons: React.FC = () => {
  const f = useF() / R;
  const v = view(INTRO_KEYS.map((x) => ({ ...x, f: x.f })), f);
  const s = W / v.vw;
  const nx = W / 2 + (1705 - v.cx) * s, ny = v.top + 36 * s;
  return (
    <>
      {ICONS.map((icon, i) => {
        const [px, py] = HOME[i];
        const depth = 0.85 + seed(i, 4) * 0.3;
        const hx = px + Math.sin(f / 30 + i) * 16, hy = py + Math.cos(f / 25 + i * 2) * 12 - (1 - Math.min(1, f / 40)) * 50;
        const enter = out(interpolate(f, [i * 1.6, i * 1.6 + 24], [0, 1], clamp));
        const s0 = 44 + i * 2.4;
        const p = Easing.in(Easing.cubic)(interpolate(f, [s0, s0 + 20], [0, 1], clamp));
        const dx = hx - nx, dy = hy - ny;
        const r = Math.hypot(dx, dy) * (1 - p), ph = Math.atan2(dy, dx) + p * 0.8 * (i % 2 ? 1 : -1);
        const x = lerp(nx + dx * 1.25, nx + Math.cos(ph) * r, enter), y = lerp(ny + dy * 1.25, ny + Math.sin(ph) * r, enter);
        const op = enter * (1 - interpolate(p, [0.75, 1], [0, 1], clamp));
        if (op < 0.01) return null;
        return <div key={i} style={{ position: 'absolute', left: x - T / 2, top: y - T / 2, width: T, height: T, opacity: op,
          transform: `rotate(${Math.sin(f / 22 + i) * 4 + (i % 2 ? 1 : -1) * p * 80}deg) scale(${depth * lerp(0.6, 1, enter) * (1 - 0.85 * p)})` }}>{icon}</div>;
      })}
    </>
  );
};

// ---------- Kịch bản (mốc khóa máy quay viết theo ô nhịp 60 khung) ----------
const TRAY_SRC = 165.9;
const SCENES: Scene[] = [
  { kind: 'intro', bars: 2, portal: { x: 1421, y: 0, w: 568, h: 73, top: true } },
  { kind: 'film', bars: 3, src: 37.383, rate: 0.5, glow: 82, portal: { x: 2122, y: 318, w: 28, h: 28 },
    keys: [{ f: 0, cx: 1705, vw: 1500, top: 0 }, { f: 70, cx: 1950, vw: 1150, top: 0 }],
    cap: { a: 'Claude Code xin quyền?', b: 'Duyệt ngay trên notch.', at: 10 } },
  { kind: 'film', bars: 2, src: 45.0, rate: 0.5, portal: { x: 1154, y: 82, w: 28, h: 28 },
    keys: [{ f: 0, cx: 1705, vw: 1500, top: 0 }, { f: 90, cx: 1600, vw: 1320, top: 0 }],
    cap: { a: 'Claude hỏi,', b: 'bạn chọn.', at: 8, side: 'right' } },
  { kind: 'film', bars: 2, src: 14.3, rate: 0.5, portal: { x: 1486, y: 136, w: 100, h: 100 },
    keys: [{ f: 0, cx: 1705, vw: 1500, top: 0 }, { f: 90, cx: 1650, vw: 1260, top: 0 }],
    cap: { a: 'Hạn mức Claude, Codex', b: 'luôn trong tầm mắt.', at: 8 } },
  { kind: 'film', bars: 1, src: 139.2, rate: 0.5, portal: { x: 1174, y: 106, w: 92, h: 92 },
    keys: [{ f: 0, cx: 1705, vw: 1450, top: 0 }, { f: 45, cx: 1650, vw: 1300, top: 0 }],
    cap: { a: 'CPU, RAM, pin,', b: 'cả máy Mac.', at: 4, side: 'right' } },
  { kind: 'film', bars: 2, src: 100.0, rate: 1, portal: { x: 1920, y: 10, w: 52, h: 52 },
    keys: [{ f: 0, cx: 1705, vw: 1300, top: 0 }, { f: 90, cx: 1820, vw: 1150, top: 0 }],
    cap: { a: 'Deploy xong,', b: 'notch báo.', at: 8 } },
  { kind: 'film', bars: 2, src: TRAY_SRC, rate: 1, portal: { x: 1156, y: 18, w: 36, h: 36 },
    masks: [{ k: 'blur', x: 1140, y: 1000, w: 1390, h: 670 }, ...M.tray.map((m) => ({ ...m, from: 167.25 - (TRAY_SRC - D / FPS) }))],
    keys: [{ f: 0, cx: 1707, vw: 3000, top: 0 }, { f: 34, cx: 1707, vw: 2860, top: 0 }, { f: 66, cx: 1705, vw: 1500, top: 0 }, { f: 100, cx: 1500, vw: 1300, top: 0 }],
    cap: { a: 'Kéo tệp,', b: 'thả vào notch.', at: 8, side: 'right' } },
  { kind: 'film', bars: 1, src: 189.9, rate: 0.5, portal: { x: 1150, y: 108, w: 216, h: 216 },
    keys: [{ f: 0, cx: 1705, vw: 1500, top: 0 }, { f: 45, cx: 1600, vw: 1350, top: 0 }],
    cap: { a: 'Đang nghe gì,', at: 4 } },
  { kind: 'film', bars: 2, src: 222.3, rate: 1, portal: { x: 2219, y: 19, w: 34, h: 34 },
    keys: [{ f: 0, cx: 1460, vw: 1150, top: 0 }, { f: 90, cx: 1800, vw: 1300, top: 0 }],
    cap: { a: 'kèm cả lời', b: 'theo từng câu.', at: 4, side: 'right' } },
  { kind: 'film', bars: 2, src: 196.3, rate: 2, free: true, portal: { x: 3060, y: 1900, w: 280, h: 290 },
    keys: [{ f: 0, cx: 1720, vw: 3000, top: 0 }, { f: 60, cx: 1720, vw: 2900, top: 0 }, { f: 92, cx: 1707, vw: 4300, top: 44 }],
    cap: { a: 'Bốn giao diện,', b: 'đổi trong một chạm.', at: 6, until: 58 } },
  { kind: 'pets', bars: 3, portal: { x: 1320, y: 470, w: 300, h: 300 } },
  { kind: 'cta', bars: 4 },
];
const STARTS = SCENES.reduce<number[]>((a, s, i) => [...a, i ? a[i - 1] + SCENES[i - 1].bars * BAR : 0], []);
export const ONESHOT_DURATION = STARTS[STARTS.length - 1] + SCENES[SCENES.length - 1].bars * BAR;

// ---------- Nội dung một cảnh (không gồm cú zoom ra) ----------
const Body: React.FC<{ k: number }> = ({ k }) => {
  const sc = SCENES[k];
  const L = lead(k);
  if (sc.kind === 'intro') {
    return (
      <AbsoluteFill style={{ background: '#fff' }}>
        <Screen src={0.5} rate={1} len={sc.bars * BAR} keys={INTRO_KEYS.map((x) => ({ ...x, f: x.f * R }))} />
        <IntroIcons />
        <Headline a="Notch trên MacBook," b="đừng để trống." at={6} bAt={50 * R} />
      </AbsoluteFill>
    );
  }
  if (sc.kind === 'pets') {
    return (
      <AbsoluteFill style={{ background: '#fff' }}>
        <PetTrio lead={L} />
        <Sequence from={q(L)} layout="none"><Headline a="Và một chú mèo" b="theo nhịp Claude Code." at={6} bAt={66 * R} y={110} /></Sequence>
      </AbsoluteFill>
    );
  }
  if (sc.kind === 'cta') return <AbsoluteFill style={{ background: '#fff' }}><Sequence from={q(L)} layout="none"><Cta /></Sequence></AbsoluteFill>;
  return <FilmBody sc={sc as Shot} k={k} />;
};
const FilmBody: React.FC<{ sc: Shot; k: number }> = ({ sc, k }) => {
  const L = lead(k), f = useF();
  const keys = shiftKeys(sc, k);
  const film = <Screen src={filmSrc(sc, k)} rate={sc.rate} len={sc.bars * BAR} keys={keys} masks={sc.masks}>{sc.glow !== undefined && <Glow at={sc.glow + L} />}</Screen>;
  const cap = sc.cap && <Caption c={{ ...sc.cap, at: sc.cap.at * R + L, until: sc.cap.until === undefined ? L + sc.bars * BAR - D - 12 : sc.cap.until * R + L }} />;
  if (sc.free) return <AbsoluteFill style={{ background: '#fff' }}>{film}{cap}</AbsoluteFill>;
  const m = k ? soft(interpolate(f, [L + 2, L + 20], [0, 1], clamp)) : 1;
  const ix = WIN.x * m, iy = WIN.y * m;
  return (
    <AbsoluteFill style={{ background: '#fff' }}>
      <div style={{ position: 'absolute', left: ix, top: iy, width: W - 2 * ix, height: H - 2 * iy, borderRadius: WIN.r * m, overflow: 'hidden', background: '#000',
        boxShadow: `0 40px 90px rgba(20,14,40,${0.18 * m}), 0 8px 24px rgba(20,14,40,${0.1 * m})` }}>
        <div style={{ position: 'absolute', left: -ix, top: -iy, width: W, height: H }}>{film}</div>
      </div>
      {cap}
    </AbsoluteFill>
  );
};

// Khung (px khung) của cổng ra ở thời điểm bắt đầu lao vào.
const portalRect = (k: number, f: number) => {
  const sc = SCENES[k], p = sc.portal!;
  if (sc.kind !== 'film' && sc.kind !== 'intro') return p;
  const keys = sc.kind === 'film' ? shiftKeys(sc, k) : INTRO_KEYS.map((x) => ({ ...x, f: x.f * R }));
  const v = view(keys, f);
  const s = W / v.vw, left = W / 2 - v.cx * s;
  return { x: left + p.x * s, y: v.top + p.y * s, w: p.w * s, h: p.h * s, top: p.top };
};

// ---------- Một cảnh + cú lao vào cổng ở cuối; cảnh sau mọc ra trong cổng rồi phủ kín khung đúng phách ----------
const Shell: React.FC<{ k: number }> = ({ k }) => {
  const f = useF();
  const sc = SCENES[k], next = SCENES[k + 1];
  const L = lead(k), len = sc.bars * BAR;
  if (k && f < L) return null;   // lúc này cảnh đang nằm trong cổng của cảnh trước
  const body = <Body k={k} />;
  const outAt = L + len - D;
  if (!next || !sc.portal || f < outAt) return body;
  const p = portalRect(k, outAt);
  const bw = Math.max(p.w, (p.h * 16) / 9), bh = (bw * 9) / 16;
  const bx = p.x + p.w / 2 - bw / 2, by = p.top ? p.y : p.y + p.h / 2 - bh / 2;
  const F = W / bw;
  const e = zoomEase(interpolate(f, [outAt, outAt + D], [0, 1], clamp));
  const Z = Math.exp(e * Math.log(F));
  const g = (Z - 1) / (F - 1);
  const pcx = bx + bw / 2, pcy = by + bh / 2;
  const qx = pcx + (W / 2 - pcx) * g, qy = pcy + (H / 2 - pcy) * g;
  const onScreen = Z * bw;
  const o = interpolate(Math.log(onScreen), [Math.log(120), Math.log(560)], [0, 1], clamp);
  const rScreen = 44 * (1 - e) + 0;
  return (
    <AbsoluteFill style={{ overflow: 'hidden' }}>
      <AbsoluteFill style={{ transformOrigin: '0 0', transform: `translate(${qx}px, ${qy}px) scale(${Z}) translate(${-pcx}px, ${-pcy}px)` }}>
        {body}
        <div style={{ position: 'absolute', left: bx, top: by, width: W, height: H, transformOrigin: '0 0', transform: `scale(${bw / W})`,
          opacity: o, borderRadius: rScreen / ((Z * bw) / W), overflow: 'hidden' }}>
          <Sequence from={q(outAt)} layout="none"><Body k={k + 1} /></Sequence>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

export const OneShot: React.FC = () => {
  const f = useF();
  return (
    <AbsoluteFill style={{ fontFamily: FONT, overflow: 'hidden', background: '#fff' }}>
      <Audio src={staticFile('oneshot-music.m4a')} volume={(x) => interpolate(x / 2, [0, 4], [0, 1], clamp)} />
      <Audio src={staticFile('oneshot-sfx.m4a')} volume={0.7} />
      {SCENES.map((s, i) => (
        <Sequence key={i} from={q(STARTS[i] - lead(i))} durationInFrames={q(lead(i) + s.bars * BAR)}><Shell k={i} /></Sequence>
      ))}
      <AbsoluteFill style={{ background: '#fff', opacity: interpolate(f, [0, 8], [1, 0], clamp) }} />
    </AbsoluteFill>
  );
};

export const OneShotCompositions = () => (
  <Composition id="OneShot169" component={OneShot} durationInFrames={q(ONESHOT_DURATION)} fps={60} width={W} height={H} />
);
void spring;
