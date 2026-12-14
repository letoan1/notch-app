import React from 'react';
import { AbsoluteFill, Audio, Composition, Easing, Freeze, Img, interpolate, spring, staticFile } from 'remotion';
import { BAR, BEAT, C, Crop, Film, SH, SW, Slot, clamp, lerp, q, useF } from './GuideCut';
import { M, Mask } from './Real';
import { FONT, MONO, VIOLET, base, notchPath } from './Exploded';
import { Clip, Seg } from './Anatomy';

// "Notch thường vs Roost": khung chia đôi, cùng một thứ đưa cho hai cái notch.
// Notch thường lần nào cũng không làm gì (thứ ném vào bật ra, rơi mất); notch có Roost nuốt vào rồi mở ra bảng thật.
// Khung logic 30 fps (useF), xuất 60 fps; nhạc The Last Point, drop rơi đúng lúc notch Roost mở lần đầu (ô nhịp 2).

const W = 1920, H = 1080, fps = 30;
const ZS = 0.72;                       // px nguồn → px khung, cho cả notch lẫn bảng
const LX = 480, RX = 1440;             // tâm hai nửa
export const k01 = (v: number) => Math.min(1, Math.max(0, v));
const OPEN = Easing.bezier(0.3, 0, 0, 1), SHUT = Easing.bezier(0.7, 0, 0.2, 1);
export const openK = (f: number, t0: number, t1: number) =>
  OPEN(interpolate(f, [t0, t0 + 14], [0, 1], clamp)) * (1 - SHUT(interpolate(f, [t1, t1 + 12], [0, 1], clamp)));
// kích thước notch thật (px nguồn): rộng 568, cao 73, bo đáy 22, tai 8; bảng mở: tai 16, bo đáy 37
export const N = { w: 568, h: 73, r: 22, e: 8 };

// ---------- Notch đóng ----------
export const Notch: React.FC<{ cx: number; art?: number; g?: number; dx?: number; z?: number }> = ({ cx, art = 0, g = 0, dx = 0, z: ZS = 0.72 }) => {
  const w = N.w * ZS, h = N.h * ZS, e = N.e * ZS, c = { x: 1428, y: 0, w: 554, h: 70 };
  return (
    <div style={{ position: 'absolute', left: cx - w / 2 + dx, top: 0, width: w, height: h, transformOrigin: '50% 0', transform: `scale(${1 + 0.06 * g})` }}>
      <svg width={w + 2 * e} height={h} style={{ position: 'absolute', left: -e, top: 0, overflow: 'visible' }}>
        <path d={notchPath(w, h, N.r * ZS, e)} transform={`translate(${e} 0)`} fill="#000" />
      </svg>
      {art > 0 && (
        <div style={{ position: 'absolute', left: (c.x - 1421) * ZS, top: 0, width: c.w * ZS, height: c.h * ZS, overflow: 'hidden', opacity: art }}>
          <div style={{ position: 'absolute', left: -c.x * ZS, top: -c.y * ZS, width: SW, height: SH, transform: `scale(${ZS})`, transformOrigin: '0 0' }}>
            <Freeze frame={0}><Film src={41.4} rate={1} /></Freeze>
          </div>
        </div>
      )}
    </div>
  );
};

// ---------- Bảng notch thật mở ra từ notch ----------
// z: tỉ lệ của bảng, nz: tỉ lệ của notch lúc đóng (mặc định bằng z), h: chiều cao nguồn đang hiện (cắt bớt phần dưới)
export const Panel: React.FC<{ cx: number; c: Crop; segs: Seg[]; k: number; masks?: Mask[]; z?: number; nz?: number; h?: number; children?: React.ReactNode }> = ({ cx, c, segs, k, masks, z: ZS = 0.72, nz, h, children }) => {
  if (k <= 0.001) return null;
  const NZ = nz ?? ZS;
  const GW = c.w * ZS, GH = (h ?? c.h) * ZS;
  const sx = lerp((N.w * NZ) / GW, 1, k), sy = lerp((N.h * NZ) / GH, 1, k);
  const e = lerp(N.e * NZ, 16 * ZS, k), ew = e / sx, eh = e / sy;
  const rb = lerp(N.r * NZ, 37 * ZS, k);
  return (
    <div style={{ position: 'absolute', left: cx - GW / 2, top: 0, width: GW, height: GH, transformOrigin: '50% 0', transform: `scale(${sx}, ${sy})` }}>
      {[0, 1].map((side) => (
        <div key={side} style={{ position: 'absolute', top: 0, [side ? 'right' : 'left']: -ew, width: ew, height: eh,
          background: `radial-gradient(${ew}px ${eh}px at ${side ? '100%' : '0'} 100%, transparent 99%, #000 100%)` }} />
      ))}
      <div style={{ position: 'absolute', inset: 0, background: '#000', overflow: 'hidden',
        borderRadius: `0 0 ${rb / sx}px ${rb / sx}px / 0 0 ${rb / sy}px ${rb / sy}px`, boxShadow: `0 26px 60px rgba(20,14,40,${0.22 * k})` }}>
        <div style={{ position: 'absolute', left: -c.x * ZS, top: -c.y * ZS, width: SW, height: SH, transform: `scale(${ZS})`, transformOrigin: '0 0', opacity: k01((k - 0.45) / 0.4) }}>
          <Clip segs={segs} masks={masks} />
          {children}
        </div>
      </div>
    </div>
  );
};

