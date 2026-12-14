import React from 'react';
import { AbsoluteFill, Audio, Composition, Easing, Freeze, Sequence, continueRender, delayRender, interpolate, spring, staticFile } from 'remotion';
import { BAR, BEAT, C, Film, SH, SW, Slot, clamp, out, q, soft, useF } from './GuideCut';

// Font hệ thống của Mac (San Francisco), nạp thẳng từ /System/Library/Fonts chép vào public/fonts (đã gitignore, không commit)
const sfLoad = typeof document === 'undefined' ? null : (() => {
  const h = delayRender('SF fonts');
  const faces = [new FontFace('RoostSF', `url(${staticFile('fonts/SFNS.ttf')})`, { weight: '1 1000' }),
    new FontFace('RoostSFMono', `url(${staticFile('fonts/SFNSMono.ttf')})`, { weight: '1 1000' })];
  Promise.all(faces.map((x) => x.load())).then((xs) => { xs.forEach((x) => document.fonts.add(x)); continueRender(h); });
  return h;
})();
void sfLoad;
export const FONT = 'RoostSF, system-ui, sans-serif';
export const base = (size: number, weight = 600): React.CSSProperties => ({ font: `${weight} ${size}px/1.12 ${FONT}`, letterSpacing: '-0.02em', whiteSpace: 'pre' });

// "Giải phẫu notch": bảng notch thật tách thành từng lớp nổi trong không gian, có nhãn như bản vẽ kỹ thuật,
// rồi sập lại và đóng vào notch. Bản thử 8 giây cho cảnh duyệt quyền Claude Code.
// Mỗi lớp là một lát cắt của cùng một bản quay, nên khi ghép lại trông đúng như bảng thật.

const W = 1920, H = 1080;
export const VIOLET = '#5b3df5';
export const MONO = 'RoostSFMono, ui-monospace, monospace';
const P = 2200;   // phối cảnh

// Bảng xin quyền trong bản quay (px nguồn): đứng yên ở 38,7 s, bấm Allow thật lúc 39,15 s, hiện Allowed lúc 39,32 s
const PANEL = { x: 1112, y: 0, w: 1184, h: 380 };
const SRC = 38.7, RATE = 0.5, DONE = 39.32;
const PS = 1160 / PANEL.w;   // tỉ lệ hiển thị
const GW = PANEL.w * PS, GH = PANEL.h * PS;
type Slice = { y0: number; y1: number; x0: number; x1: number; z: number; n: string; t: string; sub: string };
const SLICES: Slice[] = [
  { x0: 1140, x1: 2270, y0: 8, y1: 66, z: 430, n: '01', t: 'Các tab', sub: 'Nhạc, khay tệp, gương, máy' },
  { x0: 1145, x1: 2265, y0: 74, y1: 160, z: 310, n: '02', t: 'Ai đang hỏi', sub: 'Dự án, phiên và app Claude' },
  { x0: 1148, x1: 2262, y0: 162, y1: 300, z: 190, n: '03', t: 'Lệnh sắp chạy', sub: 'Đọc rõ trước khi cho phép' },
  { x0: 1145, x1: 2265, y0: 302, y1: 366, z: 64, n: '04', t: 'Một chạm để duyệt', sub: 'Deny, Always allow hoặc Allow' },
];
const ALLOW = { x: 2210, y: 333 };
const CLICK = 2 * BAR + ((39.15 - SRC) / RATE) * 30;
const HOLD = 2 * BAR + ((DONE - SRC) / RATE) * 30;   // sau đó đứng ở khung Allowed, không cho bảng tự thu nhỏ

