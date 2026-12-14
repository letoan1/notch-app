import React from 'react';
import { HV, V } from './layout';
import { T as tr } from './lang';
import { AbsoluteFill, Audio, Composition, Easing, Freeze, Img, Sequence, interpolate, spring, staticFile } from 'remotion';
import { BAR, BEAT, C, Crop, Film, ICONS, PET_CROP, SH, SW, Slot, T, clamp, lerp, out, q, seed, soft, useF } from './GuideCut';
import { M, Mask } from './Real';
import { ClosedNotch, EAR, FONT, MONO, NH, NR, NW, PANEL_EAR, VIOLET, base } from './Exploded';

// "Giải phẫu notch": mỗi tính năng là một bảng notch thật mở ra từ notch, xoay chéo, tách thành từng lớp có nhãn
// như bản vẽ kỹ thuật, rồi sập lại và đóng về notch. Cảnh sau mở ra từ chính notch đó.
// Khung logic 30 fps (useF), xuất 60 fps; nhạc The Last Point (raspberrymusic, Pixabay), drop 1 ở ô nhịp 2, drop 2 ở ô 34.

const W = 1920, H = 1080, P = 2200, PS = 1160 / 1184;
const fps = 30;

export type Seg = { at: number; src: number; rate: number };   // rate 0: đứng yên ở src
type Label = { n: string; t: string; sub: string };
export type Layer = { c: Crop; pos?: [number, number]; z: number;   // pos: px nguồn so với góc bảng
  segs?: Seg[]; label?: Label; late?: boolean; r?: number | string; masks?: Mask[] };
export type Spec = {
  bars: number; panel: Crop; segs: Seg[]; layers: Layer[]; side: 'right' | 'left'; head?: string; title?: [string, string]; lbl?: number;
  vert?: boolean; plain?: boolean; gx?: number; clicks?: { at: number; x: number; y: number }[]; masks?: Mask[]; scale?: number; iso?: number; shutAt?: number; gy?: number; tower?: boolean;
};

const layerBox = (L: Layer, sp: Spec, ps: number) => {
  const [px, py] = L.pos ?? [L.c.x - sp.panel.x, L.c.y - sp.panel.y];
  return { x: px * ps, y: py * ps, w: L.c.w * ps, h: L.c.h * ps };
};
// ---------- Bản quay ----------
export const Clip: React.FC<{ segs: Seg[]; masks?: Mask[] }> = ({ segs, masks }) => {
  const f = useF();
  let s = segs[0];
  for (const x of segs) if (f >= x.at) s = x;
  if (!s.rate) return <Freeze frame={0}><Film src={s.src} rate={1} masks={masks} /></Freeze>;
  return <Sequence from={q(s.at)} layout="none"><Film src={s.src} rate={s.rate} masks={masks} /></Sequence>;
};
export const Glow: React.FC<{ at: number; x: number; y: number }> = ({ at, x, y }) => {
  const f = useF();
  const r = interpolate(f, [at, at + 18], [0, 1], clamp);
  if (r <= 0 || r >= 1) return null;
  return <div style={{ position: 'absolute', left: x - 140, top: y - 140, width: 280, height: 280, borderRadius: '50%', opacity: 1 - r,
    transform: `scale(${0.4 + out(r)})`, background: 'radial-gradient(circle, rgba(255,190,140,.9) 0%, rgba(255,122,53,.45) 40%, rgba(255,122,53,0) 70%)' }} />;
};
const Cut: React.FC<{ L: Layer; sp: Spec; ps: number }> = ({ L, sp, ps }) => {
  const { x: px, y: py } = layerBox(L, sp, ps);
  const r = L.r ?? 14;
  return (
    <div style={{ position: 'absolute', left: px, top: py, width: L.c.w * ps, height: L.c.h * ps, overflow: 'hidden', borderRadius: typeof r === 'number' ? r : r, background: '#000' }}>
      <div style={{ position: 'absolute', left: -L.c.x * ps, top: -L.c.y * ps, width: SW, height: SH, transform: `scale(${ps})`, transformOrigin: '0 0' }}>
        <Clip segs={L.segs ?? sp.segs} masks={L.masks ?? sp.masks} />
        {(sp.clicks ?? []).filter((c) => c.x >= L.c.x && c.x <= L.c.x + L.c.w && c.y >= L.c.y && c.y <= L.c.y + L.c.h).map((c, i) => <Glow key={i} {...c} />)}
      </div>
    </div>
  );
};


// ---------- Hình học ----------
const rad = (d: number) => (d * Math.PI) / 180;
const project = (u: number, v: number, z: number, ax: number, az: number, gx: number, gy: number) => {
  const x1 = u * Math.cos(rad(az)) - v * Math.sin(rad(az)), y1 = u * Math.sin(rad(az)) + v * Math.cos(rad(az));
  const y2 = y1 * Math.cos(rad(ax)) - z * Math.sin(rad(ax)), z2 = y1 * Math.sin(rad(ax)) + z * Math.cos(rad(ax));
  const k = P / (P - z2);
  return { x: W / 2 + (gx + x1 - W / 2) * k, y: H / 2 + (gy + y2 - H / 2) * k };
};

