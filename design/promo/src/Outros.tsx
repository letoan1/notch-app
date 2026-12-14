import React from 'react';
import { AbsoluteFill, Easing, Img, interpolate, spring, staticFile } from 'remotion';
import { BEAT, C, clamp, lerp, seed, useF } from './GuideCut';
import { MONO, VIOLET, base, notchPath } from './Exploded';
import { Cap } from './Kinetic';
import { T } from './lang';
import { FEATS, NotchArt, OUTRO_BEATS, OutroOrbit, WORD } from './Scenes2';
import { LOGO, TILE, TILE_R, WCELLS, WCell } from './word';
import { vv } from './layout';
import { N, Notch, gulp, k01 } from './Versus';

// Ba phần kết thử (10 phách, bắt đầu đúng hợp âm cuối), so với OutroOrbit đang dùng:
// OutroDrop: biểu tượng và chữ Roost rơi khỏi notch, nảy trên sàn; icon tính năng đổ thành hai đống, ô địa chỉ rơi sau cùng.
// OutroBuild: icon tính năng bay ra ghép thành chữ Roost bằng ô vuông, rồi lật một lượt thành chữ đặc.
// OutroLoop: giữ vòng quỹ đạo, cuối cùng mọi thứ bị hút vào notch, notch bung hai cánh hiện địa chỉ rồi thu về đúng khung đầu phim.

const CX = 960, NZ = 1.1, fps = 30, E = OUTRO_BEATS * BEAT;
const kk = (f: number, a: number, d: number) => k01((f - a) / d);
const ICON = (id: string) => staticFile(`feat/${id}.png`);

// rơi tự do từ y0 xuống sàn yf rồi nảy (đơn vị khung logic 30 fps): trả về y, số lần chạm sàn, số khung từ lần chạm gần nhất
const G = 2.4;
const fall = (t: number, y0: number, yf: number, v0 = 4, bounce = 0.42) => {
  if (t <= 0) return { y: y0, hits: 0, since: -1, t1: 1 };
  const t1 = (-v0 + Math.sqrt(v0 * v0 + 2 * G * (yf - y0))) / G;
  if (t < t1) return { y: y0 + v0 * t + 0.5 * G * t * t, hits: 0, since: -1, t1 };
  let v = v0 + G * t1, tt = t - t1, last = t1, hits = 1;
  for (;;) {
    const vu = v * bounce;
    if (vu < 2.5) return { y: yf, hits, since: t - last, t1 };
    const tb = (2 * vu) / G;
    if (tt < tb) return { y: yf - (vu * tt - 0.5 * G * tt * tt), hits, since: t - last, t1 };
    tt -= tb; last += tb; hits++; v = vu;
  }
};
// nén lúc chạm sàn: lần đầu mạnh, các lần sau nhẹ dần
const squash = (r: ReturnType<typeof fall>) => (r.since < 0 || r.since > 6 ? 0 : Math.sin((Math.PI * r.since) / 6) * (r.hits === 1 ? 0.2 : 0.08));

// ================= Ý 1: rơi khỏi notch =================
const FLOOR = 600;
const LETTERS = ['R', 'o', 'o', 's', 't'];
// bề rộng ước lượng (chỉ dùng để tính điểm xuất phát ở notch; chỗ đáp do flex tự xếp)
const EST = [190, 36, 156, 150, 150, 132, 92];
const DROPS = [0, 5, 10, 15, 20, 25];
type Heap = { id: string; x: number; y: number; r: number; t0: number; v0: number };
const HEAP: Heap[] = (() => {
  const rows = [5, 4, 3, 1], out: Omit<Heap, 't0'>[] = [];
  [330, 1590].forEach((mx, side) => {
    rows.forEach((n, ri) => {
      for (let j = 0; j < n; j++) {
        const k = side * 13 + out.filter((o) => (o.x < CX) === (side === 0)).length;
        out.push({ id: '', x: mx + (j - (n - 1) / 2) * 112 + (seed(k, 2) - 0.5) * 26, y: 1040 - ri * 84 + (seed(k, 3) - 0.5) * 10, r: (seed(k, 4) - 0.5) * 56, v0: 2 + seed(k, 5) * 6 });
      }
    });
  });
  // đáy trước, xen trái phải
  const order = out.map((_, i) => i).sort((a, b) => out[b].y - out[a].y || (a % 13) - (b % 13));
  return order.map((i, n) => ({ ...out[i], id: FEATS[(n * 7) % FEATS.length][0], t0: 64 + n * 1.25 }));
})();