// Thời điểm (khung logic 30 fps)
const T_IN = 0, T_ISO = BAR, T_EXP = BAR + 6, T_LBL = BAR + BEAT * 2, T_COL = 3 * BAR, T_SHUT = 3 * BAR + BEAT * 2, T_HEAD = 3 * BAR + BEAT * 3;
// Notch thật: mép trên loe ra thành hai tai lõm (bảng mở ~16 px nguồn, notch đóng ~8 px), góc dưới bo tròn
export const NS = 1.1, NW = 568 * NS, NH = 73 * NS, NR = 22 * NS, EAR = 8 * NS, PANEL_EAR = 16;
export const notchPath = (w: number, h: number, r: number, e: number) =>
  `M ${-e} 0 A ${e} ${e} 0 0 1 0 ${e} L 0 ${h - r} Q 0 ${h} ${r} ${h} L ${w - r} ${h} Q ${w} ${h} ${w} ${h - r} L ${w} ${e} A ${e} ${e} 0 0 1 ${w + e} 0 Z`;
export const ClosedNotch: React.FC<{ k: number }> = ({ k }) => {
  const c = { x: 1428, y: 0, w: 554, h: 70 };
  const sc = NS;
  return (
    <div style={{ position: 'absolute', left: W / 2 - NW / 2, top: 0, width: NW, height: NH, opacity: k }}>
      <svg width={NW + 2 * EAR} height={NH} style={{ position: 'absolute', left: -EAR, top: 0, overflow: 'visible' }}>
        <path d={notchPath(NW, NH, NR, EAR)} transform={`translate(${EAR} 0)`} fill="#000" />
      </svg>
      <div style={{ position: 'absolute', left: (c.x - 1421) * sc, top: 0, width: c.w * sc, height: c.h * sc, overflow: 'hidden', borderRadius: `0 0 ${NR}px ${NR}px` }}>
        <div style={{ position: 'absolute', left: -c.x * sc, top: -c.y * sc, width: SW, height: SH, transform: `scale(${sc})`, transformOrigin: '0 0' }}>
          <Freeze frame={0}><Film src={41.4} rate={1} /></Freeze>
        </div>
      </div>
    </div>
  );
};
export const EXPLODED_TEST_DURATION = Math.round(4.6 * BAR);

// Bản quay đứng yên tới ô nhịp 2 rồi chạy
const Clip: React.FC = () => {
  const f = useF();
  if (f < 2 * BAR) return <Freeze frame={0}><Film src={SRC} rate={RATE} /></Freeze>;
  if (f >= HOLD) return <Freeze frame={0}><Film src={DONE} rate={1} /></Freeze>;
  return <Sequence from={q(2 * BAR)} layout="none"><Film src={SRC} rate={RATE} /></Sequence>;
};

// Một lát cắt của bản quay, đặt đúng chỗ trong bảng
const Cut: React.FC<{ x0: number; x1: number; y0: number; y1: number; r?: number; children?: React.ReactNode }> = ({ x0, x1, y0, y1, r = 16, children }) => (
  <div style={{ position: 'absolute', left: (x0 - PANEL.x) * PS, top: (y0 - PANEL.y) * PS, width: (x1 - x0) * PS, height: (y1 - y0) * PS, overflow: 'hidden', borderRadius: r, background: '#000' }}>
    <div style={{ position: 'absolute', left: -x0 * PS, top: -y0 * PS, width: SW, height: SH, transform: `scale(${PS})`, transformOrigin: '0 0' }}>
      <Clip />
      {children}
    </div>
  </div>
);

const rad = (d: number) => (d * Math.PI) / 180;
// Chiếu một điểm của bảng (toạ độ so với tâm bảng, px hiển thị) ra khung hình, đúng như CSS làm
const project = (u: number, v: number, z: number, ax: number, az: number, gx: number, gy: number) => {
  const x1 = u * Math.cos(rad(az)) - v * Math.sin(rad(az)), y1 = u * Math.sin(rad(az)) + v * Math.cos(rad(az));
  const y2 = y1 * Math.cos(rad(ax)) - z * Math.sin(rad(ax)), z2 = y1 * Math.sin(rad(ax)) + z * Math.cos(rad(ax));
  const k = P / (P - z2);
  return { x: W / 2 + (gx + x1 - W / 2) * k, y: H / 2 + (gy + y2 - H / 2) * k };
};