// ---------- Chữ ----------
export const Pair: React.FC<{ a: string; b: string; at: number; bAt?: number; outAt?: number; top: number; size?: number }> = ({ a, b, at, bAt, outAt, top, size = 86 }) => {
  const row = (t: string, t0: number, color: string, sz: number) => (
    <div style={{ ...base(sz, 700), display: 'flex', justifyContent: 'center', gap: '0.24em', letterSpacing: '-0.035em' }}>
      {t.split(' ').map((w, i) => <Slot key={i} w={w} at={t0 + i * 1.6} outAt={outAt === undefined ? undefined : outAt + i * 0.7} color={color} />)}
    </div>
  );
  return <div style={{ position: 'absolute', left: 0, right: 0, top, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 8 }}>{row(a, at, C.ink, size)}{row(b, bAt ?? at + 6, VIOLET, size * 1.06)}</div>;
};
const Header: React.FC<{ t: string; k: number }> = ({ t, k }) => {
  const [n, ...rest] = t.split(' ');
  return (
    <>
      <div style={{ position: 'absolute', left: 64, top: 52, display: 'flex', gap: 18, alignItems: 'baseline', opacity: k }}>
        <span style={{ font: `600 22px ${MONO}`, color: VIOLET }}>{n}</span>
        <span style={{ font: `600 20px ${FONT}`, letterSpacing: '0.16em', color: '#6e6e73' }}>{rest.join(' ')}</span>
      </div>
      <div style={{ position: 'absolute', right: 64, top: 52, font: `600 20px ${MONO}`, letterSpacing: '0.2em', color: '#9a9aa0', opacity: k }}>ROOST</div>
    </>
  );
};
const Tag: React.FC<{ L: Label; a: { x: number; y: number }; i: number; count: number; side: 'right' | 'left'; at: number; gone: number; vert?: boolean }> = ({ L, a, i, count, side, at, gone, vert }) => {
  const f = useF();
  const k = soft(interpolate(f, [at, at + 12], [0, 1], clamp));
  if (k <= 0 || gone >= 1) return null;
  const gap = count > 3 ? 170 : 200, ly = vert ? 1010 + i * 165 : 540 - ((count - 1) * gap) / 2 + i * gap + 10;
  // khung dọc: nhãn xếp cột dưới thẻ, chữ canh trái, đường dóng từ mép trái thẻ xuống
  const right = vert || side === 'right';
  const tx = vert ? 420 : right ? 1450 : 470, mid = right ? tx - 40 : tx + 40, end = right ? tx - 14 : tx + 14;
  const len = Math.hypot(mid - a.x, ly - a.y) + 40;
  return (
    <>
      <svg width={W} height={HV} style={{ position: 'absolute', left: 0, top: 0, opacity: 1 - gone }}>
        <circle cx={a.x} cy={a.y} r={6 * k} fill={VIOLET} />
        <circle cx={a.x} cy={a.y} r={14 * k} fill="none" stroke={VIOLET} strokeOpacity={0.35} strokeWidth={2} />
        <polyline points={`${a.x},${a.y} ${mid},${ly} ${end},${ly}`} fill="none" stroke={C.ink} strokeOpacity={0.45} strokeWidth={1.6} strokeDasharray={len} strokeDashoffset={len * (1 - k)} />
      </svg>
      <div style={{ position: 'absolute', top: ly - 34, ...(right ? { left: tx } : { right: W - tx }), opacity: (1 - gone) * k, transform: `translateX(${(right ? 1 : -1) * (1 - k) * 20}px)`,
        display: 'flex', flexDirection: 'column', alignItems: right ? 'flex-start' : 'flex-end' }}>
        <div style={{ display: 'flex', alignItems: 'baseline', gap: 14, flexDirection: right ? 'row' : 'row-reverse' }}>
          <span style={{ font: `600 24px ${MONO}`, color: VIOLET }}>{L.n}</span>
          <span style={{ ...base(44, 650), color: C.ink }}>{L.t}</span>
        </div>
        <div style={{ ...base(26, 450), color: '#6e6e73', marginTop: 8, [right ? 'marginLeft' : 'marginRight']: 46 }}>{L.sub}</div>
      </div>
    </>
  );
};

