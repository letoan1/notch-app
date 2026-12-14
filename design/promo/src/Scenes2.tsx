import React from 'react';
import { HV, V, vv } from './layout';
import { EN, T } from './lang';
import { AbsoluteFill, Easing, Img, interpolate, spring, staticFile, useCurrentFrame } from 'remotion';
import { BEAT, C, Crop, SH, SW, clamp, lerp, seed, useF } from './GuideCut';
import { MONO, VIOLET, base, notchPath } from './Exploded';
import { FULL, Seg } from './Anatomy';
import { CropView } from './Gate';
import { M, Mask, MaskView } from './Real';
import { N, Notch, Panel, Thrown, gulp, k01, openK } from './Versus';
import { Cap, Pill } from './Kinetic';
import { CAT_PATH, CAT_RECT, CAT_TYPE } from './catPath';
import { TILE, TILE_R, TILE_SHADOW, WCELLS } from './word';

// Các cảnh mới của bản ra mắt thứ hai: nhạc (thẻ bước ra khỏi notch), TeamLink, hạn mức, mèo (engine thật),
// mở khoá bằng khuôn mặt, tính năng đổ ra từ notch, và bức tường bảng thật (đoạn tổng kết).

const H = 1080, PS = 1160 / 1184, NZ = 1.1, CX = 960, HIT = 12, fps = 30;
const fr = (src: number): Seg[] => [{ at: 0, src, rate: 0 }];
export const NotchArt: React.FC<{ k?: number; g?: number }> = ({ k = 1, g = 0 }) =>
  k <= 0 ? null : <div style={{ position: 'absolute', inset: 0, opacity: k }}><Notch cx={CX} z={NZ} art={1} g={g} /></div>;
const inPanel = (x: number, y: number) => [CX - 580 + (x - 1112) * PS, y * PS];
const home = (x: number, y: number, p: number) => ({ x: lerp(x, CX, p), y: lerp(y, 50, p), s: 1 - 0.9 * p, op: 1 - interpolate(p, [0.8, 1], [0, 1], clamp) });
const kk = (f: number, a: number, d: number) => k01((f - a) / d);

// ---------- Nhạc: notch mở đúng drop, rồi cả thẻ bước ra giữa khung, đung đưa nhẹ, phóng to mà không bị cắt ----------
export const MusicScene2: React.FC = () => {
  const f = useF(), E = 6 * BEAT, t1 = BEAT;
  const k = openK(f, 0, E - 10);
  const lift = f < t1 ? 0 : spring({ frame: f - t1, fps, config: { damping: 18, stiffness: 70 } });
  const back = Easing.inOut(Easing.cubic)(kk(f, E - 26, 14));
  const p = lift * (1 - back);
  const segs: Seg[] = [{ at: 0, src: 190.0, rate: 0 }, { at: 10, src: 190.0, rate: 0.5 }, { at: 79, src: 191.15, rate: 0 }];
  const sc = lerp(1, vv(1.14, 1.08), p), w = FULL.w * PS * sc, top = lerp(0, vv(200, 520), p), r = lerp(0, 36, k01(p * 3));
  const swing = 15 * Math.sin(Math.PI * k01(p));
  return (
    <AbsoluteFill>
      <NotchArt k={p > 0.001 ? 1 : k01(1 - k * 4)} />
      {p <= 0.001 ? <Panel cx={CX} z={PS} nz={NZ} c={FULL} segs={segs} k={k} /> : (
        <div style={{ position: 'absolute', left: CX - w / 2, top, transformOrigin: '50% 0', transform: `perspective(1800px) rotateX(${swing}deg)`,
          filter: `drop-shadow(0 ${30 * p}px ${50 * p}px rgba(20,14,40,${0.28 * p}))` }}>
          <CropView c={FULL} segs={segs} s={PS * sc} r={`${r}px ${r}px ${36 * sc}px ${36 * sc}px`} />
        </div>
      )}
      <Cap kind="marker" a={T("Bài đang nghe,", "What's playing,")} b={T("ngay trên đầu.", "right up top.")} at={t1 + 6} outAt={E - 16} top={756} vTop={1040} size={76} />
    </AbsoluteFill>
  );
};