// ---------- Thứ được ném vào notch ----------
// trái: bay lên, đập vào notch, bật ra rồi rơi khỏi khung. phải: bay lên, bị nuốt.
const Y0 = 470, HIT = 12;
export const Thrown: React.FC<{ cx: number; at: number; throwAt: number; eaten: boolean; x0?: number; y0?: number; z?: number; children: React.ReactNode }> = ({ cx, at, throwAt, eaten, x0 = cx, y0 = Y0, z = 0.72, children }) => {
  const f = useF();
  const pop = spring({ frame: f - at, fps, config: { damping: 12, stiffness: 140 } });
  if (pop <= 0.001) return null;
  const bob = Math.sin(f / 12 + x0) * 6 * (f < throwAt ? 1 : 0);
  const p = Easing.in(Easing.quad)(interpolate(f, [throwAt, throwAt + HIT], [0, 1], clamp));
  const hy = N.h * z * 1.18, side = x0 > cx ? 1 : x0 < cx ? -1 : -1;
  let x = lerp(x0, cx, p) + Math.sin(Math.PI * p) * 70 * side, y = lerp(y0, hy, p) + bob, s = pop * lerp(1, 0.62, p), rot = p * 18 * side, op = 1;
  const dt = f - (throwAt + HIT);
  if (dt > 0) {
    if (eaten) {
      const e = Easing.in(Easing.cubic)(k01(dt / 6));
      y = lerp(hy, hy * 0.4, e); s *= 1 - 0.9 * e; op = 1 - e;
    } else {
      x = cx + dt * 5; y = 70 - dt * 7 + 0.5 * 2.4 * dt * dt; rot = -18 + dt * 14; op = 1 - k01((y - 900) / 200);
    }
  }
  if (op <= 0.001) return null;
  return <div style={{ position: 'absolute', left: x, top: y, opacity: op, transform: `translate(-50%, -50%) rotate(${rot}deg) scale(${s})` }}>{children}</div>;
};
export const AppIcon: React.FC<{ name: string }> = ({ name }) => (
  <Img src={staticFile(`apps/${name}.png`)} style={{ width: 150, height: 150, filter: 'drop-shadow(0 14px 22px rgba(20,14,40,.25))' }} />
);
export const FileIcon: React.FC<{ n: string; i: string }> = ({ n, i }) => (
  <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 6 }}>
    <Img src={staticFile(`gate/${i}.png`)} style={{ width: 170, height: 170, filter: 'drop-shadow(0 14px 22px rgba(20,14,40,.25))' }} />
    <div style={{ ...base(26, 550), letterSpacing: 0, color: C.ink }}>{n}</div>
  </div>
);
// notch thường bị ném trúng thì giật nhẹ
const shake = (f: number, hit: number) => (f < hit ? 0 : Math.sin((f - hit) * 1.7) * 8 * Math.exp(-(f - hit) / 5));
export const gulp = (f: number, hit: number) => Math.sin(Math.PI * interpolate(f, [hit - 1, hit + 7], [0, 1], clamp));

// ---------- Chữ ----------
export const Line: React.FC<{ t: string; at: number; outAt?: number; size: number; color?: string; top: number; left?: number; width?: number; weight?: number }> = ({ t, at, outAt, size, color = C.ink, top, left = 0, width = W, weight = 700 }) => (
  <div style={{ position: 'absolute', left, width, top, display: 'flex', justifyContent: 'center', gap: '0.24em', ...base(size, weight), letterSpacing: '-0.03em' }}>
    {t.split(' ').map((w, i) => <Slot key={i} w={w} at={at + i * 1.6} outAt={outAt === undefined ? undefined : outAt + i * 0.7} color={color} />)}
  </div>
);
const Fade: React.FC<{ at: number; outAt: number; children: React.ReactNode; style: React.CSSProperties }> = ({ at, outAt, children, style }) => {
  const f = useF();
  const k = interpolate(f, [at, at + 8, outAt, outAt + 8], [0, 1, 1, 0], clamp);
  return k <= 0 ? null : <div style={{ position: 'absolute', ...style, opacity: k, transform: `translateY(${(1 - k) * 10}px)` }}>{children}</div>;
};
// chú thích nhỏ dưới notch thường: miếng hài lặp lại
const Shrug: React.FC<{ t: string; at: number; outAt: number }> = ({ t, at, outAt }) => (
  <Fade at={at} outAt={outAt} style={{ left: 0, width: 960, top: 150, textAlign: 'center', ...base(40, 500), letterSpacing: '-0.01em', color: '#7a7a80' }}>{t}</Fade>
);