// ---------- Một cảnh giải phẫu ----------
export const Anatomy: React.FC<{ sp: Spec }> = ({ sp }) => {
  const f = useF();
  const ps = sp.scale ?? PS;
  const GW = sp.panel.w * ps, GH = sp.panel.h * ps;
  const E = sp.bars * BAR;
  const tIso = sp.iso ?? BAR, tExp = tIso + 6, tLbl = sp.lbl ?? tIso + 2 * BEAT, tCol = E - 3 * BEAT, tShut = sp.shutAt ?? E - 1.5 * BEAT;
  const right = sp.side === 'right', dir = right ? -1 : 1;
  // mở ra từ notch, đóng lại vào notch (giống app thật)
  const open = Easing.bezier(0.3, 0, 0, 1)(interpolate(f, [0, 14], [0, 1], clamp));
  const shutE = Easing.bezier(0.7, 0, 0.2, 1)(interpolate(f, [tShut, tShut + 12], [0, 1], clamp));
  const shut = Math.max(1 - open, shutE);
  const turn = Easing.bezier(0.65, 0, 0.25, 1)(interpolate(f, [tIso, tIso + 20], [0, 1], clamp));
  const back = Easing.bezier(0.6, 0, 0.3, 1)(interpolate(f, [tCol + 4, tCol + 18], [0, 1], clamp));
  const r = turn * (1 - back);
  const drift = interpolate(f, [tIso + 20, tCol], [0, 1], clamp);
  const ax = (50 - 4 * drift) * r, az = dir * (24 - 5 * drift) * r;
  const gx = W / 2 + ((sp.gx ?? (right ? 835 : 1085)) - W / 2) * r, gy = GH / 2 + ((sp.gy ?? 610) - GH / 2) * r;
  const sx = 1 + (NW / GW - 1) * shut, sy = 1 + (NH / GH - 1) * shut;
  const n = sp.layers.length;
  const zMax = Math.max(1, ...sp.layers.map((L) => L.z)), L0 = (i: number) => sp.layers[i].z;
  // o: lớp bay ra (tháp: lần lượt rơi xuống từng nửa phách), c: lớp sập lại
  const oc = (i: number) => ({
    o: sp.tower ? spring({ frame: f - tExp - i * (BEAT / 3), fps, config: { damping: 15, stiffness: 140 } })
      : spring({ frame: f - tExp - (1 - L0(i) / zMax) * 8, fps, config: { damping: 13, stiffness: 120 } }),
    // lớp thấp sập trước, lớp cao sập sau: không lớp nào tạm nằm trên lớp vốn cao hơn nó
    c: Math.min(1, spring({ frame: f - tCol - (L0(i) / zMax) * 6, fps, config: { damping: 18, stiffness: 180 } })),
  });
  const ex = (i: number) => { const { o, c } = oc(i); return Math.max(0, o * (1 - c)); };
  const zAt = (L: Layer, i: number) => { const { o, c } = oc(i); return sp.tower ? (L.z + (1 - o) * 520) * (1 - c) : L.z * ex(i); };
  const exAll = spring({ frame: f - tExp, fps, config: { damping: 13, stiffness: 120 } }) * (1 - back);
  const content = interpolate(f, [7, 15], [0, 1], clamp) * Math.max(0, 1 - shutE / 0.35);
  const gone = interpolate(f, [tCol - 4, tCol + 6], [0, 1], clamp);
  const hdr = soft(interpolate(f, [tIso + 6, tIso + 18], [0, 1], clamp)) * (1 - gone);
  const real = Math.max(1 - interpolate(f, [0, 5], [0, 1], clamp), soft(interpolate(f, [tShut + 11, tShut + 17], [0, 1], clamp)));
  const flat = shut > 0;
  const radT = 14 * r * (1 - shut), radB = (s: number) => 36 + (NR / s - 36) * shut;
  const labelled = sp.layers.map((L, i) => ({ L, i })).filter((x) => x.L.label);
  return (
    <AbsoluteFill>
      {sp.head && <Header t={sp.head} k={hdr} />}
      {/* bóng dưới sàn */}
      <div style={{ position: 'absolute', left: gx - GW * 0.5, top: gy + 120 * r, width: GW, height: 90, borderRadius: '50%', background: 'rgba(20,14,40,.28)', filter: 'blur(40px)', opacity: r * 0.9 }} />
      <AbsoluteFill style={{ perspective: P, perspectiveOrigin: `${W / 2}px ${H / 2}px` }}>
        <div style={{ position: 'absolute', left: gx - GW / 2, top: flat ? 0 : gy - GH / 2, width: GW, height: GH, transformStyle: 'preserve-3d', transformOrigin: flat ? '50% 0' : '50% 50%',
          transform: flat ? `scale(${sx}, ${sy})` : `rotateX(${ax}deg) rotateZ(${az}deg)` }}>
          {!sp.plain && r < 0.99 && [0, 1].map((side) => {
            const e = PANEL_EAR * ps + (EAR - PANEL_EAR * ps) * shut, ew = e / sx, eh = e / sy;
            return <div key={side} style={{ position: 'absolute', top: 0, [side ? 'right' : 'left']: -ew, width: ew, height: eh, opacity: 1 - r,
              background: `radial-gradient(${ew}px ${eh}px at ${side ? '100%' : '0'} 100%, transparent 99%, #000 100%)` }} />;
          })}
          {!sp.plain && <div style={{ position: 'absolute', inset: 0, background: '#000',
            borderRadius: `${radT}px ${radT}px ${radB(sx)}px ${radB(sx)}px / ${radT}px ${radT}px ${radB(sy)}px ${radB(sy)}px`,
            boxShadow: `0 ${30 * (1 - r)}px ${60 * (1 - r)}px rgba(20,14,40,${0.25 * (1 - shut)}), inset 0 0 0 1.5px rgba(255,255,255,${0.10 * exAll})` }} />}
          {sp.plain && shut > 0.6 && <div style={{ position: 'absolute', inset: 0, background: '#000', opacity: (shut - 0.6) / 0.4, borderRadius: `0 0 ${NR / sx}px ${NR / sx}px / 0 0 ${NR / sy}px ${NR / sy}px` }} />}
          {content > 0 && sp.layers.map((L, i) => {
            const e = ex(i);
            const op = content * (L.late ? Math.min(1, e * 4) : 1) * (sp.tower ? Math.min(1, oc(i).o * 2.5) : 1);
            if (op <= 0.001) return null;
            const z = zAt(L, i);
            return (
              <div key={i} style={{ position: 'absolute', inset: 0, transformStyle: 'preserve-3d', transform: `translateZ(${1 + i * 0.5 + z}px)`, opacity: op }}>
                <div style={{ position: 'absolute', inset: 0, filter: e > 0.02 ? `drop-shadow(0 ${18 * e}px ${26 * e}px rgba(20,14,40,.35))` : undefined }}>
                  <Cut L={L} sp={sp} ps={ps} />
                </div>
              </div>
            );
          })}
        </div>
      </AbsoluteFill>
      {/* đường dóng nét đứt từ góc mỗi lớp xuống đế */}
      {!sp.tower && r > 0.01 && (
        <svg width={W} height={HV} style={{ position: 'absolute', left: 0, top: 0, opacity: (1 - gone) * Math.min(1, exAll * 1.5) }}>
          {sp.layers.map((L, i) => {
            const b = layerBox(L, sp, ps);
            return [b.x, b.x + b.w].map((x, j) => {
              const u = x - GW / 2, v = b.y + b.h - GH / 2;
              const a = project(u, v, L.z * ex(i), ax, az, gx, gy), c = project(u, v, 0, ax, az, gx, gy);
              return <line key={`${i}${j}`} x1={a.x} y1={a.y} x2={c.x} y2={c.y} stroke={VIOLET} strokeOpacity={0.8} strokeWidth={2} strokeDasharray="6 7" />;
            });
          })}
        </svg>
      )}
      {r > 0.01 && labelled.map(({ L, i }, j) => {
        const b = layerBox(L, sp, ps);
        const a = project((right && !sp.vert ? b.x + b.w : b.x) - GW / 2, b.y + b.h / 2 - GH / 2, zAt(L, i), ax, az, gx, gy);
        return <Tag key={i} L={L.label!} a={a} i={j} count={labelled.length} side={sp.side} at={tLbl + j * BEAT} gone={gone} vert={sp.vert} />;
      })}
      {sp.title && !sp.tower && <Pair a={sp.title[0]} b={sp.title[1]} at={8} outAt={tIso - 8} top={sp.vert ? 640 : GH + (H - GH) / 2 - 110} />}
      {sp.title && sp.tower && <Pair a={sp.title[0]} b={sp.title[1]} at={tExp + 8} outAt={tCol} top={880} size={62} />}
      {real > 0 && <ClosedNotch k={real} />}
    </AbsoluteFill>
  );
};