const Label: React.FC<{ s: Slice; i: number; ax: number; az: number; gx: number; gy: number; e: number; gone: number }> = ({ s, i, ax, az, gx, gy, e, gone }) => {
  const f = useF();
  const at = T_LBL + i * BEAT;
  const k = soft(interpolate(f, [at, at + 12], [0, 1], clamp));
  if (k <= 0 || gone >= 1) return null;
  const u = ((s.x1 - PANEL.x) - PANEL.w / 2) * PS, v = (((s.y0 + s.y1) / 2 - PANEL.y) - PANEL.h / 2) * PS;
  const a = project(u, v, s.z * e, ax, az, gx, gy);
  const lx = 1450, ly = 230 + i * 170;
  const mid = lx - 40;
  const len = Math.hypot(mid - a.x, ly - a.y) + 40;
  return (
    <>
      <svg width={W} height={H} style={{ position: 'absolute', left: 0, top: 0, opacity: 1 - gone }}>
        <circle cx={a.x} cy={a.y} r={6 * k} fill={VIOLET} />
        <circle cx={a.x} cy={a.y} r={14 * k} fill="none" stroke={VIOLET} strokeOpacity={0.35} strokeWidth={2} />
        <polyline points={`${a.x},${a.y} ${mid},${ly} ${lx - 14},${ly}`} fill="none" stroke={C.ink} strokeOpacity={0.45} strokeWidth={1.6}
          strokeDasharray={len} strokeDashoffset={len * (1 - k)} />
      </svg>
      <div style={{ position: 'absolute', left: lx, top: ly - 34, opacity: (1 - gone) * k, transform: `translateX(${(1 - k) * 20}px)` }}>
        <div style={{ display: 'flex', alignItems: 'baseline', gap: 14 }}>
          <span style={{ font: `600 24px ${MONO}`, color: VIOLET }}>{s.n}</span>
          <span style={{ ...base(44, 650), color: C.ink }}>{s.t}</span>
        </div>
        <div style={{ ...base(26, 450), color: '#6e6e73', marginLeft: 46, marginTop: 8 }}>{s.sub}</div>
      </div>
    </>
  );
};

const Glow: React.FC = () => {
  const f = useF();
  const r = interpolate(f, [CLICK, CLICK + 18], [0, 1], clamp);
  if (r <= 0 || r >= 1) return null;
  return <div style={{ position: 'absolute', left: ALLOW.x - 140, top: ALLOW.y - 140, width: 280, height: 280, borderRadius: '50%', opacity: 1 - r,
    transform: `scale(${0.4 + out(r)})`, background: 'radial-gradient(circle, rgba(255,190,140,.9) 0%, rgba(255,122,53,.45) 40%, rgba(255,122,53,0) 70%)' }} />;
};

