import React from 'react';
import {
  AbsoluteFill, Audio, Img, Sequence, interpolate, spring, staticFile, useCurrentFrame, useVideoConfig, Easing,
} from 'remotion';

// Video quảng bá Roost (tiếng Anh). Ảnh trong public/ui là ảnh chụp thật của Roost (dữ liệu demo);
// màn hình, camera, con trỏ và chữ dựng ở đây. Nhạc: public/music.mp3.

export const FPS = 30;
export const DURATION = 1200;
const S = {
  t1: [0, 66], intro: [66, 54], perm: [120, 135], ask: [255, 90], t2: [345, 50], cat: [395, 95], live: [490, 110],
  ai: [600, 68], rai: [668, 102], portal: [770, 100], media: [870, 45], tray: [915, 45], themes: [960, 105], cta: [1065, 135],
} as const;
type Key = keyof typeof S;
const at = (k: Key, d = 0) => S[k][0] + d;

const C = { paper: '#f4f0e8', ink: '#16130f', mute: '#6f675c', accent: '#ff6a1f', mark: '#ffb43a', ok: '#2fb36a' };
const FONT = 'system-ui, "SF Pro Display", "Helvetica Neue", sans-serif';
const MONO = 'ui-monospace, "SF Mono", Menlo, monospace';
const clamp = { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' } as const;
const ease = Easing.bezier(0.65, 0, 0.25, 1);
const ui = (n: string) => staticFile(`ui/${n}.png`);

// Màn hình theo tỉ lệ thật: notch mở rộng 620 pt hiện 1040 px khi cận cảnh (s = 1).
const SW = 2540, SH = 1650;
const K = 1040 / 1240;               // ảnh chụp @2x → px màn hình
const CX = SW / 2;
const PANEL = { x: 220, w: 1240 };   // thân notch trong ảnh 1680 px
const CARD = { x: 426, w: 826 };     // thẻ Live / push

type Layout = { topY: number; capY: number; cap: number; big: number };
const layoutFor = (tall: boolean): Layout => tall
  ? { topY: 620, capY: 330, cap: 88, big: 150 }
  : { topY: 330, capY: 168, cap: 70, big: 120 };

// --- Chữ trồi từng từ; [..] tô bút dạ ---
const Words: React.FC<{ text: string; size: number; dur: number; delay?: number }> = ({ text, size, dur, delay = 3 }) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const out = interpolate(f, [dur - 8, dur], [0, 1], clamp);
  let i = 0;
  return (
    <>
      {text.split('|').map((line, li) => {
        const parts = line.split(/(\[[^\]]+\])/).filter(Boolean).flatMap((p) =>
          p.startsWith('[') ? [{ w: p.slice(1, -1), mk: true, p: false }]
            : p.trim().split(/\s+/).filter(Boolean).map((w) => ({ w, mk: false, p: /^[.,!?]+$/.test(w) })));
        return (
          <div key={li} style={{ overflow: 'hidden', paddingBottom: size * 0.1, marginBottom: -size * 0.06 }}>
            {parts.map((p, pi) => {
              const k = spring({ frame: f - delay - i * 2.2, fps, config: { damping: 16, mass: 0.55, stiffness: 170 } });
              const mk = spring({ frame: f - delay - i * 2.2 - 9, fps, config: { damping: 22, stiffness: 140 } });
              i++;
              return (
                <span key={pi} style={{ display: 'inline-block', marginRight: '0.22em', marginLeft: p.p ? '-0.22em' : 0, position: 'relative',
                  transform: `translateY(${(1 - k) * 115 - out * 115}%)` }}>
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

const Caption: React.FC<{ text: string; L: Layout; dur: number }> = ({ text, L, dur }) => (
  <div style={{ position: 'absolute', left: 50, right: 50, top: L.capY, transform: 'translateY(-50%)', textAlign: 'center',
    font: `700 ${L.cap}px/1.06 ${FONT}`, letterSpacing: -L.cap * 0.03, color: C.ink, isolation: 'isolate' }}>
    <Words text={text} size={L.cap} dur={dur} />
  </div>
);

const BigText: React.FC<{ text: string; L: Layout; dur: number; H: number }> = ({ text, L, dur, H }) => (
  <div style={{ position: 'absolute', left: 50, right: 50, top: H / 2, transform: 'translateY(-50%)', textAlign: 'center',
    font: `800 ${L.big}px/1.02 ${FONT}`, letterSpacing: -L.big * 0.04, color: C.ink, isolation: 'isolate' }}>
    <Words text={text} size={L.big} dur={dur} delay={2} />
  </div>
);

// --- Camera: điểm (fx, fy) của màn hình đặt ở (540, topY + oy) trên khung ---
type Cam = { f: number; s: number; fx: number; fy: number; rx: number; ry: number; oy: number };
const HIDE = 2600;
const camKeys = (L: Layout, H: number): Cam[] => {
  const close = (f: number, s = 1.15, fx = CX, extra: Partial<Cam> = {}): Cam => ({ f, s, fx, fy: 0, rx: 5, ry: 0, oy: 0, ...extra });
  // Đặt điểm (x, y) của màn hình vào giữa vùng dưới chữ.
  const focus = (f: number, s: number, x: number, y: number, extra: Partial<Cam> = {}): Cam =>
    ({ f, s, fx: x, fy: y - ((H - L.topY) * 0.5) / s, rx: 4, ry: 0, oy: 0, ...extra });
  return [
    { f: 0, s: 0.42, fx: CX, fy: 0, rx: 40, ry: -20, oy: HIDE },
    { f: at('intro', -6), s: 0.42, fx: CX, fy: 0, rx: 40, ry: -20, oy: HIDE },
    { f: at('intro', 26), s: 0.42, fx: CX, fy: 0, rx: 16, ry: -12, oy: 30 },
    { f: at('intro', 50), s: 0.44, fx: CX, fy: 0, rx: 10, ry: -6, oy: 30 },
    close(at('perm', 14), 1.15, CX, { rx: 6 }),
    close(at('perm', 46), 1.15, CX),
    close(at('perm', 70), 1.35, CX + 200, { rx: 3 }),
    close(at('perm', 100), 1.35, CX + 200, { rx: 3 }),
    close(at('perm', 128), 1.15, CX),
    close(at('ask', 80), 1.2, CX),
    { f: at('t2', 12), s: 0.7, fx: CX, fy: 0, rx: 34, ry: 14, oy: HIDE },
    { f: at('cat', -10), s: 0.7, fx: CX, fy: 0, rx: 34, ry: 14, oy: HIDE },
    focus(at('cat', 16), 0.62, 2150, 1080, { rx: 8, ry: 6 }),
    focus(at('cat', 86), 0.66, 2150, 1080, { rx: 6, ry: 3 }),
    close(at('live', 10), 1.4, CX),
    close(at('live', 104), 1.45, CX),
    close(at('ai', 8), 1.15, CX),
    close(at('rai', 6), 0.8, CX + 300, { rx: 5 }),
    close(at('rai', 96), 0.86, CX + 300, { rx: 4 }),
    close(at('portal', 8), 0.72, CX - 200, { rx: 7, ry: -4 }),
    close(at('portal', 90), 0.95, CX),
    close(at('media', 4), 1.15, CX),
    close(at('themes', 0), 1.15, CX),
    close(at('themes', 100), 1.2, CX),
    { f: at('cta', 14), s: 0.6, fx: CX, fy: 0, rx: 36, ry: 16, oy: HIDE },
    { f: DURATION, s: 0.6, fx: CX, fy: 0, rx: 36, ry: 16, oy: HIDE },
  ];
};
const camAt = (keys: Cam[], f: number): Cam => {
  for (let i = 1; i < keys.length; i++) {
    const a = keys[i - 1], b = keys[i];
    if (f <= b.f) {
      const k = ease(Math.max(0, Math.min(1, (f - a.f) / Math.max(1, b.f - a.f))));
      const r = { ...b };
      (Object.keys(b) as (keyof Cam)[]).forEach((key) => { r[key] = a[key] + (b[key] - a[key]) * k; });
      return r;
    }
  }
  return keys[keys.length - 1];
};

// --- Hình nền màn hình: các mảng màu mềm (tự vẽ) ---
const Wallpaper: React.FC = () => {
  const f = useCurrentFrame();
  const blob = (x: number, y: number, r: number, c: string) => (
    <div style={{ position: 'absolute', left: x - r, top: y - r, width: r * 2, height: r * 2, borderRadius: '50%',
      background: `radial-gradient(circle, ${c} 0%, ${c.replace(/[\d.]+\)$/, '0)')} 70%)` }} />
  );
  const d = Math.sin(f / 70) * 60;
  return (
    <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(160deg, #fbd9c0 0%, #f4a98c 30%, #c77aa8 62%, #5b5bb8 100%)', overflow: 'hidden' }}>
      {blob(400 + d, 300, 900, 'rgba(255,236,210,.85)')}
      {blob(2100 - d, 500, 1000, 'rgba(255,140,110,.55)')}
      {blob(1300, 1500 + d, 1100, 'rgba(90,80,200,.55)')}
      {blob(2400, 1500, 800, 'rgba(40,30,110,.5)')}
    </div>
  );
};

const Menubar: React.FC = () => (
  <div style={{ position: 'absolute', left: 0, right: 0, top: 0, height: 62, background: 'rgba(255,255,255,.28)', display: 'flex',
    justifyContent: 'space-between', alignItems: 'center', padding: '0 40px', font: `600 30px ${FONT}`, color: '#2a1f2e' }}>
    <span style={{ display: 'flex', gap: 44 }}><b>Finder</b><span>File</span><span>Edit</span><span>View</span><span>Go</span></span>
    <span style={{ display: 'flex', gap: 40 }}><span>Wed 10 Dec</span><span>9:41</span></span>
  </div>
);

const Window: React.FC<{ x: number; y: number; w: number; h: number; title: string; dark?: boolean; opacity?: number; children: React.ReactNode }> =
  ({ x, y, w, h, title, dark, opacity = 1, children }) => (
    <div style={{ position: 'absolute', left: x, top: y, width: w, height: h, borderRadius: 26, overflow: 'hidden', opacity,
      background: dark ? 'rgba(22,20,24,.94)' : 'rgba(255,255,255,.96)', boxShadow: '0 40px 90px rgba(30,10,40,.35), 0 0 0 1.5px rgba(0,0,0,.18)' }}>
      <div style={{ height: 64, display: 'flex', alignItems: 'center', padding: '0 26px', gap: 14, borderBottom: dark ? '1.5px solid #2c2a30' : '1.5px solid #e6e2dc' }}>
        {['#ff5f57', '#febc2e', '#28c840'].map((c) => <div key={c} style={{ width: 22, height: 22, borderRadius: 11, background: c }} />)}
        <div style={{ flex: 1, textAlign: 'center', marginRight: 110, font: `600 26px ${FONT}`, color: dark ? '#a9a4ad' : '#77716a' }}>{title}</div>
      </div>
      {children}
    </div>
  );

// Terminal có Claude Code đang chạy; nội dung đổi theo cảnh.
const Terminal: React.FC = () => {
  const f = useCurrentFrame();
  const typed = (s: string, a: number, cps = 1.4) => s.slice(0, Math.max(0, Math.floor((f - a) * cps)));
  const line = (t: React.ReactNode, k: number, c = '#e8e4ec') => <div style={{ color: c, whiteSpace: 'pre' }} key={k}>{t}</div>;
  const g = '#8fd18f', o = '#ff9b5c', m = '#8b8592';
  let body: React.ReactNode[];
  if (f < at('t2')) {
    const allowed = f >= at('perm', 76);
    const asked = f >= at('ask', 10), answered = f >= at('ask', 56);
    body = [
      line(<><span style={{ color: m }}>~/code/my-app</span> <span style={{ color: o }}>❯</span> claude</>, 0),
      line(<><span style={{ color: m }}>&gt;</span> add a /health endpoint and run the tests</>, 1, '#fff'),
      line(' ', 2),
      line(<><span style={{ color: o }}>⏺</span> I'll add the route, then build and test.</>, 3),
      line(<><span style={{ color: o }}>⏺</span> <b>Bash</b>(npm run build &amp;&amp; npm test)</>, 4),
      line(allowed ? <span style={{ color: g }}>  ⎿  ✓ 42 tests passed</span> : <span style={{ color: m }}>  ⎿  Waiting for permission…</span>, 5),
      ...(asked ? [line(' ', 6), line(<><span style={{ color: o }}>⏺</span> Which database should we use?</>, 7),
        line(answered ? <span style={{ color: g }}>  ⎿  SQLite</span> : <span style={{ color: m }}>  ⎿  Waiting for your answer…</span>, 8)] : []),
    ];
  } else {
    const cmd = 'roost live start "Deploy to prod" --progress 40';
    body = [
      line(<><span style={{ color: m }}>~/code/my-app</span> <span style={{ color: o }}>❯</span> {typed(cmd, at('live', -30), 2.2)}</>, 0),
      ...(f > at('live', 40) ? [line(<span style={{ color: g }}>✓ live activity started</span>, 1)] : []),
    ];
  }
  return (
    <Window x={850} y={400} w={850} h={760} title="my-app: claude" dark>
      <div style={{ padding: '26px 30px', font: `500 26px/1.6 ${MONO}` }}>{body}</div>
    </Window>
  );
};

// Trang web có đoạn code đang được chọn (cảnh Rái).
const Browser: React.FC<{ opacity: number }> = ({ opacity }) => (
  <Window x={1560} y={430} w={860} h={600} title="react.dev" opacity={opacity}>
    <div style={{ padding: '34px 44px', font: `500 30px/1.55 ${FONT}`, color: '#3a3530' }}>
      <div style={{ font: `800 46px ${FONT}`, color: C.ink, marginBottom: 18 }}>Fetching data in effects</div>
      <div>To load a user once when the page opens, pass an empty array:</div>
      <div style={{ marginTop: 22, padding: '18px 22px', borderRadius: 14, background: '#f3f1ee', font: `500 28px ${MONO}` }}>
        <span style={{ background: 'rgba(80,140,255,.35)', borderRadius: 4 }}>useEffect(() =&gt; {'{'} fetchUser() {'}'}, [])</span>
      </div>
    </div>
  </Window>
);

// --- Notch: viên đen lớn dần thành bảng / thẻ thật ---
const Notch: React.FC<{ img?: string; srcH?: number; crop?: { x: number; w: number }; open: number }> =
  ({ img, srcH = 384, crop = PANEL, open }) => {
    const w = interpolate(open, [0, 1], [310, crop.w * K]);
    const h = interpolate(open, [0, 1], [56, srcH * K]);
    const r = interpolate(open, [0, 1], [26, 40]);
    return (
      <div style={{ position: 'absolute', top: 0, left: CX - w / 2, width: w, height: h, background: '#000', borderRadius: `0 0 ${r}px ${r}px`,
        overflow: 'hidden', boxShadow: open > 0.05 ? '0 30px 70px rgba(20,0,30,.4)' : 'none', zIndex: 5 }}>
        {img && <Img src={ui(img)} style={{ position: 'absolute', left: -crop.x * K - (crop.w * K - w) / 2, top: 0, width: 1680 * K,
          opacity: interpolate(open, [0.55, 0.95], [0, 1], clamp) }} />}
      </div>
    );
  };
const useOpen = (dur: number, openAt = 6, closeAt?: number) => {
  const f = useCurrentFrame();
  const { fps } = useVideoConfig();
  const o = spring({ frame: f - openAt, fps, config: { damping: 15, mass: 0.8, stiffness: 120 } });
  const c = spring({ frame: f - (closeAt ?? dur - 10), fps, config: { damping: 20, stiffness: 180 } });
  return Math.max(0, o - c);
};
// Toạ độ trong ảnh chụp → toạ độ màn hình.
const P = (x: number, y: number, crop = PANEL): [number, number] => [CX - (crop.w * K) / 2 + (x - crop.x) * K, y * K];

// Con trỏ mũi tên kèm nhãn.
const Cursor: React.FC<{ a: number; b: number; from: [number, number]; to: [number, number]; click: number; label?: string; hideAt: number }> =
  ({ a, b, from, to, click, label, hideAt }) => {
    const f = useCurrentFrame();
    const k = interpolate(f, [a, b], [0, 1], { ...clamp, easing: ease });
    const x = from[0] + (to[0] - from[0]) * k, y = from[1] + (to[1] - from[1]) * k - Math.sin(k * Math.PI) * 90;
    const press = f >= click && f < click + 5 ? 0.85 : 1;
    const rip = interpolate(f, [click, click + 14], [0, 1], clamp);
    const op = interpolate(f, [a - 4, a + 4], [0, 1], clamp) * interpolate(f, [hideAt, hideAt + 8], [1, 0], clamp);
    return (
      <div style={{ position: 'absolute', left: x, top: y, opacity: op, zIndex: 30 }}>
        <div style={{ position: 'absolute', left: -34, top: -34, width: 68, height: 68, borderRadius: 34, border: '5px solid #fff',
          opacity: rip > 0 && rip < 1 ? 1 - rip : 0, transform: `scale(${0.6 + rip * 1.6})` }} />
        <svg width="54" height="70" viewBox="0 0 18 24" style={{ position: 'absolute', left: -6, top: -4, transform: `scale(${press})`, transformOrigin: '6px 4px',
          filter: 'drop-shadow(0 6px 10px rgba(0,0,0,.35))' }}>
          <path d="M2 1 L2 19 L6.5 15 L9.5 22 L12.5 20.7 L9.6 14 L15.5 14 Z" fill="#111" stroke="#fff" strokeWidth="1.6" strokeLinejoin="round" />
        </svg>
        {label && <div style={{ position: 'absolute', left: 44, top: 50, padding: '10px 20px', borderRadius: 30, background: C.accent, color: '#fff',
          font: `700 30px ${FONT}`, whiteSpace: 'nowrap', boxShadow: '0 8px 20px rgba(0,0,0,.25)' }}>{label}</div>}
      </div>
    );
  };

// --- Cảnh trong màn hình ---
const PermScene: React.FC<{ dur: number }> = ({ dur }) => {
  const open = useOpen(dur, 8, 110);
  const done = spring({ frame: useCurrentFrame() - 78, fps: FPS, config: { damping: 12, stiffness: 160 } });
  const allow = P(1334, 334), deny = P(1000, 334), right = P(1446, 334);
  return (
    <>
      <Notch img="standard-perm" srcH={382} open={open} />
      {open > 0.9 && <div style={{ position: 'absolute', zIndex: 6, left: deny[0], top: allow[1] - 32, width: right[0] - deny[0], height: 64, borderRadius: 32,
        background: C.ok, color: '#fff', font: `700 32px ${FONT}`, display: 'flex', alignItems: 'center', justifyContent: 'center',
        opacity: done, transform: `scale(${0.7 + done * 0.3})` }}>✓ Allowed</div>}
      <Cursor a={40} b={70} from={[CX + 700, 900]} to={allow} click={74} label="Allow" hideAt={92} />
    </>
  );
};

const AskScene: React.FC<{ dur: number }> = ({ dur }) => {
  const open = useOpen(dur);
  const pick = spring({ frame: useCurrentFrame() - 56, fps: FPS, config: { damping: 14, stiffness: 160 } });
  const [x0, y0] = P(846, 164), [x1, y1] = P(1390, 260);
  return (
    <>
      <Notch img="standard-ask" srcH={450} open={open} />
      {open > 0.9 && <div style={{ position: 'absolute', zIndex: 6, left: x0, top: y0, width: x1 - x0, height: y1 - y0, borderRadius: 18,
        border: `6px solid ${C.accent}`, opacity: pick, transform: `scale(${1.08 - pick * 0.08})` }} />}
      <Cursor a={26} b={50} from={[CX + 600, 800]} to={P(1118, 212)} click={54} label="SQLite" hideAt={72} />
    </>
  );
};

const CatScene: React.FC = () => {
  const f = useCurrentFrame();
  const stage = f < 34 ? 0 : f < 62 ? 1 : 2;
  const labels = ['Claude is thinking', 'Claude needs you', 'Claude is done!'];
  const colors = ['#4d8cff', '#ffad1f', C.ok];
  const bump = spring({ frame: f - [8, 34, 62][stage], fps: FPS, config: { damping: 10, stiffness: 200 } });
  return (
    <div style={{ position: 'absolute', left: 2150 - 210, top: 760, zIndex: 8, display: 'flex', justifyContent: 'center', width: 420 }}>
      <div style={{ padding: '16px 34px', borderRadius: 50, background: colors[stage], color: stage === 1 ? '#1a1206' : '#fff', font: `800 40px ${FONT}`,
        whiteSpace: 'nowrap', transform: `scale(${0.75 + bump * 0.25})`, boxShadow: '0 12px 30px rgba(0,0,0,.25)', opacity: interpolate(f, [6, 12], [0, 1], clamp) }}>
        {labels[stage]}
      </div>
    </div>
  );
};

// Mèo trên bàn phím: ở góc màn hình suốt video, đổi dáng theo Claude.
const DeskCat: React.FC = () => {
  const f = useCurrentFrame();
  const needs = (f >= at('perm') && f < at('perm', 76)) || (f >= at('ask', 10) && f < at('ask', 56)) || (f >= at('cat', 34) && f < at('cat', 62));
  const done = (f >= at('perm', 76) && f < at('ask', 10)) || (f >= at('ask', 56) && f < at('t2')) || (f >= at('cat', 62) && f < at('live'));
  const mood = needs ? 'pet-needs' : done ? 'pet-done' : 'pet-thinking';
  const size = 640;
  return (
    <div style={{ position: 'absolute', left: 2150 - size / 2, top: 1090 - size * 0.45, width: size, height: size * 640 / 720, zIndex: 4 }}>
      {['pet-needs', 'pet-done', 'pet-thinking'].map((n) => <Img key={n} src={ui(n)} style={{ position: 'absolute', inset: 0, width: '100%', opacity: n === mood ? 1 : 0 }} />)}
    </div>
  );
};

const LiveScene: React.FC<{ dur: number }> = ({ dur }) => {
  const f = useCurrentFrame();
  const open = useOpen(dur, 26, dur - 12);
  const card = f < 60 ? 'live-building' : f < 82 ? 'live-tests' : 'push-backup';
  const swap = spring({ frame: f - (f < 82 ? 60 : 82), fps: FPS, config: { damping: 14, stiffness: 200 } });
  const pulse = f >= 60 ? 1 + (1 - swap) * 0.04 : 1;
  return (
    <div style={{ position: 'absolute', inset: 0, transform: `scale(${pulse})`, transformOrigin: `${CX}px 0`, zIndex: 5 }}>
      <Notch img={card} srcH={214} crop={CARD} open={open} />
    </div>
  );
};

const PanelScene: React.FC<{ dur: number; img: string; srcH: number }> = ({ dur, img, srcH }) => <Notch img={img} srcH={srcH} open={useOpen(dur, 4)} />;

const RaiScene: React.FC<{ dur: number }> = ({ dur }) => {
  const f = useCurrentFrame();
  const open = useOpen(dur, 30);
  const lines: [number, number][] = [[160, 196], [196, 230]];
  const l0 = interpolate(f, [50, 70], [0, 1], clamp), l1 = interpolate(f, [70, 88], [0, 1], clamp);
  const [ax0] = P(416, 0), [ax1] = P(1400, 0);
  const keys = interpolate(f, [8, 14, 22, 28], [0, 1, 1, 0], clamp);
  return (
    <>
      <Browser opacity={interpolate(f, [0, 8, dur - 8, dur], [0, 1, 1, 0], clamp)} />
      <div style={{ position: 'absolute', left: 1800, top: 1090, zIndex: 9, display: 'flex', gap: 16, opacity: keys, transform: `scale(${0.8 + keys * 0.2})` }}>
        {['⌃', '⌥', 'R'].map((k) => <div key={k} style={{ width: 110, height: 110, borderRadius: 22, background: '#fff', color: C.ink, font: `700 56px ${FONT}`,
          display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 10px 0 #cfc8bd, 0 20px 40px rgba(0,0,0,.25)' }}>{k}</div>)}
      </div>
      <Notch img="standard-rai" srcH={518} open={open} />
      {open > 0.9 && lines.map(([y0, y1], i) => {
        const k = i ? l1 : l0;
        return <div key={i} style={{ position: 'absolute', zIndex: 6, top: y0 * K, height: (y1 - y0) * K, left: ax0 + (ax1 - ax0) * k, width: (ax1 - ax0) * (1 - k), background: '#000' }} />;
      })}
    </>
  );
};

// Portal: máy bay giấy từ iPhone bay vào notch, khay mở ra có file.
const PortalScene: React.FC<{ dur: number }> = ({ dur }) => {
  const f = useCurrentFrame();
  const open = useOpen(dur, 58);
  const k = interpolate(f, [22, 56], [0, 1], { ...clamp, easing: Easing.in(Easing.quad) });
  const x = interpolate(k, [0, 1], [760, CX]), y = interpolate(k, [0, 1], [1150, 30]) - Math.sin(k * Math.PI) * 260;
  const phone = spring({ frame: f - 2, fps: FPS, config: { damping: 14, stiffness: 110 } });
  const tap = interpolate(f, [16, 20, 24], [1, 0.94, 1], clamp);
  return (
    <>
      <div style={{ position: 'absolute', left: 560, top: 520, width: 400, height: 820, borderRadius: 64, background: '#111', zIndex: 7,
        boxShadow: '0 40px 90px rgba(0,0,0,.4), inset 0 0 0 4px #3a3a3e', transform: `translateY(${(1 - phone) * 900}px) rotate(-6deg)`,
        opacity: interpolate(f, [dur - 10, dur], [1, 0], clamp) }}>
        <div style={{ position: 'absolute', inset: 16, borderRadius: 50, overflow: 'hidden', background: '#f5f2ec' }}>
          <div style={{ position: 'absolute', left: 24, right: 24, top: 90, height: 360, borderRadius: 26, background: 'linear-gradient(140deg,#ffcf9e,#ff8a6a 45%,#8f5bd0)' }} />
          <div style={{ position: 'absolute', left: 24, right: 24, top: 480, font: `700 34px ${FONT}`, color: C.ink }}>IMG_2041.HEIC</div>
          <div style={{ position: 'absolute', left: 24, right: 24, top: 600, height: 96, borderRadius: 48, background: C.accent, color: '#fff',
            font: `700 34px ${FONT}`, display: 'flex', alignItems: 'center', justifyContent: 'center', transform: `scale(${tap})` }}>Send to Mac</div>
        </div>
      </div>
      {f >= 22 && f < 60 && (
        <svg width="140" height="140" viewBox="0 0 24 24" style={{ position: 'absolute', left: x - 70, top: y - 70, zIndex: 9,
          transform: `rotate(${-30 + k * 10}deg) scale(${1 - k * 0.5})`, filter: 'drop-shadow(0 10px 14px rgba(0,0,0,.3))' }}>
          <path d="M2 11 L22 3 L15 21 L11.5 13.5 Z" fill="#fff" stroke="#16130f" strokeWidth="0.9" strokeLinejoin="round" />
          <path d="M11.5 13.5 L22 3" stroke="#16130f" strokeWidth="0.9" />
        </svg>
      )}
      <Notch img="standard-tray" srcH={384} open={open} />
    </>
  );
};

const ThemeScene: React.FC<{ dur: number }> = ({ dur }) => {
  const f = useCurrentFrame();
  const open = useOpen(dur, 2);
  const themes = [['standard-media', 'Default'], ['pixel-media', 'Pixel 8-bit'], ['cassette-media', 'Cassette'], ['beret-media', 'Béret']];
  const step = 22;
  const i = Math.min(themes.length - 1, Math.floor(Math.max(0, f - 10) / step));
  const flip = spring({ frame: f - 10 - i * step, fps: FPS, config: { damping: 14, stiffness: 210 } });
  return (
    <>
      <div style={{ position: 'absolute', inset: 0, transform: `perspective(2400px) rotateX(${i ? (1 - flip) * -75 : 0}deg)`, transformOrigin: `${CX}px 0`, zIndex: 5 }}>
        <Notch img={themes[i][0]} srcH={384} open={open} />
      </div>
      <div style={{ position: 'absolute', left: CX - 300, width: 600, top: 384 * K + 50, display: 'flex', justifyContent: 'center', opacity: open, zIndex: 6 }}>
        <div style={{ padding: '16px 36px', borderRadius: 50, background: '#fff', color: C.ink, font: `800 40px ${FONT}`,
          boxShadow: '0 12px 30px rgba(0,0,0,.2)', transform: `scale(${0.85 + flip * 0.15})` }}>{themes[i][1]}</div>
      </div>
    </>
  );
};

// --- Màn hình MacBook trong không gian 3D ---
const Screen: React.FC<{ L: Layout; H: number }> = ({ L, H }) => {
  const f = useCurrentFrame();
  const c = camAt(camKeys(L, H), f);
  const seq = (k: Key) => ({ from: S[k][0], durationInFrames: S[k][1], layout: 'none' as const });
  return (
    <AbsoluteFill style={{ perspective: 2600, perspectiveOrigin: `50% ${L.topY}px` }}>
      <div style={{ position: 'absolute', left: 0, top: 0, width: SW, height: SH, transformOrigin: '0 0',
        transform: `translate(540px, ${L.topY + c.oy}px) rotateX(${c.rx}deg) rotateY(${c.ry}deg) scale(${c.s}) translate(${-c.fx}px, ${-c.fy}px)` }}>
        <div style={{ position: 'absolute', left: -36, top: -36, width: SW + 72, height: SH + 72, borderRadius: 70, background: '#0b0b0c',
          boxShadow: '0 0 0 3px #4d5056, 0 0 0 7px #c3c7cc, 0 0 0 9px #8d9197, 0 80px 160px rgba(60,30,10,.35)' }} />
        <div style={{ position: 'absolute', inset: 0, borderRadius: 36, overflow: 'hidden' }}>
          <Wallpaper />
          <Menubar />
          <Terminal />
          <DeskCat />
          <Notch open={0} />
          <Sequence {...seq('perm')}><PermScene dur={S.perm[1]} /></Sequence>
          <Sequence {...seq('ask')}><AskScene dur={S.ask[1]} /></Sequence>
          <Sequence {...seq('cat')}><CatScene /></Sequence>
          <Sequence {...seq('live')}><LiveScene dur={S.live[1]} /></Sequence>
          <Sequence {...seq('ai')}><PanelScene dur={S.ai[1]} img="standard-ai" srcH={384} /></Sequence>
          <Sequence {...seq('rai')}><RaiScene dur={S.rai[1]} /></Sequence>
          <Sequence {...seq('portal')}><PortalScene dur={S.portal[1]} /></Sequence>
          <Sequence {...seq('media')}><PanelScene dur={S.media[1]} img="standard-media" srcH={384} /></Sequence>
          <Sequence {...seq('tray')}><PanelScene dur={S.tray[1]} img="standard-tray" srcH={384} /></Sequence>
          <Sequence {...seq('themes')}><ThemeScene dur={S.themes[1]} /></Sequence>
        </div>
      </div>
    </AbsoluteFill>
  );
};

const Cta: React.FC<{ H: number }> = ({ H }) => {
  const f = useCurrentFrame();
  const sp = (d: number, cfg = { damping: 14, mass: 0.7, stiffness: 140 }) => spring({ frame: f - d, fps: FPS, config: cfg });
  const icon = sp(10, { damping: 11, mass: 0.8, stiffness: 120 });
  const t = [sp(18), sp(28), sp(38), sp(48)];
  const cy = H / 2 - 140;
  const rise = (k: number) => ({ opacity: k, transform: `translateY(${(1 - k) * 50}px)` });
  return (
    <AbsoluteFill style={{ alignItems: 'center' }}>
      <Img src={staticFile('icon.png')} style={{ position: 'absolute', top: cy - 330, width: 250, height: 250, transform: `scale(${icon}) rotate(${(1 - icon) * -16}deg)` }} />
      <div style={{ position: 'absolute', top: cy - 60, font: `800 170px ${FONT}`, letterSpacing: -7, color: C.ink, ...rise(t[0]) }}>Roost</div>
      <div style={{ position: 'absolute', top: cy + 150, font: `600 48px ${FONT}`, color: C.mute, ...rise(t[1]) }}>Your notch, finally useful.</div>
      <div style={{ position: 'absolute', top: cy + 260, padding: '16px 36px', borderRadius: 50, background: C.ink, color: '#fff', font: `700 40px ${FONT}`, ...rise(t[2]) }}>
        Free and open source
      </div>
      <div style={{ position: 'absolute', top: cy + 400, textAlign: 'center', ...rise(t[3]) }}>
        <div style={{ font: `800 60px ${FONT}`, color: C.accent }}>getroost.site</div>
        <div style={{ marginTop: 18, font: `500 29px ${MONO}`, color: C.mute }}>brew install --cask letoan1/tap/roost</div>
      </div>
    </AbsoluteFill>
  );
};

const Background: React.FC = () => {
  const f = useCurrentFrame();
  const x = 50 + Math.sin(f / 80) * 18, y = 30 + Math.cos(f / 100) * 10;
  return (
    <AbsoluteFill style={{ background: `radial-gradient(900px 700px at ${x}% ${y}%, rgba(255,180,120,.35), rgba(255,180,120,0) 70%), ${C.paper}` }}>
      <AbsoluteFill style={{ backgroundImage: 'radial-gradient(rgba(40,30,20,.09) 1.3px, transparent 1.5px)', backgroundSize: '30px 30px' }} />
    </AbsoluteFill>
  );
};

const CAPTIONS: [Key, string][] = [
  ['intro', 'Meet [Roost].'],
  ['perm', 'Approve Claude Code|right from the [notch].'],
  ['ask', 'Answer its|[questions] too.'],
  ['cat', 'It [reacts] to|what Claude does.'],
  ['live', 'Long jobs, live|[on the notch].'],
  ['ai', 'Claude and Codex limits|[at a glance].'],
  ['rai', 'Select any text,|[ask Claude].'],
  ['portal', 'Send files|from your [iPhone].'],
  ['media', 'Music and|your [calendar].'],
  ['tray', 'Drop files|[on the notch].'],
  ['themes', 'Four looks.|[Pick yours].'],
];

export const Promo: React.FC<{ tall: boolean }> = ({ tall }) => {
  const { height: H } = useVideoConfig();
  const L = layoutFor(tall);
  const seq = (k: Key) => ({ from: S[k][0], durationInFrames: S[k][1] });
  return (
    <AbsoluteFill style={{ fontFamily: FONT }}>
      <Background />
      <Audio src={staticFile('music.mp3')} volume={(f) => interpolate(f, [0, 12, DURATION - 40, DURATION], [0, 0.75, 0.75, 0], clamp)} />
      <Sequence {...seq('t1')}><BigText text="Your MacBook notch|is [wasted space]." L={L} dur={S.t1[1]} H={H} /></Sequence>
      <Sequence {...seq('t2')}><BigText text="And yes,|there's a [cat]." L={L} dur={S.t2[1]} H={H} /></Sequence>
      <Screen L={L} H={H} />
      {CAPTIONS.map(([k, t]) => <Sequence key={k} {...seq(k)}><Caption text={t} L={L} dur={S[k][1]} /></Sequence>)}
      <Sequence {...seq('cta')}><Cta H={H} /></Sequence>
    </AbsoluteFill>
  );
};