// ---------- Cảnh ----------
export const FULL: Crop = { x: 1112, y: 0, w: 1184, h: 380 };
const TABS: Crop = { x: 1140, y: 8, w: 1130, h: 58 };
const E3 = 3 * BAR, E4 = 4 * BAR;
const X3 = BAR + 6;   // lúc tách lớp

export const PERM: Spec = {
  bars: 4, panel: FULL, side: 'right', head: '01 DUYỆT QUYỀN CLAUDE CODE', title: [tr('Claude Code xin quyền?', 'Claude Code wants permission?'), tr('Duyệt ngay trên notch.', 'Approve it from the notch.')],
  segs: [{ at: 0, src: 38.7, rate: 0 }, { at: 2 * BAR, src: 38.7, rate: 0.5 }, { at: 2 * BAR + ((39.32 - 38.7) / 0.5) * 30, src: 39.32, rate: 0 }],
  clicks: [{ at: 2 * BAR + 27, x: 2200, y: 333 }],
  layers: [
    { c: TABS, z: 430, label: { n: '01', t: 'Các tab', sub: 'Nhạc, khay tệp, gương, máy' } },
    { c: { x: 1145, y: 74, w: 1120, h: 86 }, z: 310, label: { n: '02', t: tr('Ai đang hỏi', 'Who is asking'), sub: tr('Dự án, phiên và app Claude', 'Project, session and Claude app') } },
    { c: { x: 1148, y: 162, w: 1114, h: 138 }, z: 190, label: { n: '03', t: tr('Lệnh sắp chạy', 'What will run'), sub: tr('Đọc rõ trước khi cho phép', 'Read it before you allow it') } },
    { c: { x: 1145, y: 302, w: 1120, h: 64 }, z: 64, label: { n: '04', t: tr('Một chạm để duyệt', 'One tap to approve'), sub: tr('Deny, Always allow hoặc Allow', 'Deny, Always allow or Allow') } },
  ],
};
const ASK_S = 47.11, ASK_CLICK = 3 * BAR - 3 * BEAT - 3;
const ASK: Spec = {
  bars: 3, panel: { x: 1112, y: 0, w: 1184, h: 516 }, scale: 0.84, gy: 660, side: 'left', head: '02 CÂU HỎI CỦA CLAUDE', title: ['Claude hỏi,', 'bạn chọn ngay trên notch.'],
  segs: [{ at: 0, src: ASK_S, rate: 0 }, { at: X3, src: ASK_S, rate: 0.5 }, { at: X3 + (48.12 - ASK_S) * 60, src: 48.12, rate: 0 }],
  clicks: [{ at: ASK_CLICK, x: 1752, y: 380 }],
  layers: [
    { c: TABS, z: 470 },
    { c: { x: 1145, y: 76, w: 1120, h: 94 }, z: 370, label: { n: '01', t: 'Claude đang hỏi', sub: 'Dự án, phiên và câu hỏi' } },
    { c: { x: 1153, y: 178, w: 545, h: 99 }, z: 280, label: { n: '02', t: 'Các lựa chọn', sub: 'Claude gợi ý sẵn, bạn bấm một cái' } },
    { c: { x: 1710, y: 178, w: 546, h: 99 }, z: 240 },
    { c: { x: 1153, y: 290, w: 545, h: 99 }, z: 180 },
    { c: { x: 1710, y: 290, w: 546, h: 99 }, z: 140 },
    { c: { x: 1145, y: 432, w: 1120, h: 66 }, z: 60, label: { n: '03', t: 'Hoặc tự trả lời', sub: 'Mở Claude hay gõ câu khác' } },
  ],
};
const USAGE: Spec = {
  bars: 3, panel: FULL, side: 'right', head: '03 HẠN MỨC AI', title: ['Hạn mức Claude và Codex,', 'liếc là thấy.'],
  segs: [{ at: 0, src: 15.6, rate: 0 }],
  layers: [
    { c: TABS, z: 400 },
    { c: { x: 1150, y: 85, w: 545, h: 222 }, z: 290, label: { n: '01', t: 'Claude', sub: 'Mức dùng 5 giờ và 7 ngày' } },
    { c: { x: 1735, y: 85, w: 535, h: 222 }, z: 200, label: { n: '02', t: 'Codex', sub: 'Đọc từ phiên trên máy' } },
    { c: { x: 1545, y: 318, w: 340, h: 50 }, z: 80, label: { n: '03', t: 'Ba góc nhìn', sub: 'Hạn mức, token và chi phí' } },
  ],
};
const VITALS: Spec = {
  bars: 3, panel: FULL, side: 'left', head: '04 SỨC KHOẺ CỦA MÁY', title: ['CPU, RAM, pin,', 'cả máy Mac trong một bảng.'],
  segs: [{ at: 0, src: 139.3, rate: 0 }, { at: X3, src: 139.3, rate: 1 }, { at: X3 + (141.6 - 139.3) * 30, src: 141.6, rate: 0 }],
  layers: [
    { c: TABS, z: 420 },
    { c: { x: 1170, y: 95, w: 340, h: 115 }, z: 330, label: { n: '01', t: 'CPU, bộ nhớ, pin', sub: 'Số liệu chạy theo thời gian thực' } },
    { c: { x: 1535, y: 95, w: 340, h: 115 }, z: 300 },
    { c: { x: 1898, y: 95, w: 365, h: 115 }, z: 270 },
    { c: { x: 1170, y: 230, w: 340, h: 115 }, z: 180, label: { n: '02', t: 'Mạng, ổ đĩa, nhiệt độ', sub: 'Không cần mở Activity Monitor' } },
    { c: { x: 1535, y: 230, w: 340, h: 115 }, z: 150 },
    { c: { x: 1898, y: 230, w: 365, h: 115 }, z: 120 },
  ],
};
const DEPLOY: Spec = {
  bars: 3, panel: { x: 1312, y: 0, w: 784, h: 213 }, scale: 1.35, side: 'right', head: '05 THÔNG BÁO TỪ SCRIPT', title: ['Script chạy tới đâu,', 'notch báo tới đó.'],
  segs: [{ at: 0, src: 92.0, rate: 0 }, { at: X3, src: 92.0, rate: 1 }],
  layers: [
    { c: { x: 1333, y: 88, w: 90, h: 90 }, z: 300, r: 45, label: { n: '01', t: 'roost push', sub: 'Gửi từ script, CI hay terminal' } },
    { c: { x: 1440, y: 80, w: 640, h: 82 }, z: 200, label: { n: '02', t: 'Trạng thái', sub: 'Cập nhật tại chỗ theo --id' } },
    { c: { x: 1440, y: 164, w: 612, h: 26 }, z: 100, r: 13, label: { n: '03', t: 'Tiến độ', sub: 'Chạy tới 100% rồi tự thu gọn' } },
  ],
};
const TRAY: Spec = {
  bars: 3, panel: FULL, side: 'left', head: '06 KHAY TỆP', title: ['Kéo tệp vào notch,', 'lấy ra lúc cần.'], masks: M.tray,
  segs: [{ at: 0, src: 169.6, rate: 0 }],
  layers: [
    { c: TABS, z: 400 },
    { c: { x: 1150, y: 82, w: 300, h: 42 }, z: 310, r: 21, label: { n: '01', t: 'Lọc nhanh', sub: 'Tất cả, media hoặc tài liệu' } },
    { c: { x: 1150, y: 145, w: 390, h: 180 }, z: 210, label: { n: '02', t: 'Tệp bạn thả vào', sub: 'Kéo ra lại bất cứ app nào' } },
    { c: { x: 2098, y: 80, w: 166, h: 276 }, z: 110, r: 30, label: { n: '03', t: 'Ô thả tệp', sub: 'Kéo từ Finder lên notch' } },
  ],
};
const MUSIC: Spec = {
  bars: 4, panel: FULL, side: 'left', head: '07 NHẠC VÀ LỊCH', title: ['Bài đang nghe,', 'lời bài hát, hẹn giờ tắt.'],
  segs: [{ at: 0, src: 190.0, rate: 0 }, { at: X3, src: 190.0, rate: 0.5 }, { at: X3 + (191.0 - 190.0) * 60, src: 191.0, rate: 0 }],
  layers: [
    { c: TABS, z: 470 },
    { c: { x: 1150, y: 108, w: 224, h: 222 }, z: 150, r: 24, label: { n: '01', t: 'Ảnh bìa và nguồn', sub: 'Spotify, Apple Music, YouTube' } },
    { c: { x: 1396, y: 98, w: 236, h: 96 }, z: 260 },
    { c: { x: 1660, y: 102, w: 120, h: 56 }, z: 380, r: 28, label: { n: '02', t: 'Lời bài hát, hẹn giờ tắt', sub: 'Hai nút ngay cạnh tên bài' } },
    { c: { x: 1396, y: 200, w: 388, h: 126 }, z: 210 },
    { c: { x: 1840, y: 70, w: 432, h: 192 }, z: 320, label: { n: '03', t: 'Lịch hôm nay', sub: 'Sự kiện tiếp theo trong ngày' } },
  ],
};
const THEME_R = '0 0 34px 34px';
const THEMES: Spec = {
  bars: 4, panel: { x: 1111, y: 0, w: 1190, h: 388 }, scale: 0.86, gy: 650, side: 'right', head: '08 GIAO DIỆN', title: ['Một notch,', 'bốn giao diện.'],
  segs: [{ at: 0, src: 190.8, rate: 0 }],
  layers: [
    { c: { x: 1112, y: 0, w: 1184, h: 380 }, z: 0, r: THEME_R, segs: [{ at: 0, src: 190.8, rate: 0 }], label: { n: '01', t: 'Mặc định', sub: 'Gọn, tối, đúng chất macOS' } },
    { c: { x: 1111, y: 0, w: 1190, h: 385 }, z: 150, r: THEME_R, late: true, segs: [{ at: 0, src: 195.05, rate: 0 }], label: { n: '02', t: 'Pixel 8-bit', sub: 'Chữ điểm ảnh, màu máy chơi game' } },
    { c: { x: 1116, y: 0, w: 1176, h: 388 }, z: 300, r: THEME_R, late: true, segs: [{ at: 0, src: 199.75, rate: 0 }], label: { n: '03', t: 'Cassette', sub: 'Băng cát-sét và lịch giấy' } },
    { c: { x: 1115, y: 0, w: 1180, h: 380 }, z: 450, r: THEME_R, late: true, segs: [{ at: 0, src: 202.82, rate: 0 }], label: { n: '04', t: 'Béret', sub: 'Ấm áp, chút Paris' } },
  ],
};
const PG = 50;
export const PETS: Spec = {
  bars: 3, plain: true, panel: { x: 0, y: 0, w: 3 * 440 + 2 * PG, h: 480 }, scale: 0.78, gx: 800, side: 'right', head: '09 MÈO TRÊN BÀN PHÍM', title: ['Chú mèo trên bàn phím', 'theo nhịp Claude Code.'],
  segs: [{ at: 0, src: 39.6, rate: 0.5 }],
  layers: [
    { c: PET_CROP, pos: [0, 40], z: 260, r: 32, segs: [{ at: 0, src: 39.6, rate: 0.5 }], label: { n: '01', t: 'Đang nghĩ', sub: 'Đeo kính khi Claude Code chạy' } },
    { c: PET_CROP, pos: [440 + PG, 40], z: 180, r: 32, segs: [{ at: 0, src: 37.0, rate: 0.5 }], label: { n: '02', t: 'Cần bạn', sub: 'Vẫy tay khi chờ duyệt quyền' } },
    { c: PET_CROP, pos: [2 * (440 + PG), 40], z: 100, r: 32, segs: [{ at: 0, src: 43.4, rate: 0.5 }], label: { n: '03', t: 'Xong việc', sub: 'Ăn mừng khi lượt kết thúc' } },
  ],
};
export const TR = '0 0 30px 30px';
export const fr = (src: number): Seg[] => [{ at: 0, src, rate: 0 }];
export const TOWER: Spec = {
  bars: 2, tower: true, iso: 14, panel: { x: 1112, y: 0, w: 1184, h: 516 }, scale: 0.56, gx: 960, gy: 610, side: 'right', title: ['Tất cả,', 'gọn trong một notch.'],
  shutAt: 2 * BAR - 12, segs: fr(38.5),
  layers: [
    { c: FULL, z: 0, r: TR, segs: fr(38.5) },
    { c: { x: 1112, y: 0, w: 1184, h: 516 }, z: 84, r: TR, segs: fr(45.0) },
    { c: FULL, z: 168, r: TR, segs: fr(15.6) },
    { c: FULL, z: 252, r: TR, segs: fr(140.8) },
    { c: FULL, z: 336, r: TR, segs: fr(169.6), masks: M.tray },
    { c: FULL, z: 420, r: TR, segs: fr(190.8) },
    { c: { x: 1116, y: 0, w: 1176, h: 388 }, z: 504, r: TR, segs: fr(199.75) },
    { c: { x: 1115, y: 0, w: 1180, h: 380 }, z: 588, r: TR, segs: fr(202.82) },
  ],
};