export const OutroDrop: React.FC = () => {
  const f = useF();
  let x0 = CX - EST.reduce((a, b) => a + b, 0) / 2;
  const est = EST.map((w) => { const c = x0 + w / 2; x0 += w; return c; });
  const centers = [est[0], est[2], est[3], est[4], est[5], est[6]];
  const g = Math.min(1.3, DROPS.reduce((a, t) => a + gulp(f, t + 1), 0) + 0.5 * gulp(f, 104) + HEAP.reduce((a, h) => a + 0.25 * gulp(f, h.t0), 0));
  const item = (i: number, el: React.ReactNode, w: number, h: number) => {
    const t = f - DROPS[i];
    if (t <= 0) return <div key={i} style={{ width: w, height: h, marginLeft: i === 1 ? 36 : 0 }} />;
    const r = fall(t, 70, FLOOR, 5);
    const fly = Easing.out(Easing.cubic)(k01(t / r.t1));
    const dx = (CX - centers[i]) * (1 - fly), dy = r.y - FLOOR;
    const sq = squash(r), dir = i % 2 ? 1 : -1;
    const rot = r.hits === 0 ? dir * 40 * (1 - fly) : dir * 7 * Math.exp(-r.since / 7) * Math.sin(r.since * 0.8);
    const sc = lerp(0.25, 1, k01(t / 9));
    const hgt = FLOOR - r.y;
    return (
      <div key={i} style={{ position: 'relative', width: w, height: h, marginLeft: i === 1 ? 36 : 0, transform: `translateX(${dx}px)` }}>
        <div style={{ position: 'absolute', left: '10%', right: '10%', bottom: -16, height: 26, borderRadius: '50%', background: 'rgba(20,14,40,.22)',
          opacity: k01(fly * 2) * lerp(1, 0.15, k01(hgt / 480)), transform: `scale(${lerp(1, 0.45, k01(hgt / 480))})`, filter: 'blur(6px)' }} />
        <div style={{ position: 'absolute', inset: 0, transformOrigin: '50% 100%', transform: `translateY(${dy}px) rotate(${rot}deg) scale(${sc * (1 + sq * 0.6)}, ${sc * (1 - sq)})` }}>{el}</div>
      </div>
    );
  };
  const letter = (ch: string) => <div style={{ ...base(250, 800), letterSpacing: 0, lineHeight: '205px', height: 200, textAlign: 'center', color: C.ink }}>{ch}</div>;
  const pt = f - 104, pr = fall(pt, 70, 935, 6, 0.38), psq = squash(pr), pfly = Easing.out(Easing.cubic)(k01(pt / pr.t1));
  return (
    <AbsoluteFill>
      <div style={{ position: 'absolute', left: 0, right: 0, top: FLOOR - 200, height: 200, display: 'flex', justifyContent: 'center', alignItems: 'flex-end' }}>
        {item(0, <Img src={staticFile('icon.png')} style={{ width: 190, height: 190, filter: 'drop-shadow(0 18px 30px rgba(20,14,40,.22))' }} />, 190, 190)}
        {LETTERS.map((ch, j) => item(j + 1, letter(ch), EST[j + 2], 200))}
      </div>
      <Cap kind="wipe" a={T('Notch MacBook, dùng cho đáng.', 'Make your MacBook notch count.')} aColor={VIOLET} at={52} top={650} size={56} />
      {HEAP.map((h, i) => {
        const t = f - h.t0;
        if (t <= 0) return null;
        const r = fall(t, 60, h.y, h.v0, 0.3);
        const e = Easing.out(Easing.quad)(k01(t / r.t1));
        const x = lerp(CX, h.x, e), sq = squash(r);
        const rot = h.r * k01(t / r.t1) + (r.hits === 0 ? (h.r > 0 ? 1 : -1) * 200 * (1 - e) : 0);
        return (
          <Img key={i} src={ICON(h.id)} style={{ position: 'absolute', left: 0, top: 0, width: 108, height: 108, borderRadius: 24,
            transformOrigin: '50% 100%', transform: `translate(${x - 54}px, ${r.y - 108}px) rotate(${rot}deg) scale(${lerp(0.3, 1, k01(t / 8)) * (1 + sq * 0.5)}, ${lerp(0.3, 1, k01(t / 8)) * (1 - sq)})`,
            filter: 'drop-shadow(0 10px 16px rgba(20,14,40,.2))' }} />
        );
      })}
      {pt > 0 && (
        <div style={{ position: 'absolute', left: CX, top: pr.y, transformOrigin: '50% 100%',
          transform: `translate(-50%, -100%) rotate(${(1 - pfly) * -25}deg) scale(${lerp(0.3, 1, k01(pt / 8)) * (1 + psq * 0.5)}, ${lerp(0.3, 1, k01(pt / 8)) * (1 - psq)})` }}>
          <div style={{ background: '#fff', borderRadius: 40, padding: '18px 42px', boxShadow: '0 22px 50px rgba(20,14,40,.18), 0 0 0 1px rgba(20,14,40,.06)', font: `600 46px ${MONO}`, color: C.ink, whiteSpace: 'pre' }}>getroost.site</div>
        </div>
      )}
      <div style={{ position: 'absolute', left: 0, right: 0, top: 962, textAlign: 'center', ...base(30, 500), letterSpacing: 0, color: C.mute, opacity: kk(f, 132, 10) }}>{T('Tải miễn phí', 'Free to download')}</div>
      <NotchArt g={g} />
    </AbsoluteFill>
  );
};

