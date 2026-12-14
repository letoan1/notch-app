import React from 'react';
import { AbsoluteFill, Audio, Composition, Easing, Img, Sequence, interpolate, spring, staticFile } from 'remotion';
import { BAR, BEAT, C, Crop, SH, SW, clamp, lerp, out, q, seed, soft, useF } from './GuideCut';
import { M, Mask } from './Real';
import { ClosedNotch, EAR, FONT, NH, NR, NW, PANEL_EAR, base } from './Exploded';
import { Clip, Glow, Pair, Seg } from './Anatomy';

// "Notch là cái cổng": mỗi cảnh có đồ vật thật đi vào hoặc đi ra qua notch, mỗi cảnh một cách riêng.
// Bảng notch thật mở ra từ notch và đóng lại vào notch như app thật. Khung logic 30 fps (useF), xuất 60 fps.

const W = 1920, H = 1080, PS = 1160 / 1184, fps = 30;
const k01 = (v: number) => Math.min(1, Math.max(0, v));
const OPEN = Easing.bezier(0.3, 0, 0, 1), SHUT = Easing.bezier(0.7, 0, 0.2, 1);
// độ mở của bảng: mở trong 14 khung từ t0, đóng trong 12 khung từ t1
const openK = (f: number, t0: number, t1: number) =>
  OPEN(interpolate(f, [t0, t0 + 14], [0, 1], clamp)) * (1 - SHUT(interpolate(f, [t1, t1 + 12], [0, 1], clamp)));

// ---------- Bảng notch mở từ notch ----------
const Panel: React.FC<{ c: Crop; segs: Seg[]; k: number; h?: number; ps?: number; masks?: Mask[] }> = ({ c, segs, k, h, ps = PS, masks }) => {
  if (k <= 0.001) return null;
  const GW = c.w * ps, GH = (h ?? c.h) * ps;
  const sx = lerp(NW / GW, 1, k), sy = lerp(NH / GH, 1, k);
  const e = lerp(EAR, PANEL_EAR * ps, k), ew = e / sx, eh = e / sy;
  const rb = lerp(NR, 36, k);
  return (
    <div style={{ position: 'absolute', left: W / 2 - GW / 2, top: 0, width: GW, height: GH, transformOrigin: '50% 0', transform: `scale(${sx}, ${sy})` }}>
      {[0, 1].map((side) => (
        <div key={side} style={{ position: 'absolute', top: 0, [side ? 'right' : 'left']: -ew, width: ew, height: eh,
          background: `radial-gradient(${ew}px ${eh}px at ${side ? '100%' : '0'} 100%, transparent 99%, #000 100%)` }} />
      ))}
      <div style={{ position: 'absolute', inset: 0, background: '#000', overflow: 'hidden',
        borderRadius: `0 0 ${rb / sx}px ${rb / sx}px / 0 0 ${rb / sy}px ${rb / sy}px`, boxShadow: `0 30px 70px rgba(20,14,40,${0.22 * k})` }}>
        <div style={{ position: 'absolute', left: -c.x * ps, top: -c.y * ps, width: SW, height: SH, transform: `scale(${ps})`, transformOrigin: '0 0', opacity: k01((k - 0.45) / 0.4) }}>
          <Clip segs={segs} masks={masks} />
        </div>
      </div>
    </div>
  );
};
// notch thật (ảnh bìa + nốt nhạc), hiện khi bảng đóng; g: nhún khi có thứ chui vào
const Notch: React.FC<{ k: number; g?: number }> = ({ k, g = 0 }) => (k <= 0 ? null :
  <div style={{ position: 'absolute', inset: 0, transformOrigin: '960px 0', transform: `scale(${1 + 0.05 * g})` }}><ClosedNotch k={k} /></div>);
// một mẩu bản quay thật, cắt theo khung nguồn
export const CropView: React.FC<{ c: Crop; segs: Seg[]; s: number; masks?: Mask[]; r?: number | string; children?: React.ReactNode }> = ({ c, segs, s, masks, r = 16, children }) => (
  <div style={{ position: 'relative', width: c.w * s, height: c.h * s, overflow: 'hidden', borderRadius: r, background: '#000' }}>
    <div style={{ position: 'absolute', left: -c.x * s, top: -c.y * s, width: SW, height: SH, transform: `scale(${s})`, transformOrigin: '0 0' }}>
      <Clip segs={segs} masks={masks} />
      {children}
    </div>
  </div>
);
// đường xoáy vào notch (giống đoạn mở đầu): p 0 → 1
const suck = (x: number, y: number, p: number, dir: number) => {
  const nx = 960, ny = 34, dx = x - nx, dy = y - ny;
  const rr = Math.hypot(dx, dy) * (1 - p), ph = Math.atan2(dy, dx) + p * 0.7 * dir;
  return { x: nx + Math.cos(ph) * rr, y: ny + Math.sin(ph) * rr, s: 1 - 0.85 * p, op: 1 - interpolate(p, [0.8, 1], [0, 1], clamp) };
};
const gulpAt = (f: number, t: number) => Math.sin(Math.PI * interpolate(f, [t - 2, t + 6], [0, 1], clamp));