// ---------- Mở đầu: icon app thật xoáy vào notch ----------
const RING: [number, number][] = [[180, 300], [420, 190], [640, 360], [860, 250], [1060, 380], [1280, 220], [1500, 340], [1740, 230], [300, 520], [760, 540], [1160, 540], [1620, 520]];
export const Intro: React.FC<{ cap?: React.ReactNode }> = ({ cap }) => {
  const f = useF() / (BAR / 60);
  const nx = 960, ny = 40;
  let gulp = 0;
  const items = ICONS.map((icon, i) => {
    // khung dọc: dàn icon hẹp lại theo ngang, giãn theo dọc (từ dưới notch tới trên dải chữ)
    const [px, py] = V ? [960 + (RING[i][0] - 960) * 0.62, 250 + (RING[i][1] - 190) * 2.4] : RING[i];
    const depth = 0.85 + seed(i, 4) * 0.3;
    const hx = px + Math.sin(f / 30 + i) * 16, hy = py + Math.cos(f / 25 + i * 2) * 12;
    const enter = out(interpolate(f, [i * 1.5, i * 1.5 + 22], [0, 1], clamp));
    const s0 = 62 + i * 3.2;
    const p = Easing.in(Easing.cubic)(interpolate(f, [s0, s0 + 22], [0, 1], clamp));
    gulp += Math.sin(Math.PI * interpolate(p, [0.85, 1], [0, 1], clamp));
    const dx = hx - nx, dy = hy - ny;
    const rr = Math.hypot(dx, dy) * (1 - p), ph = Math.atan2(dy, dx) + p * 0.7 * (i % 2 ? 1 : -1);
    const x = lerp(nx + dx * 1.2, nx + Math.cos(ph) * rr, enter), y = lerp(ny + dy * 1.2, ny + Math.sin(ph) * rr, enter);
    const op = enter * (1 - interpolate(p, [0.8, 1], [0, 1], clamp));
    return { icon, x, y, op, sc: depth * lerp(0.6, 1, enter) * (1 - 0.85 * p), rot: Math.sin(f / 22 + i) * 4 + (i % 2 ? 1 : -1) * p * 70, i };
  });
  return (
    <AbsoluteFill>
      {cap ?? <Pair a="Notch trên MacBook," b="đừng để trống." at={6} top={650} size={92} />}
      {items.map((it) => it.op > 0.01 && (
        <div key={it.i} style={{ position: 'absolute', left: 0, top: 0, width: T, height: T, opacity: it.op, transform: `translate(${it.x - T / 2}px, ${it.y - T / 2}px) rotate(${it.rot}deg) scale(${it.sc})` }}>{it.icon}</div>
      ))}
      <div style={{ position: 'absolute', inset: 0, transformOrigin: '960px 0', transform: `scale(${1 + 0.035 * gulp})` }}><ClosedNotch k={1} /></div>
    </AbsoluteFill>
  );
};