// ================= Ý 2: tính năng ghép thành chữ =================
type Cell = WCell & { id: string; t0: number };
const CELLS: Cell[] = WCELLS.map((o, i) => ({ ...o, id: FEATS[(i * 7) % FEATS.length][0], t0: 2 + i * 0.55 }));

// formed: chữ đã được ghép sẵn ở cảnh trước (tường dồn thành chữ), phần kết bắt đầu bằng nhịp nảy theo hợp âm rồi lật ô
export const OutroBuild: React.FC<{ formed?: boolean }> = ({ formed }) => {
  const f = useF();
  const url = 'getroost.site';
  const tl = formed ? { flip: 14, tag: 46, pill: 64, free: 92 } : { flip: 66, tag: 96, pill: 112, free: 136 };
  const pill = spring({ frame: f - tl.pill, fps, config: { damping: 14, stiffness: 150 } });
  const typed = Math.floor(interpolate(f, [tl.pill + 4, tl.pill + 18], [0, url.length], clamp));
  const g = formed ? 1.2 * gulp(f, 1) : Math.min(1.2, CELLS.reduce((a, c) => a + 0.22 * gulp(f, c.t0), 0));
  const band = lerp(-300, 2200, Easing.inOut(Easing.sin)(kk(f, 116, 34)));
  const push = 1 + 0.03 * Easing.inOut(Easing.sin)(kk(f, 0, E));
  // logo Roost rơi khỏi notch đúng hợp âm cuối, nằm trên chữ
  const drop = spring({ frame: f - (formed ? 2 : 60), fps, config: { damping: 13, stiffness: 120 } });
  return (
    <AbsoluteFill>
      <AbsoluteFill style={{ transformOrigin: `${CX}px ${vv(500, 1000)}px`, transform: `scale(${push})` }}>
      {drop > 0.001 && <Img src={staticFile('icon.png')} style={{ position: 'absolute', left: CX - LOGO.size / 2, top: lerp(-LOGO.size * 0.4, LOGO.top, drop), width: LOGO.size, height: LOGO.size,
        opacity: Math.min(1, drop * 3), transform: `scale(${lerp(0.3, 1, drop)})`, filter: 'drop-shadow(0 22px 36px rgba(20,14,40,.26))' }} />}
      {CELLS.map((c, i) => {
        const id = formed ? WORD.ids[i] : c.id;
        let x = c.x, y = c.y, sc = 1, rot = 0, sh = 1;
        if (formed) {
          // sóng nảy theo cột đúng hợp âm cuối
          sc = 1 + 0.16 * Math.sin(Math.PI * kk(f, c.col * 0.45, 8));
        } else {
          const t = f - c.t0;
          if (t <= 0) return null;
          const e = Easing.out(Easing.cubic)(k01(t / 16));
          const side = c.x < CX ? -1 : 1;
          x = lerp(CX, c.x, e) + Math.sin(Math.PI * e) * 90 * side; y = lerp(50, c.y, e);
          const land = spring({ frame: t - 14, fps, config: { damping: 10, stiffness: 200 } });
          sc = lerp(0.2, 1, e) * (t > 14 ? 1 + 0.12 * Math.sin(Math.PI * k01(land)) : 1);
          rot = side * 160 * (1 - e);
        }
        const flip = Easing.inOut(Easing.cubic)(kk(f, tl.flip + c.col * 1.3 + c.row * 0.5, 9));
        const shine = Math.exp(-(((c.x + c.y * 0.5 - band) / 110) ** 2));
        return (
          <div key={i} style={{ position: 'absolute', left: 0, top: 0, width: TILE, height: TILE, perspective: 600,
            transform: `translate(${x - TILE / 2}px, ${y - TILE / 2}px) rotate(${rot}deg) scale(${sc})` }}>
            <div style={{ position: 'absolute', inset: 0, transformStyle: 'preserve-3d', transform: `rotateY(${180 * flip}deg)` }}>
              <Img src={ICON(id)} style={{ position: 'absolute', inset: 0, width: TILE, height: TILE, borderRadius: TILE_R, backfaceVisibility: 'hidden',
                boxShadow: `0 8px 16px rgba(20,14,40,${0.16 * sh * (1 - flip)})` }} />
              <div style={{ position: 'absolute', inset: 0, borderRadius: TILE_R, background: C.ink, backfaceVisibility: 'hidden', transform: 'rotateY(180deg)', overflow: 'hidden' }}>
                <div style={{ position: 'absolute', inset: 0, background: '#fff', opacity: 0.32 * shine }} />
              </div>
            </div>
          </div>
        );
      })}
      </AbsoluteFill>
      <Cap kind="wipe" a={T('Notch MacBook, dùng cho đáng.', 'Make your MacBook notch count.')} aColor={VIOLET} at={tl.tag} top={736} vTop={1210} size={56} />
      {pill > 0.001 && (
        <div style={{ position: 'absolute', left: 0, right: 0, top: vv(822, 1310), display: 'flex', justifyContent: 'center' }}>
          <div style={{ background: '#fff', borderRadius: 40, padding: '18px 42px', boxShadow: '0 22px 50px rgba(20,14,40,.16), 0 0 0 1px rgba(20,14,40,.06)',
            transform: `scale(${lerp(0.6, 1, pill)})`, opacity: k01(pill * 3), font: `600 46px ${MONO}`, color: C.ink, whiteSpace: 'pre' }}>
            {url.slice(0, typed)}<span style={{ color: VIOLET, opacity: typed < url.length || Math.floor(f / 8) % 2 === 0 ? 1 : 0 }}>▍</span>
          </div>
        </div>
      )}
      <div style={{ position: 'absolute', left: 0, right: 0, top: vv(940, 1440), textAlign: 'center', ...base(32, 500), letterSpacing: 0, color: C.mute, opacity: kk(f, tl.free, 10) }}>{T('Tải miễn phí', 'Free to download')}</div>
      <NotchArt g={g} />
    </AbsoluteFill>
  );
};