// ---------- Kịch bản ----------
const FULL: Crop = { x: 1112, y: 0, w: 1184, h: 380 };
const A1 = 0, A2 = 2 * BAR, A3 = 4 * BAR, END = 6 * BAR;   // mở đầu, nghe nhạc, gửi tệp
// cảnh: lúc đưa đồ ra, lúc ném bên trái, lúc ném bên phải, lúc bảng mở, lúc bảng đóng
const MUSIC = { show: BAR + 4, left: BAR + 1.5 * BEAT, right: A2 - HIT - 2, open: A2, shut: A3 - 14 };
const FILES = { show: A3 + 4, left: A3 + 1.5 * BEAT, right: A3 + 4 * BEAT - HIT - 2, open: A3 + 4 * BEAT, shut: END - 14 };
const musicSegs: Seg[] = [{ at: 0, src: 190.0, rate: 0 }, { at: MUSIC.open + 10, src: 190.0, rate: 0.5 }, { at: MUSIC.open + 10 + 1.15 * 60, src: 191.15, rate: 0 }];

const VersusFilm: React.FC = () => {
  const f = useF();
  const kM = openK(f, MUSIC.open, MUSIC.shut), kF = openK(f, FILES.open, FILES.shut);
  const kR = Math.max(kM, kF);
  const art = f < MUSIC.shut ? 0 : k01((f - MUSIC.shut - 10) / 6);   // sau lần mở đầu tiên, notch Roost hiện ảnh bìa đang phát
  const dxL = shake(f, MUSIC.left + HIT) + shake(f, FILES.left + HIT);
  const g = gulp(f, MUSIC.right + HIT) + gulp(f, FILES.right + HIT);
  const labels = k01((f - BAR + 4) / 8);
  return (
    <AbsoluteFill style={{ fontFamily: FONT, background: '#eef0f3', overflow: 'hidden' }}>
      <Audio src={staticFile('versus-test-music.m4a')} />
      <Audio src={staticFile('versus-test-sfx.m4a')} volume={0.75} />
      <AbsoluteFill style={{ backgroundImage: 'radial-gradient(rgba(29,29,31,.10) 1.4px, transparent 1.6px)', backgroundSize: '36px 36px', backgroundPosition: '18px 18px' }} />
      {/* đường chia đôi */}
      <div style={{ position: 'absolute', left: 959, top: 0, width: 2, height: 790, background: 'linear-gradient(rgba(29,29,31,.16), rgba(29,29,31,.16) 80%, rgba(29,29,31,0))',
        transformOrigin: '50% 0', transform: `scaleY(${k01(f / 10)})` }} />
      {/* nhãn hai bên */}
      <div style={{ position: 'absolute', left: 0, width: 960, top: 730, textAlign: 'center', font: `600 24px ${MONO}`, letterSpacing: '0.2em', color: '#9a9aa0', opacity: labels }}>NOTCH THƯỜNG</div>
      <div style={{ position: 'absolute', left: 960, width: 960, top: 730, textAlign: 'center', font: `600 24px ${MONO}`, letterSpacing: '0.2em', color: VIOLET, opacity: labels }}>CÓ ROOST</div>

      {/* mở đầu */}
      <Line t="Hai cái notch." at={6} outAt={BAR - 8} size={104} top={380} />
      <Line t="Giống hệt nhau?" at={6 + 1.5 * BEAT} outAt={BAR - 6} size={104} color={VIOLET} top={510} />

      {/* nghe nhạc */}
      <Line t="Cho nghe nhạc." at={BAR + 2} outAt={A3 - 10} size={92} top={820} />
      <Thrown cx={LX} at={MUSIC.show} throwAt={MUSIC.left} eaten={false}><AppIcon name="spotify" /></Thrown>
      <Thrown cx={RX} at={MUSIC.show + 3} throwAt={MUSIC.right} eaten><AppIcon name="spotify" /></Thrown>
      <Shrug t="(không có gì xảy ra)" at={MUSIC.left + HIT + 6} outAt={A3 - 12} />

      {/* gửi tệp */}
      <Line t="Giữ hộ một tệp." at={A3 + 2} outAt={END - 10} size={92} top={820} />
      <Thrown cx={LX} at={FILES.show} throwAt={FILES.left} eaten={false}><FileIcon n="notes.txt" i="txt" /></Thrown>
      <Thrown cx={RX} at={FILES.show + 3} throwAt={FILES.right} eaten><FileIcon n="notes.txt" i="txt" /></Thrown>
      <Shrug t="(rơi mất rồi)" at={FILES.left + HIT + 6} outAt={END - 12} />

      {/* hai cái notch */}
      <Notch cx={LX} dx={dxL} />
      <Panel cx={RX} c={FULL} segs={musicSegs} k={kM} />
      <Panel cx={RX} c={FULL} segs={[{ at: 0, src: 169.6, rate: 0 }]} masks={M.tray} k={kF} />
      {kR < 0.25 && <div style={{ opacity: k01(1 - kR * 4) }}><Notch cx={RX} art={art} g={g} /></div>}
    </AbsoluteFill>
  );
};

export const VERSUS_TEST_DURATION = END + 8;
export const VersusCompositions = () => (
  <Composition id="VersusTest" component={VersusFilm} durationInFrames={q(VERSUS_TEST_DURATION)} fps={60} width={W} height={H} />
);