// ---------- Cảnh: khay tệp. Tệp thật bị notch nuốt, notch mở ra là khay, rồi một tệp được kéo ra lại ----------
const FILES = [
  { n: 'anh-1.png', i: 'png', x: 290, y: 430 }, { n: 'demo.mp4', i: 'mp4', x: 590, y: 600 }, { n: 'notes.txt', i: 'txt', x: 850, y: 410 },
  { n: 'ideas.txt', i: 'txt', x: 1090, y: 610 }, { n: 'anh-2.jpg', i: 'jpg', x: 1350, y: 420 }, { n: 'clip.mov', i: 'mov', x: 1630, y: 590 },
];
const SUCK_ORDER = [2, 3, 1, 4, 0, 5];
const ICON = 200;
const FileIcon: React.FC<{ n: string; i: string }> = ({ n, i }) => (
  <div style={{ width: 260, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 8 }}>
    <Img src={staticFile(`gate/${i}.png`)} style={{ width: ICON, height: ICON, filter: 'drop-shadow(0 16px 26px rgba(20,14,40,.26))' }} />
    <div style={{ ...base(26, 550), letterSpacing: 0, color: C.ink }}>{n}</div>
  </div>
);
const TRAY: Crop = { x: 1112, y: 0, w: 1184, h: 380 };
export const TRAY_BARS = 3;
const Tray: React.FC = () => {
  const f = useF();
  const E = TRAY_BARS * BAR, tOpen = 2 * BAR - 14, tShut = E - 12, tOut = 2 * BAR + BEAT;
  const sAt = (j: number) => BAR + j * (BEAT / 3);
  let g = 0;
  const items = FILES.map((F, i) => {
    const j = SUCK_ORDER.indexOf(i), t = sAt(j);
    g += gulpAt(f, t + 14);
    const land = spring({ frame: f - i * 3, fps, config: { damping: 13, stiffness: 110 } });
    const bob = Math.sin(f / 14 + i * 1.7) * 6;
    const hx = F.x, hy = lerp(H + 160, F.y, land) + bob;
    const p = Easing.in(Easing.cubic)(interpolate(f, [t, t + 14], [0, 1], clamp));
    const sp = suck(hx, hy, p, i % 2 ? 1 : -1);
    const rot = lerp((i % 2 ? 1 : -1) * 20, (seed(i, 3) - 0.5) * 10, land) + (i % 2 ? 1 : -1) * p * 80;
    return { F, i, ...sp, rot, show: p < 1 };
  });
  const k = openK(f, tOpen, tShut);
  // tệp notes.txt được kéo ra khỏi khay, rơi xuống mặt bàn
  const pull = spring({ frame: f - tOut, fps, config: { damping: 14, stiffness: 120 } });
  const ox = lerp(960 - 580 + (1240 - 1112) * PS, 640, pull), oy = lerp(210, 600, pull);
  const outOp = f < tOut ? 0 : Math.min(1, (f - tOut) / 3) * (1 - interpolate(f, [E - 8, E], [0, 1], clamp));
  return (
    <AbsoluteFill>
      <Pair a="Kéo tệp vào notch," b="lấy ra lúc cần." at={8} bAt={tOut + 4} outAt={E - 12} top={820} size={78} />
      {items.map((it) => it.show && (
        <div key={it.i} style={{ position: 'absolute', left: it.x - 130, top: it.y - ICON / 2, opacity: it.op, transform: `rotate(${it.rot}deg) scale(${it.s})` }}>
          <FileIcon n={it.F.n} i={it.F.i} />
        </div>
      ))}
      <Panel c={TRAY} segs={[{ at: 0, src: 169.6, rate: 0 }]} masks={M.tray} k={k} />
      <Notch k={k01(1 - k * 4)} g={g} />
      {outOp > 0 && (
        <div style={{ position: 'absolute', left: ox - 130, top: oy - ICON / 2, opacity: outOp, transform: `rotate(${lerp(0, -6, pull)}deg) scale(${lerp(0.42, 1, pull)})` }}>
          <FileIcon n="notes.txt" i="txt" />
        </div>
      )}
    </AbsoluteFill>
  );
};