// ================= Đoạn trước kết, hướng C: đếm tính năng =================
// icon thả từ notch xuống lưới 2 × 13 theo từng nốt, số đếm nảy lên mỗi lần một icon đáp; icon sau đó bay thẳng vào tường tổng kết
const GRID_PITCH = 130, GRID_SZ = 108, GRID_Y = [652, 782];
const gridPos = (i: number) => ({ x: CX + ((i % 13) - 6) * GRID_PITCH, y: GRID_Y[Math.floor(i / 13)] });
const COUNT_T = (i: number) => 8 + i * 3;   // lúc bắt đầu thả (khung logic)
const COUNT_FLY = 14;
export const GRID_SRC: Record<string, { x: number; y: number; s: number; r: number }> = Object.fromEntries(FEATS.map(([id], i) => [id, { ...gridPos(i), s: GRID_SZ, r: 0 }]));
export const CountScene: React.FC = () => {
  const f = useF(), CE = 8 * BEAT;
  const landedN = FEATS.filter((_, i) => f >= COUNT_T(i) + COUNT_FLY).length;
  const lastLand = landedN ? COUNT_T(landedN - 1) + COUNT_FLY : -99;
  const bump = Math.sin(Math.PI * kk(f, lastLand, 6));
  const done = kk(f, COUNT_T(FEATS.length - 1) + COUNT_FLY, 10);
  const out = kk(f, CE - 12, 10);
  const g = Math.min(1.3, FEATS.reduce((a, _, i) => a + 0.3 * gulp(f, COUNT_T(i)), 0));
  return (
    <AbsoluteFill>
      <div style={{ position: 'absolute', left: 0, right: 0, top: 150, display: 'flex', justifyContent: 'center', alignItems: 'center', gap: 40, opacity: k01(f / 6) * (1 - out),
        transform: `translateY(${-40 * out}px)` }}>
        <div style={{ ...base(300, 800), letterSpacing: '-0.04em', color: landedN === FEATS.length ? VIOLET : C.ink, width: 360, textAlign: 'right', fontVariantNumeric: 'tabular-nums',
          transform: `scale(${1 + 0.08 * bump + 0.06 * Math.sin(Math.PI * done)})`, transformOrigin: '100% 60%' }}>{landedN}</div>
        <div>
          <div style={{ ...base(84, 750), letterSpacing: '-0.03em', color: C.ink }}>{T('tính năng.', 'features.')}</div>
          <div style={{ ...base(84, 750), letterSpacing: '-0.03em', color: VIOLET, opacity: done, transform: `translateY(${(1 - done) * 20}px)` }}>{T('Tất cả miễn phí.', 'All free.')}</div>
        </div>
      </div>
      {FEATS.map(([id], i) => {
        const t = f - COUNT_T(i);
        if (t <= 0) return null;
        const P = gridPos(i), e = k01(t / COUNT_FLY);
        const x = lerp(CX, P.x, Easing.out(Easing.quad)(e)), y = lerp(60, P.y, Easing.in(Easing.quad)(e));
        const land = t - COUNT_FLY, sq = land > 0 && land < 6 ? Math.sin((Math.PI * land) / 6) * 0.14 : 0;
        const sc = lerp(0.25, 1, Easing.out(Easing.cubic)(k01(t / 8)));
        return (
          <Img key={id} src={ICON(id)} style={{ position: 'absolute', left: 0, top: 0, width: GRID_SZ, height: GRID_SZ, borderRadius: GRID_SZ * 0.225,
            transformOrigin: '50% 100%', transform: `translate(${x - GRID_SZ / 2}px, ${y - GRID_SZ / 2}px) rotate(${(1 - e) * (i % 2 ? 30 : -30)}deg) scale(${sc * (1 + sq * 0.5)}, ${sc * (1 - sq)})`,
            boxShadow: '0 12px 24px rgba(20,14,40,.16)' }} />
        );
      })}
      <NotchArt g={g} />
    </AbsoluteFill>
  );
};