// ---------- Kết: biểu tượng Roost rơi ra từ notch ----------
export const Outro: React.FC = () => {
  const f = useF();
  const drop = spring({ frame: f - 2, fps, config: { damping: 14, stiffness: 110 } });
  const url = 'getroost.site';
  const typed = Math.floor(interpolate(f, [BEAT * 4, BEAT * 4 + 16], [0, url.length], clamp));
  const caret = f >= BEAT * 4 - 4 && Math.floor(f / 8) % 2 === 0;
  const free = soft(interpolate(f, [BEAT * 5, BEAT * 5 + 14], [0, 1], clamp));
  const pulse = Math.sin(Math.PI * interpolate(f, [0, 10], [0, 1], clamp));
  return (
    <AbsoluteFill>
      <Img src={staticFile('icon.png')} style={{ position: 'absolute', left: 960 - 80, top: lerp(-40, 190, drop), width: 160, height: 160, opacity: Math.min(1, drop * 3),
        transform: `scale(${lerp(0.3, 1, drop)})`, filter: 'drop-shadow(0 24px 40px rgba(20,14,40,.25))' }} />
      <div style={{ position: 'absolute', left: 0, right: 0, top: 380, display: 'flex', justifyContent: 'center', ...base(230, 750), letterSpacing: '-0.05em' }}>
        <Slot w="Roost" at={BEAT} color={C.ink} />
      </div>
      <div style={{ position: 'absolute', left: 0, right: 0, top: 660, display: 'flex', justifyContent: 'center', gap: '0.24em', ...base(54, 650) }}>
        {'Notch MacBook, dùng cho đáng.'.split(' ').map((w, i) => <Slot key={i} w={w} at={BEAT * 2.5 + i * 1.6} color={VIOLET} />)}
      </div>
      <div style={{ position: 'absolute', left: 0, right: 0, top: 770, textAlign: 'center', font: `600 40px ${MONO}`, color: C.ink }}>
        {url.slice(0, typed)}<span style={{ opacity: caret ? 1 : 0, color: '#9a9aa0' }}>▍</span>
      </div>
      <div style={{ position: 'absolute', left: 0, right: 0, top: 840, textAlign: 'center', ...base(30, 500), color: '#6e6e73', opacity: free }}>Miễn phí, mã nguồn mở</div>
      <div style={{ position: 'absolute', inset: 0, transformOrigin: '960px 0', transform: `scale(${1 + 0.08 * pulse})` }}><ClosedNotch k={1} /></div>
    </AbsoluteFill>
  );
};