// ---------- Cảnh: câu hỏi. Notch chia bốn lựa chọn như chia bài, chọn một lá thì lá đó bay về notch ----------
const ASKP: Crop = { x: 1112, y: 0, w: 1184, h: 516 };
const OPTS: Crop[] = [{ x: 1153, y: 178, w: 545, h: 99 }, { x: 1710, y: 178, w: 546, h: 99 }, { x: 1153, y: 290, w: 545, h: 99 }, { x: 1710, y: 290, w: 546, h: 99 }];
const CS = 1.3;
export const ASK_BARS = 3;
const Ask: React.FC = () => {
  const f = useF();
  const E = ASK_BARS * BAR, tShut = E - 12, tClick = 2 * BAR - BEAT, tFly = tClick + 6, tIn = tFly + 13;
  const hdr = interpolate(f, [tIn, tIn + 12], [172, 516], { ...clamp, easing: Easing.bezier(0.3, 0, 0, 1) });
  const k = openK(f, 0, tShut);
  const retro: Seg[] = [{ at: 0, src: 47.6, rate: 0 }, { at: tClick - 28.2, src: 47.6, rate: 0.5 }, { at: tClick - 0.6, src: 48.06, rate: 0 }];
  return (
    <AbsoluteFill>
      <Pair a="Claude hỏi," b="bạn chọn ngay trên notch." at={6} outAt={E - 12} top={840} size={74} />
      <Panel c={ASKP} h={hdr} segs={f < tIn ? [{ at: 0, src: 47.11, rate: 0 }] : [{ at: 0, src: 48.3, rate: 0 }]} k={k} />
      {OPTS.map((c, i) => {
        const deal = spring({ frame: f - (BEAT * 1.2 + i * BEAT / 2), fps, config: { damping: 14, stiffness: 120 } });
        if (deal <= 0.001) return null;
        const col = i % 2, row = Math.floor(i / 2);
        const tx = 960 + (col ? 1 : -1) * (c.w * CS / 2 + 22), ty = 450 + row * (c.h * CS + 36);
        const bob = Math.sin(f / 16 + i * 1.3) * 5;
        let x = lerp(960, tx, deal), y = lerp(150, ty, deal) + bob * deal, s = lerp(0.35, 1, deal), rot = lerp(0, (col ? 1 : -1) * 2.5, deal), op = Math.min(1, deal * 3);
        const chosen = i === 3;
        if (!chosen) {
          const d = Easing.in(Easing.cubic)(interpolate(f, [tClick + 2, tClick + 16], [0, 1], clamp));
          y += d * 420; rot += (col ? 1 : -1) * d * 25; op *= k01(1 - d * 1.6);
        } else {
          s *= 1 + 0.07 * Math.sin(Math.PI * interpolate(f, [tClick, tClick + 8], [0, 1], clamp));
          const p = Easing.in(Easing.cubic)(interpolate(f, [tFly, tIn], [0, 1], clamp));
          x = lerp(x, 960, p); y = lerp(y, 60, p); s *= 1 - 0.85 * p; rot = lerp(rot, -10, p); op *= 1 - interpolate(p, [0.85, 1], [0, 1], clamp);
        }
        if (op <= 0.001) return null;
        return (
          <div key={i} style={{ position: 'absolute', left: x - (c.w * CS) / 2, top: y - (c.h * CS) / 2, opacity: op, transform: `rotate(${rot}deg) scale(${s})`,
            filter: 'drop-shadow(0 22px 30px rgba(20,14,40,.28))' }}>
            <CropView c={c} segs={chosen ? retro : [{ at: 0, src: 47.11, rate: 0 }]} s={CS} r={18}>
              {chosen && <Glow at={tClick} x={1752} y={380} />}
            </CropView>
          </div>
        );
      })}
      <Notch k={k01(1 - k * 4)} />
    </AbsoluteFill>
  );
};

// ---------- Clip thử ----------
const PARTS = [{ bars: TRAY_BARS, el: <Tray /> }, { bars: ASK_BARS, el: <Ask /> }];
const STARTS = PARTS.reduce<number[]>((a, p, i) => [...a, i ? a[i - 1] + PARTS[i - 1].bars * BAR : 0], []);
const DUR = STARTS[STARTS.length - 1] + PARTS[PARTS.length - 1].bars * BAR + 8;
const GateTest: React.FC = () => (
  <AbsoluteFill style={{ fontFamily: FONT, background: '#eef0f3', overflow: 'hidden' }}>
    <Audio src={staticFile('gate-test-music.m4a')} />
    <Audio src={staticFile('gate-test-sfx.m4a')} volume={0.7} />
    <AbsoluteFill style={{ backgroundImage: 'radial-gradient(rgba(29,29,31,.10) 1.4px, transparent 1.6px)', backgroundSize: '36px 36px', backgroundPosition: '18px 18px' }} />
    {PARTS.map((p, i) => <Sequence key={i} from={q(STARTS[i])} durationInFrames={q(p.bars * BAR)}>{p.el}</Sequence>)}
    <Sequence from={q(STARTS[STARTS.length - 1] + PARTS[PARTS.length - 1].bars * BAR)}><Notch k={1} /></Sequence>
  </AbsoluteFill>
);
export const GateCompositions = () => (
  <Composition id="GateTest" component={GateTest} durationInFrames={q(DUR)} fps={60} width={W} height={H} />
);
void out; void soft;