// ================= Ý 3: hút về notch, notch hiện địa chỉ, lặp về khung đầu =================
const NW0 = N.w * NZ, NH0 = N.h * NZ, NE = N.e * NZ, NR = N.r * NZ;
export const OutroLoop: React.FC = () => {
  const f = useF();
  const c = Easing.in(Easing.cubic)(kk(f, 118, 20));
  const wing = spring({ frame: f - 140, fps, config: { damping: 15, stiffness: 140 } }) * (1 - Easing.inOut(Easing.cubic)(kk(f, 168, 9)));
  const w = lerp(NW0, 1240, wing), h = lerp(NH0, NH0 * 1.4, wing);
  const g = 1.3 * gulp(f, 138);
  return (
    <AbsoluteFill>
      {c < 1 && (
        <AbsoluteFill style={{ transformOrigin: `${CX}px 40px`, transform: `rotate(${c * 35}deg) scale(${Math.pow(1 - c, 1.6)})`, opacity: 1 - kk(f, 132, 6) }}>
          <OutroOrbit />
        </AbsoluteFill>
      )}
      {wing > 0.01 ? (
        <div style={{ position: 'absolute', left: CX - w / 2, top: 0, width: w, height: h }}>
          <svg width={w + 2 * NE} height={h} style={{ position: 'absolute', left: -NE, top: 0, overflow: 'visible' }}>
            <path d={notchPath(w, h, NR, NE)} transform={`translate(${NE} 0)`} fill="#000" />
          </svg>
          <Img src={staticFile('icon.png')} style={{ position: 'absolute', left: 26, top: (h - 76) / 2, width: 76, height: 76, opacity: kk(wing, 0.55, 0.3) }} />
          <div style={{ position: 'absolute', right: 40, top: 0, height: h, display: 'flex', alignItems: 'center', font: `600 44px ${MONO}`, color: '#fff', opacity: kk(wing, 0.55, 0.3), whiteSpace: 'pre' }}>getroost.site</div>
        </div>
      ) : f < 150 ? (
        <NotchArt g={g} />
      ) : (
        <Notch cx={CX} z={NZ} art={kk(f, 173, 6)} />
      )}
    </AbsoluteFill>
  );
};