export const ExplodedTest: React.FC = () => {
  const f = useF();
  const fps = 30;
  // 1. bảng rơi ra từ mép trên; 2. xoay sang góc chéo, tách lớp; 3. bấm Allow; 4. sập lại, đóng vào notch
  const drop = spring({ frame: f - T_IN, fps, config: { damping: 16, stiffness: 110 } });
  const turn = Easing.bezier(0.65, 0, 0.25, 1)(interpolate(f, [T_ISO, T_ISO + 20], [0, 1], clamp));
  const back = Easing.bezier(0.6, 0, 0.3, 1)(interpolate(f, [T_COL + 4, T_COL + 18], [0, 1], clamp));
  const r = turn * (1 - back);
  const drift = interpolate(f, [T_ISO + 20, T_COL], [0, 1], clamp);
  const ax = 50 * r - 4 * drift * r, az = -24 * r + 5 * drift * r;
  const flatY = GH / 2;
  const gx = W / 2 + (835 - W / 2) * r, gy = flatY + (610 - flatY) * r;
  const shut = Easing.bezier(0.7, 0, 0.2, 1)(interpolate(f, [T_SHUT, T_SHUT + 12], [0, 1], clamp));
  // tách lớp: lò xo từng lớp, lớp dưới đi trước; lúc sập thì ngược lại
  const ex = (i: number) => {
    const o = spring({ frame: f - T_EXP - (SLICES.length - 1 - i) * 3, fps, config: { damping: 13, stiffness: 120 } });
    const c = spring({ frame: f - T_COL - i * 2, fps, config: { damping: 18, stiffness: 180 } });
    return Math.max(0, o * (1 - c));   // lò xo vượt quá thì lớp chui ra sau đế, nên chặn ở 0
  };
  const exAll = spring({ frame: f - T_EXP, fps, config: { damping: 13, stiffness: 120 } }) * (1 - back);
  const press = Math.sin(Math.PI * interpolate(f, [CLICK - 2, CLICK + 10], [0, 1], clamp));
  const labelsGone = interpolate(f, [T_COL - 4, T_COL + 6], [0, 1], clamp);
  // đóng vào notch: bảng co về đúng cỡ notch thật ở mép trên
  const nW = NW, nH = NH;
  const sx = 1 + (nW / GW - 1) * shut, sy = 1 + (nH / GH - 1) * shut;
  const yTop = Math.min(0, (1 - drop) * -(GH + 80));   // luôn dính mép trên như notch thật
  const headIn = T_HEAD;
  const hdr = soft(interpolate(f, [T_ISO + 6, T_ISO + 18], [0, 1], clamp)) * (1 - labelsGone);
  const real = soft(interpolate(f, [T_SHUT + 11, T_SHUT + 17], [0, 1], clamp));
  return (
    <AbsoluteFill style={{ fontFamily: FONT, background: '#eef0f3', overflow: 'hidden' }}>
      <Audio src={staticFile('exploded-test-music.m4a')} />
      <Audio src={staticFile('exploded-test-sfx.m4a')} volume={0.7} />
      <AbsoluteFill style={{ backgroundImage: 'radial-gradient(rgba(29,29,31,.10) 1.4px, transparent 1.6px)', backgroundSize: '36px 36px', backgroundPosition: '18px 18px' }} />
      {/* khung bản vẽ */}
      <div style={{ position: 'absolute', left: 64, top: 52, display: 'flex', gap: 18, alignItems: 'baseline', opacity: hdr }}>
        <span style={{ font: `600 22px ${MONO}`, color: VIOLET }}>01</span>
        <span style={{ font: `600 20px ${FONT}`, letterSpacing: '0.16em', color: '#6e6e73' }}>DUYỆT QUYỀN CLAUDE CODE</span>
      </div>
      <div style={{ position: 'absolute', right: 64, top: 52, font: `600 20px ${MONO}`, letterSpacing: '0.2em', color: '#9a9aa0', opacity: hdr }}>ROOST</div>
      {/* bóng dưới sàn */}
      <div style={{ position: 'absolute', left: gx - GW * 0.5, top: gy + 120 * r, width: GW, height: 90, borderRadius: '50%', background: 'rgba(20,14,40,.28)',
        filter: 'blur(40px)', opacity: r * 0.9, transform: `scaleX(${0.9 + 0.1 * r})` }} />
      <AbsoluteFill style={{ perspective: P, perspectiveOrigin: '50% 50%' }}>
        <div style={{ position: 'absolute', left: gx - GW / 2, top: shut > 0 ? 0 : gy - GH / 2, width: GW, height: GH,
          transformStyle: 'preserve-3d', transformOrigin: shut > 0 ? '50% 0' : '50% 50%',
          transform: shut > 0 ? `translateY(${yTop}px) scale(${sx}, ${sy})` : `translateY(${yTop}px) rotateX(${ax}deg) rotateZ(${az}deg)` }}>
          {/* hai tai lõm ở mép trên, chỉ có khi bảng dính mép (không có lúc xoay chéo) */}
          {r < 0.99 && [0, 1].map((side) => {
            const e = PANEL_EAR * PS + (EAR - PANEL_EAR * PS) * shut, ew = e / sx, eh = e / sy;
            return <div key={side} style={{ position: 'absolute', top: 0, [side ? 'right' : 'left']: -ew, width: ew, height: eh, opacity: 1 - r,
              background: `radial-gradient(${ew}px ${eh}px at ${side ? '100%' : '0'} 100%, transparent 99%, #000 100%)` }} />;
          })}
          {/* đế bảng */}
          <div style={{ position: 'absolute', inset: 0, background: '#000', borderRadius: `${14 * r * (1 - shut)}px ${14 * r * (1 - shut)}px ${36 + (NR / sx - 36) * shut}px ${36 + (NR / sx - 36) * shut}px / ${14 * r * (1 - shut)}px ${14 * r * (1 - shut)}px ${36 + (NR / sy - 36) * shut}px ${36 + (NR / sy - 36) * shut}px`,
            boxShadow: `0 ${30 * (1 - r)}px ${60 * (1 - r)}px rgba(20,14,40,${0.25 * (1 - shut)}), inset 0 0 0 1.5px rgba(255,255,255,${0.10 * exAll})` }} />
          {shut < 0.35 && SLICES.map((s, i) => (
            <div key={i} style={{ position: 'absolute', inset: 0, transformStyle: 'preserve-3d',
              transform: `translateZ(${1 + i * 0.5 + s.z * ex(i) + (i === 3 ? 26 * press : 0)}px)`, opacity: 1 - shut / 0.35 }}>
              <div style={{ position: 'absolute', inset: 0, filter: ex(i) > 0.02 ? `drop-shadow(0 ${18 * ex(i)}px ${26 * ex(i)}px rgba(20,14,40,.35))` : undefined }}>
                <Cut {...s} r={ex(i) > 0.02 ? 14 : 0}>{i === 3 && <Glow />}</Cut>
              </div>
            </div>
          ))}
        </div>
      </AbsoluteFill>
      <svg width={W} height={H} style={{ position: 'absolute', left: 0, top: 0, opacity: (1 - labelsGone) * Math.min(1, exAll * 1.5) }}>
        {SLICES.map((s, i) => [s.x0, s.x1].map((x, j) => {
          const u = (x - PANEL.x - PANEL.w / 2) * PS, v = (s.y1 - PANEL.y - PANEL.h / 2) * PS;
          const a = project(u, v, s.z * ex(i), ax, az, gx, gy), b = project(u, v, 0, ax, az, gx, gy);
          return <line key={`${i}${j}`} x1={a.x} y1={a.y} x2={b.x} y2={b.y} stroke={VIOLET} strokeOpacity={0.85} strokeWidth={2} strokeDasharray="6 7" />;
        }))}
      </svg>
      {SLICES.map((s, i) => <Label key={i} s={s} i={i} ax={ax} az={az} gx={gx} gy={gy} e={ex(i)} gone={labelsGone} />)}
      {real > 0 && <ClosedNotch k={real} />}
      {/* câu chốt */}
      {f >= headIn - 2 && (
        <div style={{ position: 'absolute', left: 0, right: 0, top: 440, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 10 }}>
          <div style={{ ...base(92, 700), display: 'flex', gap: '0.24em', letterSpacing: '-0.035em' }}>
            {'Claude xin quyền,'.split(' ').map((w, i) => <Slot key={i} w={w} at={headIn + i * 1.8} color={C.ink} />)}
          </div>
          <div style={{ ...base(92, 700), display: 'flex', gap: '0.24em', letterSpacing: '-0.035em' }}>
            {'bạn duyệt ngay trên notch.'.split(' ').map((w, i) => <Slot key={i} w={w} at={headIn + 6 + i * 1.8} color={VIOLET} />)}
          </div>
        </div>
      )}
    </AbsoluteFill>
  );
};

export const ExplodedCompositions = () => (
  <Composition id="ExplodedTest" component={ExplodedTest} durationInFrames={q(EXPLODED_TEST_DURATION)} fps={60} width={W} height={H} />
);