// ---------- TeamLink: tin nhắn bay vào notch, notch mở ra khung chat của cả team (tên và tin là nội dung mẫu) ----------
export const TEAM_C: Crop = { x: 1112, y: 0, w: 1186, h: 518 };
type Msg = { who: string; time: string; t: string; me?: boolean };
const MSGS: Msg[] = [
  { who: T('Minh', 'Alex'), time: '2:38 PM', t: T('Ai rảnh review PR giúp mình với', 'Anyone free to review my PR?') },
  { who: T('Huy', 'Sam'), time: '2:39 PM', t: T('Để mình xem', 'On it') },
  { who: T('Huy', 'Sam'), time: '2:40 PM', t: T('Ổn rồi nha, approve rồi', 'Looks good, approved') },
  { who: T('Lan', 'Mia'), time: '2:42 PM', t: T('Build xong rồi nè, test qua hết', 'Build is green, all tests pass') },
  { who: 'You', time: '2:42 PM', t: T('Ok, merge thôi', 'Ok, merging'), me: true },
];
const MEMBERS = [{ n: T('Minh', 'Alex'), on: true }, { n: T('Lan', 'Mia'), on: true }, { n: T('Huy', 'Sam'), on: true }, { n: T('Mai', 'Jo'), on: false }];
const SF = (w: number, s: number) => `${w} ${s}px/1.15 RoostSF, system-ui, sans-serif`;
// che tên tổ chức, tên thành viên, tin nhắn thật; vẽ nội dung mẫu đúng cỡ chữ và màu của bảng
export const TeamChat: React.FC<{ n: number; slide: number; typed: string; caret: boolean }> = ({ n, slide, typed, caret }) => (
  <>
    <div style={{ position: 'absolute', left: 1140, top: 70, width: 232, height: 36, background: '#000' }} />
    <div style={{ position: 'absolute', left: 1145, top: 82, width: 11, height: 11, borderRadius: 6, background: '#44d15a' }} />
    <div style={{ position: 'absolute', left: 1165, top: 74, font: SF(600, 21), color: '#949494' }}>roost-team</div>
    <div style={{ position: 'absolute', left: 1150, top: 166, width: 236, height: 212, background: '#000' }} />
    {MEMBERS.map((m, i) => {
      const y = [189, 244, 298, 352][i];
      return (
        <React.Fragment key={i}>
          <div style={{ position: 'absolute', left: 1154, top: y - 18, width: 36, height: 36, borderRadius: 18, background: '#212121', display: 'flex', alignItems: 'center', justifyContent: 'center', font: SF(600, 17), color: m.on ? '#e1e1e1' : '#8a8a8a' }}>{m.n[0]}</div>
          <div style={{ position: 'absolute', left: 1202, top: y - 5, width: 10, height: 10, borderRadius: 5, background: m.on ? '#28c94b' : '#5a5a5a' }} />
          <div style={{ position: 'absolute', left: 1218, top: y - 13, font: SF(400, 21), color: m.on ? '#b2b2b2' : '#656565' }}>{m.n}</div>
        </React.Fragment>
      );
    })}
    <div style={{ position: 'absolute', left: 1398, top: 70, width: 834, height: 364, background: '#000' }} />
    <div style={{ position: 'absolute', left: 1407, top: 74, width: 820, height: 356, overflow: 'hidden' }}>
      <div style={{ position: 'absolute', left: 0, right: 0, bottom: 4, transform: `translateY(${(1 - slide) * 82}px)` }}>
        {MSGS.slice(0, n).map((m, i) => (
          <div key={i} style={{ height: 82, position: 'relative', opacity: i === n - 1 ? k01(slide * 2) : 1 }}>
            <div style={{ position: 'absolute', left: 2, top: 10, display: 'flex', gap: 14, alignItems: 'baseline' }}>
              <span style={{ font: SF(600, 19), color: '#9d9d9d' }}>{m.who}</span>
              <span style={{ font: SF(400, 18), color: '#5f5f5f' }}>{m.time}</span>
              {m.me && <span style={{ font: SF(500, 17), color: '#8e8e93' }}>Seen</span>}
            </div>
            <div style={{ position: 'absolute', left: 2, top: 44, font: SF(400, 22), color: '#f2f2f2' }}>{m.t}</div>
          </div>
        ))}
      </div>
    </div>
    {typed !== '' && (
      <div style={{ position: 'absolute', left: 1462, top: 448, width: 700, height: 38, background: '#171717', display: 'flex', alignItems: 'center' }}>
        <span style={{ font: SF(400, 22), color: '#f2f2f2', marginLeft: 6 }}>{typed}</span>
        <span style={{ width: 3, height: 26, background: '#28c94b', marginLeft: 2, opacity: caret ? 1 : 0 }} />
      </div>
    )}
  </>
);
const Bubble: React.FC = () => (
  <div style={{ display: 'flex', alignItems: 'center', gap: 16, background: '#fff', borderRadius: 40, padding: '16px 30px 16px 16px', boxShadow: '0 20px 44px rgba(20,14,40,.18)' }}>
    <div style={{ width: 52, height: 52, borderRadius: 26, background: VIOLET, color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', ...base(26, 700) }}>{T('L', 'M')}</div>
    <div style={{ ...base(32, 650), color: C.ink }}>{T('Build xong rồi nè', 'Build is green')}</div>
  </div>
);
export const TeamScene: React.FC = () => {
  const f = useF(), E = 6 * BEAT, hit = BEAT, TZ = vv(1.0, 1.05);
  const k = openK(f, hit + 3, E - 12);
  const tNew = 2 * BEAT, t0 = BEAT * 2.7, t1 = BEAT * 3.75, tSend = 4 * BEAT;
  const reply = MSGS[4].t;
  const typed = f >= t0 && f < tSend ? reply.slice(0, Math.max(1, Math.round(interpolate(f, [t0, t1], [1, reply.length], clamp)))) : '';
  const n = f >= tSend ? 5 : f >= tNew ? 4 : 3;
  const slide = n === 3 ? 1 : spring({ frame: f - (n === 5 ? tSend : tNew), fps, config: { damping: 16, stiffness: 150 } });
  const chip = kk(f, BEAT * 3, 8);
  return (
    <AbsoluteFill>
      <Thrown cx={CX} x0={vv(1500, 1250)} y0={vv(560, 900)} z={NZ} at={0} throwAt={hit - HIT} eaten><Bubble /></Thrown>
      <Panel cx={CX} z={TZ} nz={NZ} c={TEAM_C} segs={fr(28.3)} k={k}>
        <TeamChat n={n} slide={slide} typed={typed} caret={Math.floor(f / 5) % 2 === 0} />
      </Panel>
      <NotchArt k={k01(1 - k * 4)} g={gulp(f, hit)} />
      <Cap kind="wipe" a={T("Nhắn cả team,", "Message your team,")} b={T("ngay trên notch.", "right from the notch.")} at={hit + 10} outAt={E - 14} top={652} vTop={720} size={78} />
      <div style={{ position: 'absolute', left: 0, right: 0, top: vv(880, 960), display: 'flex', justifyContent: 'center', alignItems: 'center', gap: 12, opacity: chip * (1 - kk(f, E - 14, 6)), transform: `translateY(${(1 - chip) * 10}px)` }}>
        <Img src={staticFile('sym/lock.png')} style={{ height: 24, filter: 'invert(1) opacity(.55)' }} />
        <span style={{ font: `600 24px ${MONO}`, letterSpacing: '0.12em', color: '#7a7a80' }}>{T('MÃ HOÁ ĐẦU CUỐI', 'END-TO-END ENCRYPTED')}</span>
      </div>
    </AbsoluteFill>
  );
};

// ---------- Hạn mức: hai vòng lớn bay ra khỏi bảng, bảng thu lại, số chạy lên ----------
const RINGS = [
  { v: 56, t: 'Claude', sub: T('phiên 5 giờ, còn 2 giờ 38 phút', '5-hour session, 2h 38m left'), col: '#ff7a35', glow: 'rgba(255,122,53,.20)', from: inPanel(1235, 160), to: vv([610, 410], [960, 420]) },
  { v: 12, t: 'Codex', sub: T('7 ngày, còn 6 ngày 22 giờ', '7-day limit, 6d 22h left'), col: '#30c158', glow: 'rgba(52,199,89,.18)', from: inPanel(2215, 160), to: vv([1310, 410], [960, 930]) },
];
const BigRing: React.FC<{ v: number; col: string; e: number }> = ({ v, col, e }) => {
  const R = 160, L = 2 * Math.PI * R;
  return (
    <div style={{ position: 'relative', width: 380, height: 380 }}>
      <svg width={380} height={380} style={{ position: 'absolute', inset: 0, transform: 'rotate(-90deg)' }}>
        <circle cx={190} cy={190} r={R} fill="none" stroke="#e2e4e9" strokeWidth={30} />
        <circle cx={190} cy={190} r={R} fill="none" stroke={col} strokeWidth={30} strokeLinecap="round" strokeDasharray={L} strokeDashoffset={L * (1 - (v / 100) * e)} />
      </svg>
      <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', ...base(132, 780), letterSpacing: '-0.05em', fontVariantNumeric: 'tabular-nums', color: C.ink }}>
        {Math.round(v * e)}<span style={{ fontSize: 64, marginLeft: 4, marginTop: 30, color: '#8a8a90' }}>%</span>
      </div>
    </div>
  );
};
export const UsageScene2: React.FC = () => {
  const f = useF(), E = 6 * BEAT, t0 = BEAT, back = E - 22;
  const k = openK(f, 0, t0 + 4);
  return (
    <AbsoluteFill>
      <Panel cx={CX} z={PS} nz={NZ} c={FULL} segs={fr(15.6)} k={k} />
      {RINGS.map((r, i) => {
        const e = spring({ frame: f - t0 - i * 3, fps, config: { damping: 15, stiffness: 110 } });
        if (e <= 0.001) return null;
        const cnt = Easing.out(Easing.cubic)(kk(f, t0 + 6 + i * 3, 28));
        let x = lerp(r.from[0], r.to[0], e), y = lerp(r.from[1], r.to[1], e), s = lerp(0.2, 1, e), op = k01(e * 3);
        const p = Easing.in(Easing.cubic)(kk(f, back + i * 2, 10));
        if (p > 0) { const h2 = home(x, y, p); x = h2.x; y = h2.y; s *= h2.s; op *= h2.op; }
        return (
          <div key={i} style={{ position: 'absolute', left: x, top: y, opacity: op, transform: `translate(-50%, -190px) scale(${s})`, transformOrigin: '50% 190px', display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
            <div style={{ position: 'absolute', left: -150, top: -130, width: 680, height: 640, background: `radial-gradient(closest-side, ${r.glow}, transparent)` }} />
            <BigRing v={r.v} col={r.col} e={cnt} />
            <div style={{ ...base(50, 760), color: C.ink, marginTop: 16, position: 'relative' }}>{r.t}</div>
            <div style={{ ...base(28, 500), letterSpacing: 0, color: C.mute, marginTop: 6, position: 'relative' }}>{r.sub}</div>
          </div>
        );
      })}
      <NotchArt k={k01(1 - k * 4)} g={gulp(f, back + 10) + gulp(f, back + 12)} />
      <Cap kind="pop" a={T("Hạn mức Claude và Codex,", "Claude and Codex limits,")} b={T("liếc là thấy.", "one glance away.")} at={t0 + 12} outAt={E - 14} top={808} vTop={1340} size={68} />
    </AbsoluteFill>
  );
};

// ---------- Mèo trên bàn phím: khung hình xuất từ engine thật (motion/cat_render), chỉ rê chuột và gõ phím ----------
export const CatScene: React.FC = () => {
  const f = useF(), E = 6 * BEAT, i60 = Math.min(CAT_PATH.length - 1, Math.max(0, Math.round(useCurrentFrame())));
  const enter = spring({ frame: f, fps, config: { damping: 15, stiffness: 120 } });
  const gone = kk(f, E - 7, 6);
  const [px, py] = CAT_PATH[i60];
  const cur = (1 - kk(i60, CAT_TYPE.start - 8, 6)) * k01(f / 3);
  const typedN = Math.max(0, Math.min(CAT_TYPE.text.length, Math.floor((i60 - CAT_TYPE.start) / CAT_TYPE.per) + 1));
  const pill = spring({ frame: f - (CAT_TYPE.start / 2 - 5), fps, config: { damping: 14, stiffness: 160 } });
  const R = CAT_RECT, DX = vv(0, 200), DY = vv(0, 300);
  return (
    <AbsoluteFill style={{ opacity: 1 - gone }}>
      <Img src={staticFile(`cat/c${String(i60).padStart(3, '0')}.png`)} style={{ position: 'absolute', left: R.x + DX, top: R.y + DY, width: R.w, height: R.h,
        transform: `translateY(${(1 - enter) * 160}px) scale(${lerp(0.8, 1, enter)})`, transformOrigin: '50% 100%', filter: 'drop-shadow(0 26px 34px rgba(20,14,40,.16))' }} />
      {pill > 0.001 && (
        <div style={{ position: 'absolute', left: vv(1180, CX), top: vv(372, R.y + R.h + DY + 40), opacity: k01(pill * 3), transform: `${vv('', 'translateX(-50%) ')}scale(${lerp(0.7, 1, pill)})`, transformOrigin: vv('0 50%', '0 50%'),
          background: '#fff', borderRadius: 22, padding: '26px 36px', boxShadow: '0 22px 50px rgba(20,14,40,.12), 0 0 0 1px rgba(20,14,40,.06)', whiteSpace: 'pre', font: `500 40px ${MONO}` }}>
          <span style={{ color: '#b0b0b6' }}>$ </span>
          <span style={{ color: C.ink }}>{CAT_TYPE.text.slice(0, typedN)}</span>
          <span style={{ color: VIOLET, opacity: Math.floor(f / 6) % 2 === 0 ? 1 : 0 }}>▍</span>
        </div>
      )}
      {cur > 0.01 && <Img src={staticFile('sym/cursor.png')} style={{ position: 'absolute', left: px - 8 + DX, top: py - 8 + DY, width: 45, height: 64, opacity: cur }} />}
      <Cap kind="chars" a={T("Rê chuột, mèo nhìn theo.", "Move the mouse, it watches.")} at={4} outAt={CAT_TYPE.start / 2 - 12} top={842} size={70} />
      <Cap kind="chars" a={T("Gõ phím, mèo gõ cùng.", "Type, and it types along.")} aColor={VIOLET} at={CAT_TYPE.start / 2 - 2} outAt={E - 14} top={842} size={70} />
    </AbsoluteFill>
  );
};

// ---------- Mở khoá bằng khuôn mặt: dựng lại notch màn hình khoá đúng như FaceUnlockViews.swift ----------
// đơn vị px nguồn (2 px một điểm): notch cao 73, cánh = cao × 1,3, khung mặt = cao × 0,55, khoá 11 pt
const LK = { w: 594, h: 73, wing: 95 };
const FaceGlyph: React.FC<{ s: number; color: string; lw: number }> = ({ s, color, lw }) => {
  const c = s * 0.28, P = (a: number, b: number) => `${a * s} ${b * s}`;
  const d = [`M 0 ${c} Q 0 0 ${c} 0`, `M ${s - c} 0 Q ${s} 0 ${s} ${c}`, `M ${s} ${s - c} Q ${s} ${s} ${s - c} ${s}`, `M ${c} ${s} Q 0 ${s} 0 ${s - c}`,
    `M ${P(0.34, 0.34)} L ${P(0.34, 0.44)}`, `M ${P(0.66, 0.34)} L ${P(0.66, 0.44)}`, `M ${P(0.5, 0.36)} L ${P(0.5, 0.55)} L ${P(0.45, 0.55)}`,
    `M ${P(0.34, 0.68)} Q ${P(0.5, 0.8)} ${P(0.66, 0.68)}`].join(' ');
  return <svg width={s} height={s} style={{ overflow: 'visible' }}><path d={d} fill="none" stroke={color} strokeWidth={lw} strokeLinecap="round" strokeLinejoin="round" /></svg>;
};
const Check: React.FC<{ s: number; k: number; lw: number }> = ({ s, k, lw }) => (
  <svg width={s} height={s} style={{ overflow: 'visible' }}>
    <path d={`M ${s * 0.12} ${s * 0.55} L ${s * 0.4} ${s * 0.82} L ${s * 0.9} ${s * 0.2}`} pathLength={1} strokeDasharray={1} strokeDashoffset={1 - k}
      fill="none" stroke="rgb(77,217,102)" strokeWidth={lw} strokeLinecap="round" strokeLinejoin="round" />
  </svg>
);
export const LockNotch: React.FC<{ f: number; tOk: number; tUn: number }> = ({ f, tOk, tUn }) => {
  const u = kk(f, tUn, 8), ok = f >= tOk, ck = Easing.out(Easing.cubic)(kk(f, tOk, 10.5));
  const G = LK.h * 0.55, wingC = 12 + LK.wing / 2, spin = (f / 27) * 360;
  return (
    <div style={{ position: 'relative', width: LK.w, height: LK.h }}>
      <svg width={LK.w + 24} height={LK.h} style={{ position: 'absolute', left: -12, top: 0, overflow: 'visible' }}>
        <path d={notchPath(LK.w, LK.h, 20, 12)} transform="translate(12 0)" fill="#000" />
      </svg>
      <Img src={staticFile('sym/lock.png')} style={{ position: 'absolute', left: wingC - 9.5, top: LK.h / 2 - 12, height: 23, opacity: 0.8 * (1 - u) }} />
      <div style={{ position: 'absolute', left: wingC - 16, top: LK.h / 2 - 16, opacity: u }}><Check s={32} k={1} lw={4.4} /></div>
      <div style={{ position: 'absolute', left: LK.w - wingC - G / 2, top: LK.h / 2 - G / 2, width: G, height: G, opacity: 1 - u }}>
        {!ok && <FaceGlyph s={G} color="#fff" lw={3.2} />}
        {!ok && f > 2 && (
          <svg width={G + 16} height={G + 16} style={{ position: 'absolute', left: -8, top: -8, transform: `rotate(${spin}deg)` }}>
            <circle cx={G / 2 + 8} cy={G / 2 + 8} r={G / 2 + 8} fill="none" stroke="rgba(255,255,255,.9)" strokeWidth={3.2} strokeLinecap="round" pathLength={1} strokeDasharray="0.28 0.72" />
          </svg>
        )}
        {ok && <div style={{ position: 'absolute', left: 6, top: 6 }}><Check s={G - 12} k={ck} lw={4.4} /></div>}
      </div>
      <div style={{ position: 'absolute', right: 12, width: LK.wing, top: 0, height: LK.h, display: 'flex', alignItems: 'center', justifyContent: 'center', opacity: u,
        font: SF(600, 24), color: 'rgba(255,255,255,.9)', whiteSpace: 'nowrap' }}>{T('Chào bạn', 'Welcome')}</div>
    </div>
  );
};
// mặt người dựng bằng chấm (khuôn mặt chung chung, không phải ai cả): lưới chấm trên một mặt cong có mũi, hốc mắt, môi, cằm
type FD = { x: number; y: number; z: number; nx: number; ny: number; nz: number; ry: number; cl: number; jit: number; edge: number };
const FACE_DOTS: FD[] = (() => {
  const g = (v: number, w: number) => Math.exp(-(v * v) / w);
  const half = (y: number) => {
    let w = y >= 0 ? 0.8 - 0.1 * (y / 0.98) ** 2 : 0.8 * (1 - 0.56 * (-y / 1.25) ** 2.2);
    if (y < -1.08) w *= Math.sqrt(Math.max(0, 1 - ((y + 1.08) / 0.2) ** 2));
    if (y > 0.82) w *= Math.sqrt(Math.max(0, 1 - ((y - 0.82) / 0.2) ** 2));
    return w;
  };
  const zf = (x: number, y: number) => {
    const ax = Math.abs(x), nx = Math.min(1, ax / 0.84);
    let z = 0.6 * Math.sqrt(1 - nx * nx) - 0.12 * (y / 1.2) ** 2;
    const t = k01((0.28 - y) / 0.56);
    z += (0.06 + 0.26 * t * t) * g(x, 0.004 + 0.01 * t) * (y > -0.3 ? 1 : g(y + 0.3, 0.003));
    z += 0.07 * g(Math.hypot(ax - 0.11, y + 0.3), 0.006);
    z += -0.2 * g(ax - 0.3, 0.022) * g(y - 0.2, 0.014) + 0.07 * g(Math.hypot(ax - 0.3, y - 0.19), 0.006);
    z += 0.08 * g(ax - 0.3, 0.05) * g(y - 0.39, 0.005) + 0.06 * g(ax - 0.47, 0.02) * g(y + 0.06, 0.03);
    z += 0.09 * g(x, 0.035) * g(y + 0.57, 0.0035) + 0.1 * g(x, 0.028) * g(y + 0.71, 0.004) - 0.07 * g(x, 0.04) * g(y + 0.635, 0.0008);
    z += -0.05 * g(x, 0.05) * g(y + 0.85, 0.004) + 0.1 * g(x, 0.04) * g(y + 1.02, 0.02);
    return z;
  };
  const out: FD[] = [], step = 0.046, h = 0.01;
  for (let y = 0.98; y >= -1.27; y -= step) {
    const hw = half(y);
    if (hw < 0.03) continue;
    const n = Math.max(1, Math.round((2 * hw) / step));
    for (let i = 0; i <= n; i++) {
      const x = -hw + (2 * hw * i) / n;
      const z = zf(x, y), zx = (zf(x + h, y) - zf(x - h, y)) / (2 * h), zy = (zf(x, y + h) - zf(x, y - h)) / (2 * h);
      const L = Math.hypot(zx, zy, 1);
      out.push({ x, y, z, nx: -zx / L, ny: -zy / L, nz: 1 / L, ry: (0.98 - y) / 2.25, cl: Math.min(7, Math.floor(((x + 0.8) / 1.6) * 8)),
        jit: seed(out.length, 7), edge: k01((1 - Math.abs(x) / hw) * 5) * k01((0.98 - y) * 6) });
    }
  }
  return out;
})();
const FC = { x: 960, y: vv(610, 840), s: 205 };
const PW = { y: vv(930, 1250), gap: 22 };
const LIGHT = (() => { const v = [-0.45, 0.4, 0.8], l = Math.hypot(...v); return v.map((q) => q / l); })();
const faceAt = (d: FD, yaw: number) => {
  const c = Math.cos(yaw), sn = Math.sin(yaw);
  const x = d.x * c + d.z * sn, z = -d.x * sn + d.z * c, k = 4 / (4 - z);
  const nx = d.nx * c + d.nz * sn, nz = -d.nx * sn + d.nz * c;
  const lam = Math.max(0, nx * LIGHT[0] + d.ny * LIGHT[1] + nz * LIGHT[2]);
  return { X: FC.x + FC.s * x * k, Y: FC.y - FC.s * d.y * k, z, k, lam, face: Math.max(0, nz) };
};

// mở khoá bằng khuôn mặt: camera trong notch phóng chùm chấm xuống thành một khuôn mặt, quét, nhận ra (xanh),
// rồi chính các chấm đó chảy xuống ô mật khẩu thành 8 chấm mật khẩu (Roost gõ mật khẩu hộ). Mở khoá thì màn hình khoá
// cuộn lên chui vào notch, notch chào "Chào bạn"
export const FaceScene: React.FC = () => {
  const f = useF(), E = 6 * BEAT;
  const tOk = 2 * BEAT, tUn = 4 * BEAT, A0 = 3 * BEAT, AS = BEAT / 8;
  const io = Easing.inOut(Easing.cubic), oc = Easing.out(Easing.cubic);
  const lockIn = oc(kk(f, 0, 8));
  const cu = io(kk(f, tUn, 15));
  const pull = 1 - io(kk(f, 2, 22));
  const greet = io(kk(f, tUn + 12, 12)) * (1 - io(kk(f, E - 13, 12)));
  const Z = 1 + 0.6 * pull + 0.75 * greet;
  const swap = kk(f, 1, 6) * (1 - kk(f, E - 8, 6));
  const yaw = lerp(-0.42, 0.3, io(kk(f, 8, 2.6 * BEAT)));
  const band = lerp(-0.15, 1.15, kk(f, 22, 15));
  const green = kk(f, tOk, 4) * (1 - kk(f, tOk + 10, 10));
  const cam = { X: CX, Y: 36 };
  const dots = Array.from({ length: 8 }, (_, j) => f >= A0 + j * AS).filter(Boolean).length;
  const vis = kk(f, 8, 10) * (1 - kk(f, A0 + 8 * AS, 4));
  const circles = FACE_DOTS.map((d, i) => {
    const p = faceAt(d, yaw);
    const t0 = 6 + 16 * d.ry + 4 * d.jit, land = oc(kk(f, t0, 10));
    if (land <= 0) return null;
    const arr = A0 + d.cl * AS, lv = arr - 13 + 5 * d.jit, fly = io(kk(f, lv, arr - lv));
    if (fly >= 1) return null;
    const tx = CX + (d.cl - 3.5) * PW.gap, sx = lerp(cam.X, p.X, land), sy = lerp(cam.Y, p.Y, land);
    const X = lerp(sx, tx, fly), Y = lerp(sy, PW.y, fly) - Math.sin(Math.PI * fly) * 40 * (d.jit - 0.3);
    const lit = 0.2 + 0.8 * p.lam ** 1.25, hb = Math.exp(-(((d.ry - band) / 0.06) ** 2));
    const a = Math.min(1, (lit + 0.55 * hb) * (0.45 + 0.55 * land) * lerp(d.edge * k01(p.face * 3), 1, fly));
    const r = (1.1 + 1.9 * lit) * p.k * lerp(0.6, 1, land) * (1 + 0.45 * hb) * lerp(1, 0.75, fly);
    const col = green > 0 ? `rgb(${lerp(214, 77, green)},${lerp(206, 217, green)},${lerp(255, 102, green)})` : '#d6ceff';
    return <circle key={i} cx={X} cy={Y} r={r} fill={col} opacity={a} />;
  });
  return (
    <AbsoluteFill>
      <AbsoluteFill style={{ transformOrigin: '960px 0px', transform: `scale(${Z})` }}>
        <AbsoluteFill style={{ opacity: lockIn, transformOrigin: '50% 0', overflow: 'hidden', borderRadius: `0 0 ${90 * cu}px ${90 * cu}px`,
          transform: `translateY(${-HV * cu}px) scaleX(${lerp(1, 0.55, cu * cu)})`, boxShadow: cu > 0 ? `0 40px 80px rgba(20,14,40,${0.3 * (1 - cu)})` : undefined }}>
          <Img src={staticFile('face/wall.jpg')} style={{ position: 'absolute', left: 0, top: 0, width: 1920, height: HV, objectFit: 'cover' }} />
          <AbsoluteFill style={{ background: 'rgba(6,6,24,.26)' }} />
          <AbsoluteFill style={{ opacity: vis, background: `radial-gradient(640px 640px at ${FC.x}px ${FC.y}px, rgba(8,6,30,.62), rgba(8,6,30,.2) 70%, rgba(8,6,30,0))` }} />
          <div style={{ position: 'absolute', left: 0, right: 0, top: vv(92, 250), textAlign: 'center', color: '#fff', opacity: 1 - 0.55 * vis }}>
            <div style={{ ...base(32, 600), letterSpacing: 0, opacity: 0.88 }}>{T('Thứ Năm, 10 tháng 12', 'Thursday, December 10')}</div>
            <div style={{ ...base(196, 700), letterSpacing: '-0.03em', opacity: 0.94, marginTop: -4 }}>9:41</div>
          </div>
          <svg width={1920} height={HV} style={{ position: 'absolute', left: 0, top: 0 }}>
            <defs><linearGradient id="fcone" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#c9bfff" stopOpacity={0.26} /><stop offset="1" stopColor="#c9bfff" stopOpacity={0} /></linearGradient></defs>
            <polygon points={`${CX - 10},${cam.Y} ${CX + 10},${cam.Y} ${FC.x + 230},${FC.y + 120} ${FC.x - 230},${FC.y + 120}`} fill="url(#fcone)" opacity={kk(f, 5, 6) * (1 - kk(f, 28, 12))} />
            {circles}
          </svg>
          <div style={{ position: 'absolute', left: CX - 160, top: PW.y - 25, width: 320, height: 50, borderRadius: 25, background: 'rgba(255,255,255,.2)',
            display: 'flex', alignItems: 'center', justifyContent: 'center', gap: PW.gap - 11 }}>
            {dots === 0 ? <span style={{ ...base(21, 500), letterSpacing: 0, color: 'rgba(255,255,255,.72)' }}>{T('Nhập mật khẩu', 'Enter Password')}</span>
              : Array.from({ length: 8 }, (_, i) => <span key={i} style={{ width: 11, height: 11, borderRadius: 6, background: '#fff', opacity: i < dots ? 1 : 0,
                  transform: `scale(${i < dots ? 1 + 0.6 * (1 - kk(f, A0 + i * AS, 5)) : 0})` }} />)}
          </div>
        </AbsoluteFill>
        <NotchArt k={1 - swap} />
        {swap > 0.001 && (
          <div style={{ position: 'absolute', left: CX - LK.w / 2, top: 0, width: LK.w, height: LK.h, transformOrigin: `${LK.w / 2}px 0px`,
            transform: `scale(${NZ * (1 + 0.07 * gulp(f, tUn + 13))})`, opacity: swap }}>
            <LockNotch f={f} tOk={tOk} tUn={tUn} />
          </div>
        )}
      </AbsoluteFill>
      <Cap kind="wipe" a={T("Nhìn vào màn hình,", "Look at the screen,")} b={T("là máy mở khoá.", "and your Mac unlocks.")} aColor="#fff" bColor="#cfc4ff" at={12} outAt={tUn - 6} top={430} vTop={1430} size={64} align="left" left={130} width={640} />
    </AbsoluteFill>
  );
};

// ---------- Tính năng đổ ra từ notch, rơi thành đống ở đáy khung (ngược với đoạn mở đầu: icon bị nuốt) ----------
export const FEATS: [string, string][] = [
  ['music', T('Trình phát nhạc', 'Music player')], ['tray', T('Khay tệp', 'File tray')], ['team', 'TeamLink'], ['claude', T('Duyệt quyền Claude Code', 'Claude Code approvals')], ['usage', T('Hạn mức Claude, Codex', 'Claude and Codex limits')],
  ['pet', T('Mèo trên bàn phím', 'Keyboard cat')], ['face', T('Mở khoá bằng khuôn mặt', 'Face unlock')], ['lyrics', T('Lời bài hát', 'Synced lyrics')], ['sound', T('Âm lượng từng app', 'Per-app volume')], ['calendar', T('Lịch và cuộc họp', 'Calendar and meetings')],
  ['push', T('Lệnh roost push', 'roost push command')], ['live', 'Live Activity'], ['rai', T('Trợ lý Rái', 'Rái assistant')], ['lookup', T('Tra từ nhanh', 'Quick lookup')], ['tokens', T('Token và chi phí', 'Tokens and cost')],
  ['alerts', T('Pin, Caps Lock, mạng', 'Battery, Caps Lock, network')], ['shots', T('Ảnh chụp vào khay', 'Screenshots to tray')], ['bank', T('Mã QR nhận tiền', 'Payment QR')], ['awake', T('Giữ máy thức', 'Keep awake')], ['sleep', T('Hẹn giờ tắt nhạc', 'Sleep timer')],
  ['lockmusic', T('Nhạc trên màn hình khoá', 'Lock screen music')], ['hud', T('HUD âm lượng, độ sáng', 'Volume and brightness HUD')], ['themes', T('Bốn giao diện', 'Four themes')], ['pr', T('Báo PR sai nhánh', 'Wrong-base PR alerts')], ['mirror', T('Gương', 'Mirror')],
  ['layout', T('Tuỳ bố cục notch', 'Custom notch layout')],
];
const CH_H = 84, CH_FS = 30;
const chipW = (t: string) => 18 + 56 + 14 + t.length * 15.2 + 26;
// peel 0 → 1: thu chip về ô icon bên trái rồi bỏ nền trắng, chỉ còn icon
const Chip: React.FC<{ id: string; t: string; peel?: number }> = ({ id, t, peel = 0 }) => (
  <div style={{ display: 'flex', alignItems: 'center', gap: 14, height: CH_H, padding: '0 26px 0 14px', background: `rgba(255,255,255,${1 - kk(peel, 0.65, 0.35)})`, borderRadius: 24, boxSizing: 'border-box',
    boxShadow: `0 14px 30px rgba(20,14,40,${0.14 * (1 - kk(peel, 0.65, 0.35))}), 0 0 0 1px rgba(20,14,40,${0.05 * (1 - kk(peel, 0.65, 0.35))})`, whiteSpace: 'nowrap',
    clipPath: peel > 0 ? `inset(0 calc((100% - 84px) * ${Math.min(1, peel / 0.65)}) 0 0 round 24px)` : undefined }}>
    <Img src={staticFile(`feat/${id}.png`)} style={{ width: 56, height: 56 }} />
    <span style={{ ...base(CH_FS, 650), color: C.ink, letterSpacing: '-0.01em' }}>{t}</span>
  </div>
);
// xếp đống: hàng từ đáy lên, lệch và nghiêng ngẫu nhiên (cố định)
const PILE = (() => {
  const order = FEATS.map((_, i) => i).sort((a, b) => seed(a, 3) - seed(b, 3));
  const rows: number[][] = [[]]; let w = 0;
  for (const i of order) {
    const cw = chipW(FEATS[i][1]) + 16;
    if (w + cw > vv(1780, 1180) && rows[rows.length - 1].length) { rows.push([]); w = 0; }
    rows[rows.length - 1].push(i); w += cw;
  }
  const pos: { x: number; y: number; r: number }[] = [];
  rows.forEach((row, ri) => {
    const tot = row.reduce((a, i) => a + chipW(FEATS[i][1]) + 16, -16);
    let x = CX - tot / 2 + (seed(ri, 9) - 0.5) * 60;
    row.forEach((i) => {
      const cw = chipW(FEATS[i][1]);
      pos[i] = { x: x + cw / 2, y: vv(1004, 1560) - CH_H / 2 - ri * 94 + (seed(i, 5) - 0.5) * 14, r: (seed(i, 6) - 0.5) * 12 };
      x += cw + 16;
    });
  });
  return pos;
})();
const bounceOut = (t: number) => {
  const n = 7.5625, d = 2.75;
  if (t < 1 / d) return n * t * t;
  if (t < 2 / d) return n * (t -= 1.5 / d) * t + 0.75;
  if (t < 2.5 / d) return n * (t -= 2.25 / d) * t + 0.9375;
  return n * (t -= 2.625 / d) * t + 0.984375;
};
export const WALL_BEATS = 8;
// tâm icon của từng chip khi đã nằm trong đống (dùng ở chế độ peel: chip neo theo tâm icon)
export type Src = { x: number; y: number; s: number; r: number };
export const CHIP_SRC: Record<string, Src> = Object.fromEntries(FEATS.map(([id, t], i) => [id, { x: PILE[i].x - chipW(t) / 2 + 42, y: PILE[i].y, s: 56, r: PILE[i].r }]));
export const WallScene: React.FC<{ peel?: boolean }> = ({ peel }) => {
  const f = useF(), E = WALL_BEATS * BEAT;
  const launch = (i: number) => BEAT / 2 + i * (BEAT / 8);   // mỗi chip một nốt móc ba
  const dive = peel ? 0 : Easing.in(Easing.cubic)(kk(f, E - 11, 11));
  const pp = peel ? Easing.inOut(Easing.cubic)(kk(f, E - 22, 16)) : 0;
  const focus = PILE[0];
  const zs = lerp(1, 9, dive), fx = focus.x, fy = focus.y;
  let g = 0;
  FEATS.forEach((_, i) => { g += 0.5 * gulp(f, launch(i)); });
  return (
    <AbsoluteFill>
      <AbsoluteFill style={{ transformOrigin: `${fx}px ${fy}px`, transform: `scale(${zs})` }}>
        <Cap kind="outline" a={T("Và còn", "And")} b={T("hơn 20 tính năng nữa.", "20+ more features.")} at={10} outAt={E - 16} top={150} vTop={330} size={100} />
        {FEATS.map(([id, t], i) => {
          const p = kk(f, launch(i), 26);
          if (p <= 0) return null;
          const P = PILE[i], dir = seed(i, 2) > 0.5 ? 1 : -1;
          const x = lerp(CX, P.x, Easing.out(Easing.quad)(p)), y = lerp(70, P.y, bounceOut(p));
          const r = lerp(dir * 35, P.r, Easing.out(Easing.cubic)(p)), s = lerp(0.3, 1, k01(p * 3));
          if (peel) return <div key={id} style={{ position: 'absolute', left: 0, top: 0, transformOrigin: '42px 42px', transform: `translate(${x - chipW(t) / 2}px, ${y - CH_H / 2}px) rotate(${r}deg) scale(${s})` }}><Chip id={id} t={t} peel={pp} /></div>;
          return <div key={id} style={{ position: 'absolute', left: 0, top: 0, transform: `translate(${x}px, ${y}px) translate(-50%, -50%) rotate(${r}deg) scale(${s})` }}><Chip id={id} t={t} /></div>;
        })}
        <NotchArt g={g} />
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// ---------- Ảnh tĩnh các bảng thật (dùng cho đoạn tổng kết) ----------
type Face = { img?: string; c?: Crop; masks?: Mask[]; team?: boolean; icon?: string; cat?: number };
const IMGS: Record<string, Crop> = {
  music: { x: 1128, y: 0, w: 1152, h: 340 }, pixel: { x: 1128, y: 0, w: 1155, h: 345 }, cassette: { x: 1132, y: 0, w: 1144, h: 350 }, beret: { x: 1131, y: 0, w: 1148, h: 345 },
  vitals: { x: 1128, y: 0, w: 1152, h: 340 }, usage: { x: 1128, y: 0, w: 1152, h: 340 }, perm: { x: 1128, y: 0, w: 1152, h: 340 }, allowed: { x: 1128, y: 0, w: 1152, h: 340 },
  ask: { x: 1128, y: 0, w: 1152, h: 476 }, deploy: { x: 1328, y: 0, w: 752, h: 180 }, build: { x: 1312, y: 0, w: 784, h: 213 }, calendar: { x: 1840, y: 70, w: 432, h: 192 },
  tray: { x: 1128, y: 0, w: 1152, h: 340 }, team: TEAM_C, notch: { x: 1428, y: 0, w: 554, h: 70 },
};
const P_ = (img: string): Face => ({ img, c: IMGS[img], masks: img === 'tray' ? M.tray : undefined, team: img === 'team' });
const MOSAIC_BEATS_ = 12;
export const MOSAIC_BEATS = MOSAIC_BEATS_;
// ---------- Tổng kết (12 phách): bức tường bảng thật của bản v5 nổ ra từ notch. Trong khoảng một phách cả tường bắn ra khỏi
// notch (ô gần notch ra trước), bay vòng cung về đúng chỗ trong các hàng đang trôi ngang (hàng chẵn sang phải, hàng lẻ sang trái);
// chữ "Tất cả, trong một notch." ở phách 5, 6, 7; từ phách 9 các hàng trôi nhanh dần rồi bị hút vào notch từ hàng trên xuống ----------
const DIM = { w: [720, 230], m: [470, 230], s: [230, 230] } as const;
const WIDE = ['vitals', 'usage', 'pixel', 'tray', 'cassette', 'allowed', 'beret', 'music', 'perm'].map(P_);
const MID = ['team', 'calendar', 'deploy', 'ask'].map(P_);
const SQ: Face[] = [...FEATS.map(([id]) => ({ icon: id })), { cat: 20 }, { cat: 150 }, { cat: 80 }, { cat: 200 }];
const ROWS = ['wsmwsmswms', 'swmswswmsw', 'mswsmwswsm', 'smwsWswmsm', 'smwswmswsw', 'wswmswsmws', 'mwsmswmsws'];
const ROWS_ALL = V ? [...ROWS, ...ROWS, ROWS[0]] : ROWS;
const GAP = 24, ROW_H = 254;
type Tile = { x: number; y: number; w: number; h: number; a: Face; r: number };
const PERIOD: number[] = [];
const TILES: Tile[] = (() => {
  const out: Tile[] = [];
  let wi = 0, mi = 0, si = 0;
  ROWS_ALL.forEach((row, r) => {
    const first = out.length;
    let x = 0;
    row.split('').forEach((k) => {
      const [w, h] = DIM[k.toLowerCase() as 'w'];
      const a = k === 'W' ? P_('music') : k === 'w' ? WIDE[wi++ % WIDE.length] : k === 'm' ? MID[mi++ % MID.length] : SQ[(si++ * 7) % SQ.length];
      out.push({ x: x + w / 2, y: (r - (ROWS_ALL.length - 1) / 2) * ROW_H, w, h, a, r });
      x += w + GAP;
    });
    PERIOD[r] = x;
    const big = out.slice(first).find((t) => t.a.img === 'music' && t.w === DIM.w[0] && r === 3);
    const shift = big ? big.x : x / 2 + (r % 2 ? 140 : -140);
    for (let i = first; i < out.length; i++) out[i].x -= shift;
  });
  return out;
})();
const FaceView: React.FC<{ a: Face; w: number; h: number }> = ({ a, w, h }) => {
  if (a.icon) return <Img src={staticFile(`feat/${a.icon}.png`)} style={{ width: w, height: h, display: 'block' }} />;
  if (a.cat !== undefined) return <div style={{ width: w, height: h, background: '#fff', overflow: 'hidden' }}><Img src={staticFile(`cat/c${String(a.cat).padStart(3, '0')}.png`)} style={{ width: w * 1.25, height: w * 1.25 * (608 / 684), marginLeft: -w * 0.125, marginTop: -w * 0.03 }} /></div>;
  const c = a.c!, s = Math.min((w - 24) / c.w, (h - 24) / c.h);
  return (
    <div style={{ width: w, height: h, background: '#000', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
      <div style={{ position: 'relative', width: c.w * s, height: c.h * s, overflow: 'hidden', borderRadius: 10 }}>
        <div style={{ position: 'absolute', left: -c.x * s, top: -c.y * s, width: SW, height: SH, transform: `scale(${s})`, transformOrigin: '0 0' }}>
          <Img src={staticFile(`mosaic/${a.img}.png`)} style={{ position: 'absolute', left: c.x, top: c.y, width: c.w, height: c.h }} />
          {a.masks?.map((m, i) => <MaskView key={i} m={m} t={0} />)}
          {a.team && <TeamChat n={5} slide={1} typed="" caret={false} />}
        </div>
      </div>
    </div>
  );
};
// tốc độ trôi (px của tường mỗi khung logic), nhanh dần từ phách 9; quãng trôi cộng dồn theo nửa khung
const MOS_V = 5.6;
const mosV = (f: number) => MOS_V * (1 + 3.5 * Easing.in(Easing.quad)(kk(f, 9 * BEAT, 2.8 * BEAT)));
const MOS_OFF: number[] = (() => {
  const out = [0];
  for (let i = 1; i <= MOSAIC_BEATS_ * BEAT * 2 + 8; i++) out.push(out[i - 1] + 0.5 * mosV((i - 0.5) / 2));
  return out;
})();
const mosOff = (f: number) => MOS_OFF[Math.max(0, Math.min(MOS_OFF.length - 1, Math.round(f * 2)))];
const mosS = (f: number) => lerp(0.53, 0.465, Easing.inOut(Easing.sin)(kk(f, 0, 9.5 * BEAT)));
// dồn thành chữ: từ FORM các ô được chọn lướt về ô chữ, ô còn lại rơi khỏi khung; tường chậm dần và dừng ở FZ
const FORM = 9.3 * BEAT, FZ = FORM + 12, W_DUR = 1.25 * BEAT, W_STAG = 0.75 * BEAT;
const MOS_OFF_W: number[] = (() => {
  const v = (f: number) => MOS_V * (1 - Easing.inOut(Easing.sin)(kk(f, FORM - 6, 18)));
  const out = [0];
  for (let i = 1; i <= MOSAIC_BEATS_ * BEAT * 2 + 8; i++) out.push(out[i - 1] + 0.5 * v((i - 0.5) / 2));
  return out;
})();
const mosOffW = (f: number) => MOS_OFF_W[Math.max(0, Math.min(MOS_OFF_W.length - 1, Math.round(f * 2)))];
const MOS_MY = vv(572, HV / 2);
// liệt kê các bản sao của ô ở một độ trôi; khoá ổn định theo số chu kỳ lệch so với vị trí chưa cuộn
const instances = (off: number, S: number, fn: (T: Tile, i: number, key: string, x: number, y: number) => void) => {
  TILES.forEach((T, i) => {
    const P = PERIOD[T.r], dir = T.r % 2 ? -1 : 1, xu = T.x + dir * off;
    let bx = xu;
    bx = ((((bx + P / 2) % P) + P) % P) - P / 2;
    for (let k = -1; k <= 1; k++) {
      const xw = bx + k * P;
      fn(T, i, `${i}_${Math.round((xw - xu) / P)}`, CX + xw * S, MOS_MY + T.y * S);
    }
  });
};
// ô nào về ô chữ nào: các ô còn thấy được lúc tường dừng, xếp theo x, rải đều lên 58 ô chữ (theo cột)
export const WORD = (() => {
  const S = mosS(FZ), off = mosOffW(FZ);
  const vis: { key: string; x: number; y: number; icon?: string }[] = [];
  instances(off, S, (T, _i, key, x, y) => {
    if (Math.abs(x - CX) - (T.w * S) / 2 > vv(940, 640) || y < -60 || y > HV + 60) return;
    vis.push({ key, x, y, icon: T.a.icon });
  });
  vis.sort((a, b) => a.x - b.x || a.y - b.y);
  const n = vis.length, cells = WCELLS.length;
  const cellOf = new Map<string, number>();
  const ids = WCELLS.map((_, c) => FEATS[(c * 7) % FEATS.length][0]);
  const filled = WCELLS.map(() => false);
  const pick = (c: number, v: (typeof vis)[number]) => { cellOf.set(v.key, c); filled[c] = true; if (v.icon) ids[c] = v.icon; };
  if (n >= cells) for (let c = 0; c < cells; c++) pick(c, vis[Math.floor(((c + 0.5) * n) / cells)]);
  else vis.forEach((v, j) => pick(Math.min(cells - 1, Math.floor(((j + 0.5) * cells) / n)), v));
  return { cellOf, ids, filled, n };
})();
const wStag = (c: number) => FORM + (c / WCELLS.length) * W_STAG;
// ba nhãn chữ đặt cố định (chữ ra sau không đẩy chữ trước)
const W_PILLS = EN
  ? [{ t: 'All of it,', cx: 532, top: 430 }, { t: 'in one', cx: 980, top: 430 }, { t: 'notch.', cx: 1408, top: 430, bg: VIOLET, color: '#fff' }]
  : V ? [{ t: 'Tất cả,', cx: 960, top: 840 }, { t: 'trong', cx: 960, top: 1010 }, { t: 'một notch.', cx: 960, top: 1180, bg: VIOLET, color: '#fff' }]
  : [{ t: 'Tất cả,', cx: 448, top: 430 }, { t: 'trong', cx: 816, top: 430 }, { t: 'một notch.', cx: 1274, top: 430, bg: VIOLET, color: '#fff' }];
// word: dồn tường thành chữ Roost thay vì hút vào notch. from: icon của cảnh trước (tâm, cỡ, góc) bay thẳng vào ô cùng loại của tường
export const MosaicScene: React.FC<{ word?: boolean; from?: Record<string, Src> }> = ({ word, from }) => {
  const f = useF(), MY = MOS_MY, NX = CX, NY = 44;
  const T0 = 2, STAG = 16, FD = 15, FREF = T0 + 12, FD2 = 20;
  const PILL0 = 5 * BEAT, OUT = 9.3 * BEAT, SUCK = 9.4 * BEAT;
  const E = MOSAIC_BEATS_ * BEAT;
  const offF = word ? mosOffW : mosOff, fS = word ? Math.min(f, FZ) : f;
  const S = mosS(fS), off = offF(f), SR = mosS(FREF), offR = offF(FREF), SS = mosS(SUCK), offS = offF(SUCK);
  // mỗi icon của cảnh trước nhận một bản sao gần nhất (đang trong khung lúc nổ) làm đích
  const srcOf = React.useMemo(() => {
    const m = new Map<string, Src>();
    if (!from) return m;
    const best = new Map<string, { key: string; d: number }>();
    instances(offR, SR, (T, _i, key, x, y) => {
      const src = T.a.icon ? from[T.a.icon] : undefined;
      if (!src || Math.abs(x - CX) - (T.w * SR) / 2 > vv(900, 620) || y < 0 || y > HV) return;
      const d = Math.hypot(x - src.x, y - src.y), b = best.get(T.a.icon!);
      if (!b || d < b.d) best.set(T.a.icon!, { key, d });
    });
    best.forEach((b, id) => m.set(b.key, from[id]));
    return m;
  }, [from, offR, SR]);
  // icon của cảnh trước không có chỗ trong tường: chui vào notch
  const orphans = from ? Object.entries(from).filter(([id]) => ![...srcOf.values()].includes(from[id])) : [];
  const oc = Easing.out(Easing.cubic), oq = Easing.out(Easing.quad), ic3 = Easing.in(Easing.cubic);
  const DMAX = vv(1500, 2100);
  const landed: React.ReactNode[] = [], flying: { u: number; el: React.ReactNode }[] = [];
  let g = 0.9 * Math.sin(Math.PI * k01((f - T0) / (STAG + FD)));
  TILES.forEach((T, i) => {
    const P = PERIOD[T.r], dir = T.r % 2 ? -1 : 1, xu = T.x + dir * off;
    let bx = xu;
    bx = ((((bx + P / 2) % P) + P) % P) - P / 2;
    for (let k = -1; k <= 1; k++) {
      const xw = bx + k * P;
      const tx = CX + xw * S, ty = MY + T.y * S;
      const key = `${i}_${Math.round((xw - xu) / P)}`;
      const cell = word ? WORD.cellOf.get(key) : undefined;
      if (Math.abs(tx - CX) - (T.w * S) / 2 > 1000 && cell === undefined) continue;
      // lúc nổ ra: ô gần notch (tính ở vị trí của nó giữa lúc nổ) ra trước; ô lúc đó còn ngoài khung coi như đã nằm sẵn
      const xr = CX + (xw - dir * (off - offR)) * SR, yr = MY + T.y * SR;
      const inView = Math.abs(xr - CX) - (T.w * SR) / 2 < vv(980, 700);
      const src = srcOf.get(key);
      const st = src ? -0.01 : inView ? T0 + (Math.hypot(xr - NX, yr - NY) / DMAX) * STAG : -99;
      const u = (f - st) / (src ? FD2 : FD);
      if (u <= 0) continue;
      let x = tx, y = ty, sc = S, rot = 0, op = 1;
      if (src && u < 1) {
        const e = Easing.inOut(Easing.cubic)(u);
        x = lerp(src.x, tx, e); y = lerp(src.y, ty, e) - Math.sin(Math.PI * e) * 60; sc = lerp(src.s / T.w, S, e); rot = lerp(src.r, 0, e);
      } else if (u < 1) {
        const e = oc(u), ey = oq(u);
        x = lerp(NX, tx, e) + Math.sin(Math.PI * e) * 0.1 * (tx - NX); y = lerp(NY + 16, ty, ey);
        sc = S * lerp(0.06, 1, oc(k01(u * 1.3))); rot = (1 - e) * (tx < NX ? -16 : 16); op = k01(u * 6);
      }
      if (word && f >= FORM) {
        const ic = !!T.a.icon;
        if (cell !== undefined) {
          // lướt về ô chữ: khung co thành ô vuông, nội dung cắt giữa, icon của ô chữ hiện dần
          const m = Easing.inOut(Easing.cubic)(kk(f, wStag(cell), W_DUR)), C0 = WCELLS[cell];
          const w0 = T.w * sc, h0 = T.h * sc, w = lerp(w0, TILE, m), h = lerp(h0, TILE, m);
          const cx = lerp(x, C0.x, m), cy = lerp(y, C0.y, m) - Math.sin(Math.PI * m) * 40, fit = Math.max(w / T.w, h / T.h);
          const swap = WORD.ids[cell] !== T.a.icon;
          const el = (
            <div key={key} style={{ position: 'absolute', left: 0, top: 0, width: w, height: h, transform: `translate(${cx - w / 2}px, ${cy - h / 2}px)`,
              borderRadius: lerp(ic ? h0 * 0.225 : 26 * sc, TILE_R, m), overflow: 'hidden', boxShadow: m >= 1 ? TILE_SHADOW : ic ? '0 14px 30px rgba(20,14,40,.18)' : '0 14px 34px rgba(20,14,40,.16)' }}>
              <div style={{ position: 'absolute', left: (w - T.w * fit) / 2, top: (h - T.h * fit) / 2, width: T.w, height: T.h, transform: `scale(${fit})`, transformOrigin: '0 0' }}>
                <FaceView a={T.a} w={T.w} h={T.h} />
              </div>
              {swap && m > 0.15 && <Img src={staticFile(`feat/${WORD.ids[cell]}.png`)} style={{ position: 'absolute', inset: 0, width: '100%', height: '100%', opacity: k01((m - 0.15) / 0.5) }} />}
            </div>
          );
          flying.push({ u: 2 + m, el });
          continue;
        }
        // không được chọn: rơi khỏi khung
        const t = f - (FORM + seed(i * 3 + k + 1, 11) * 8);
        if (t > 0) { y += 0.5 * 2.6 * t * t; x += (tx - CX) * 0.004 * t; rot += (seed(i, 12) - 0.5) * 3 * t; }
      }
      // hút vào notch thành dòng: ô gần notch (tính ở vị trí lúc bắt đầu hút) đi trước, ô xa đi sau, không xoay
      const xs = CX + (xw - dir * (off - offS)) * SS, ys = MY + T.y * SS;
      const s2 = Math.min(E - 16, SUCK + (Math.hypot(xs - NX, ys - NY) / DMAX) * 1.7 * BEAT), re = word ? 0 : kk(f, s2, 13);
      if (re > 0) {
        x = lerp(x, NX, ic3(re)); y = lerp(y, NY, Easing.in(Easing.quad)(re)); sc *= 1 - 0.94 * ic3(re); op *= 1 - kk(re, 0.8, 0.2);
        g += 0.12 * gulp(f, s2 + 13);
      }
      if (op <= 0.01) continue;
      const hw = (T.w * sc) / 2, hh = (T.h * sc) / 2;
      if (x + hw < -40 || x - hw > 1960 || y + hh < -40 || y - hh > HV + 40) continue;
      const ic = !!T.a.icon;
      const el = (
        <div key={`${i}_${k}`} style={{ position: 'absolute', left: 0, top: 0, width: T.w, height: T.h, opacity: op,
          transform: `translate(${x - T.w / 2}px, ${y - T.h / 2}px) scale(${sc}) rotate(${rot}deg)`, borderRadius: ic ? T.h * 0.225 : 26, overflow: 'hidden',
          boxShadow: ic ? '0 14px 30px rgba(20,14,40,.18)' : '0 14px 34px rgba(20,14,40,.16), 0 0 0 1px rgba(20,14,40,.05)' }}>
          <FaceView a={T.a} w={T.w} h={T.h} />
        </div>
      );
      if (u < 1) flying.push({ u, el }); else landed.push(el);
    }
  });
  orphans.forEach(([id, o], j) => {
    const e = Easing.in(Easing.cubic)(kk(f, j * 0.6, 16));
    if (e >= 1) return;
    g += 0.2 * gulp(f, j * 0.6 + 16);
    const sz = o.s * (1 - 0.85 * e);
    flying.push({ u: 0, el: <Img key={`o_${id}`} src={staticFile(`feat/${id}.png`)} style={{ position: 'absolute', left: 0, top: 0, width: sz, height: sz, borderRadius: sz * 0.225,
      transform: `translate(${lerp(o.x, NX, e) - sz / 2}px, ${lerp(o.y, NY, e) - sz / 2}px) rotate(${o.r * (1 - e)}deg)`, opacity: 1 - kk(e, 0.8, 0.2) }} /> });
  });
  if (word) WCELLS.forEach((C0, c) => {
    if (WORD.filled[c]) return;
    const m = Easing.out(Easing.cubic)(kk(f, wStag(c), W_DUR));
    if (m <= 0) return;
    const sz = lerp(10, TILE, m);
    flying.push({ u: 2 + m, el: <Img key={`w_${c}`} src={staticFile(`feat/${WORD.ids[c]}.png`)} style={{ position: 'absolute', left: 0, top: 0, width: sz, height: sz, borderRadius: TILE_R,
      transform: `translate(${lerp(NX, C0.x, m) - sz / 2}px, ${lerp(NY, C0.y, m) - sz / 2}px)`, boxShadow: TILE_SHADOW }} /> });
  });
  flying.sort((p, q) => q.u - p.u);
  const dim = 0.4 * kk(f, PILL0 - 4, 8) * (1 - kk(f, OUT, 10));
  const pills = W_PILLS.map((p, i) => {
    const at = PILL0 + i * BEAT, r0 = OUT + i * 2, re = ic3(kk(f, r0, 11));
    if (!word) g += 0.25 * gulp(f, r0 + 11);
    if (f < at || re >= 0.98) return null;
    if (word) {
      const t = Math.max(0, f - (OUT + i * 2));
      if (t > 22) return null;
      return (
        <div key={i} style={{ position: 'absolute', left: p.cx, top: p.top + 0.5 * 2.6 * t * t, transform: `translate(-50%, 0) rotate(${(i - 1) * 0.9 * t}deg)` }}>
          <Pill t={p.t} at={at} size={120} bg={p.bg} color={p.color} />
        </div>
      );
    }
    return (
      <div key={i} style={{ position: 'absolute', left: lerp(p.cx, NX, re), top: lerp(p.top, NY - 30, re), opacity: 1 - kk(re, 0.8, 0.18),
        transform: `translate(-50%, 0) scale(${1 - 0.85 * re})` }}>
        <Pill t={p.t} at={at} size={120} bg={p.bg} color={p.color} />
      </div>
    );
  });
  return (
    <AbsoluteFill>
      {landed}
      {flying.map((q) => q.el)}
      <AbsoluteFill style={{ background: `rgba(238,240,243,${dim})` }} />
      {pills}
      <NotchArt g={Math.min(1.2, g)} />
    </AbsoluteFill>
  );
};

// ---------- Kết (10 phách): đúng hợp âm cuối, cả 26 icon tính năng bắn ra khỏi notch cùng lúc, xoáy rất nhanh rồi chậm dần
// thành hai vòng quỹ đạo nghiêng quay ngược chiều quanh logo (vành ngoài 14 icon, vành trong 12). Nửa trước của vòng lướt qua
// trước chữ, nửa sau chạy ra sau chữ. Biểu tượng Roost rơi ra, sóng sáng lan, chữ Roost, câu khẩu hiệu, gõ địa chỉ ----------
export const OUTRO_BEATS = 10;
const ORBITS = [
  { n: 14, rx: vv(880, 590), ry: vv(150, 250), tilt: -9, dir: 1, size: 96 },
  { n: 12, rx: vv(610, 420), ry: vv(100, 170), tilt: 13, dir: -1, size: 78 },
];
// góc quay đã đi được: lúc đầu rất nhanh (xoáy ra khỏi notch), giảm dần về tốc độ đều
const spin = (f: number) => { const w0 = 0.16, w1 = 0.011, tau = 13; return w1 * f + (w0 - w1) * tau * (1 - Math.exp(-Math.max(0, f) / tau)); };
export const OutroOrbit: React.FC = () => {
  const f = useF();
  const OX = CX, OY = vv(400, 640);   // nửa trước của vòng lướt qua chữ Roost, câu khẩu hiệu và địa chỉ nằm dưới vòng
  const drop = spring({ frame: f - 1, fps, config: { damping: 13, stiffness: 120 } });
  const ring = kk(f, 0, 28), ring2 = kk(f, 5, 30);
  const push = 1 + 0.04 * Easing.inOut(Easing.sin)(kk(f, 6, OUTRO_BEATS * BEAT - 6));
  const order = FEATS.map((_, i) => i).sort((a, b) => seed(a, 31) - seed(b, 31));
  const icons = FEATS.map(([id], i) => {
    const R = i < ORBITS[0].n ? ORBITS[0] : ORBITS[1], j = i < ORBITS[0].n ? i : i - ORBITS[0].n;
    const th = (2 * Math.PI * j) / R.n + R.dir * spin(f) + (R === ORBITS[1] ? 0.4 : 0);
    const ex = R.rx * Math.cos(th), ey = R.ry * Math.sin(th), a = (R.tilt * Math.PI) / 180;
    const tx = OX + ex * Math.cos(a) - ey * Math.sin(a), ty = OY + ex * Math.sin(a) + ey * Math.cos(a);
    const d = Math.sin(th);   // > 0: nửa trước
    const t0 = 2 + order.indexOf(i) * 0.35, e = Easing.out(Easing.cubic)(kk(f, t0, 16));
    const x = lerp(CX, tx, e), y = lerp(40, ty, e);
    const sc = lerp(0.62, 1.1, (d + 1) / 2) * lerp(0.15, 1, e);
    return { id, d, e, x, y, sc, size: R.size, op: lerp(0.45, 1, (d + 1) / 2) * k01(e * 5) };
  }).sort((p, q) => p.d - q.d);
  const url = 'getroost.site';
  const pill = spring({ frame: f - 3.6 * BEAT, fps, config: { damping: 14, stiffness: 150 } });
  const typed = Math.floor(interpolate(f, [3.6 * BEAT + 4, 3.6 * BEAT + 18], [0, url.length], clamp));
  const g = 1.2 * gulp(f, 2) + 0.4 * gulp(f, 9);
  const iconEl = (it: (typeof icons)[number]) => it.e > 0.001 && (
    <Img key={it.id} src={staticFile(`feat/${it.id}.png`)} style={{ position: 'absolute', left: 0, top: 0, width: it.size, height: it.size, opacity: it.op,
      transform: `translate(${it.x - it.size / 2}px, ${it.y - it.size / 2}px) scale(${it.sc})`, borderRadius: it.size * 0.225,
      boxShadow: `0 ${10 * it.d + 12}px ${22 * it.d + 28}px rgba(20,14,40,${0.12 + 0.1 * it.d})` }} />
  );
  const R0 = lerp(80, 1000, ring), R1 = lerp(60, 760, ring2);
  return (
    <AbsoluteFill>
    <AbsoluteFill style={{ transformOrigin: `${CX}px ${OY}px`, transform: `scale(${push})` }}>
      <div style={{ position: 'absolute', left: CX - 520, top: OY - 520, width: 1040, height: 1040, opacity: k01(drop * 2),
        background: 'radial-gradient(closest-side, rgba(91,61,245,.2), rgba(255,122,53,.07) 55%, transparent)' }} />
      {ring < 1 && <div style={{ position: 'absolute', left: CX - R0, top: vv(230, 425) - R0, width: 2 * R0, height: 2 * R0, borderRadius: '50%', border: `${lerp(6, 1, ring)}px solid rgba(91,61,245,${0.5 * (1 - ring)})` }} />}
      {ring2 < 1 && ring2 > 0 && <div style={{ position: 'absolute', left: CX - R1, top: vv(230, 425) - R1, width: 2 * R1, height: 2 * R1, borderRadius: '50%', border: `${lerp(4, 1, ring2)}px solid rgba(255,122,53,${0.35 * (1 - ring2)})` }} />}
      {icons.filter((it) => it.d < 0).map(iconEl)}
      <Img src={staticFile('icon.png')} style={{ position: 'absolute', left: CX - 95, top: lerp(-60, vv(135, 330), drop), width: 190, height: 190, opacity: Math.min(1, drop * 3),
        transform: `scale(${lerp(0.3, 1, drop)})`, filter: 'drop-shadow(0 26px 44px rgba(20,14,40,.28))' }} />
      <Cap kind="chars" a="Roost" at={0.8 * BEAT} top={335} vTop={530} size={210} />
      <Cap kind="wipe" a={T("Notch MacBook, dùng cho đáng.", "Make your MacBook notch count.")} aColor={VIOLET} at={2.2 * BEAT} top={628} vTop={830} size={56} />
      {icons.filter((it) => it.d >= 0).map(iconEl)}
      {pill > 0.001 && (
        <div style={{ position: 'absolute', left: 0, right: 0, top: vv(735, 945), display: 'flex', justifyContent: 'center' }}>
          <div style={{ background: '#fff', borderRadius: 40, padding: '18px 42px', boxShadow: '0 22px 50px rgba(20,14,40,.16), 0 0 0 1px rgba(20,14,40,.06)',
            transform: `scale(${lerp(0.6, 1, pill)})`, opacity: k01(pill * 3), font: `600 46px ${MONO}`, color: C.ink, whiteSpace: 'pre' }}>
            {url.slice(0, typed)}<span style={{ color: VIOLET, opacity: typed < url.length || Math.floor(f / 8) % 2 === 0 ? 1 : 0 }}>▍</span>
          </div>
        </div>
      )}
      <div style={{ position: 'absolute', left: 0, right: 0, top: vv(862, 1075), textAlign: 'center', ...base(32, 500), letterSpacing: 0, color: C.mute, opacity: kk(f, 4.6 * BEAT, 10) }}>{T('Tải miễn phí', 'Free to download')}</div>
    </AbsoluteFill>
      <NotchArt g={Math.min(1.3, g)} />
    </AbsoluteFill>
  );
};