// ---------- Ghép ----------
type Part = { bars: number; el: React.ReactNode };
const PARTS: Part[] = [
  { bars: 2, el: <Intro /> },
  ...[PERM, ASK, USAGE, VITALS, DEPLOY, TRAY, MUSIC, THEMES, PETS, TOWER].map((sp) => ({ bars: sp.bars, el: <Anatomy sp={sp} /> })),
  { bars: 4, el: <Outro /> },
];
const STARTS = PARTS.reduce<number[]>((a, p, i) => [...a, i ? a[i - 1] + PARTS[i - 1].bars * BAR : 0], []);
export const ANATOMY_DURATION = STARTS[STARTS.length - 1] + PARTS[PARTS.length - 1].bars * BAR;
export const ANATOMY_STARTS = STARTS;

export const AnatomyFilm: React.FC = () => (
  <AbsoluteFill style={{ fontFamily: FONT, background: '#eef0f3', overflow: 'hidden' }}>
    <Audio src={staticFile('anatomy-music.m4a')} />
    <Audio src={staticFile('anatomy-sfx.m4a')} volume={0.7} />
    <AbsoluteFill style={{ backgroundImage: 'radial-gradient(rgba(29,29,31,.10) 1.4px, transparent 1.6px)', backgroundSize: '36px 36px', backgroundPosition: '18px 18px' }} />
    {PARTS.map((p, i) => <Sequence key={i} from={q(STARTS[i])} durationInFrames={q(p.bars * BAR)}>{p.el}</Sequence>)}
  </AbsoluteFill>
);

export const AnatomyCompositions = () => (
  <Composition id="Anatomy169" component={AnatomyFilm} durationInFrames={q(ANATOMY_DURATION)} fps={60} width={W} height={H} />
);
void E3; void E4;
