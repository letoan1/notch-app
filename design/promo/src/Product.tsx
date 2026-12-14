import React from 'react';
import { HV, V, VS, vv } from './layout';
import { T } from './lang';
import { AbsoluteFill, Audio, Composition, Easing, Sequence, interpolate, spring, staticFile } from 'remotion';
import { Thumb169, Thumb916 } from './Thumb';
import { BEAT, C, Crop, Slot, clamp, lerp, q, soft, useF } from './GuideCut';
import { M } from './Real';
import { FONT, MONO, VIOLET, base } from './Exploded';
import { Anatomy, FULL, Intro, PERM, Seg, Spec } from './Anatomy';
import { Cap } from './Kinetic';
import { CHIP_SRC, CatScene, FaceScene, MOSAIC_BEATS, MosaicScene, MusicScene2, OUTRO_BEATS, OutroOrbit, TeamScene, UsageScene2, WALL_BEATS, WallScene } from './Scenes2';
import { CropView } from './Gate';
import { CountScene, GRID_SRC, OutroBuild, OutroDrop, OutroLoop } from './Outros';
import { FileIcon, Notch, Panel, Thrown, gulp, k01, openK } from './Versus';

// Video giới thiệu kiểu ra mắt sản phẩm: mỗi đoạn một cách chuyển động (icon xoáy vào notch, ném đồ vào notch,
// máy quay đẩy vào chi tiết, thẻ lật, lệnh gõ trong terminal, ô số bật ra, tách lớp 3D, lưới tính năng, cắt nhanh theo phách, tháp).
// Notch luôn là điểm neo: bảng nào cũng mở ra từ notch và đóng về notch. Khung logic 30 fps (useF), xuất 60 fps.
// Nhạc Stylish Funk (AtlasAudio, Pixabay), 100 BPM, cắt ở public/product-music.m4a: bài ô 6–17 rồi 16–hết (lặp hai ô 16–17 của cùng một câu nhạc, phim 104 phách).
// Theo video: drop ở ô 2 (notch mở nhạc), đoạn chính tới ô 20, đoạn kết êm 20–24 (bảng tràn ra từ notch, chữ tổng kết, rút về notch), ô 24 hợp âm cuối ngân dài: biểu tượng rơi ra.
// Mỗi cảnh tính bằng phách (BEAT 18 khung logic); chỉ chạy đúng nhịp qua entry src/index-product.ts.

const W = 1920, H = 1080, PS = 1160 / 1184, NZ = 1.1, CX = 960, HIT = 12, fps = 30;
const fr = (src: number): Seg[] => [{ at: 0, src, rate: 0 }];
const NotchArt: React.FC<{ k?: number; g?: number }> = ({ k = 1, g = 0 }) =>
  k <= 0 ? null : <div style={{ position: 'absolute', inset: 0, opacity: k }}><Notch cx={CX} z={NZ} art={1} g={g} /></div>;
// máy quay đẩy vào một điểm (p: 0 → 1), không trượt liên tục cả video
const Cam: React.FC<{ p: number; S: number; fx: number; fy: number; children: React.ReactNode }> = ({ p, S, fx, fy, children }) => {
  const s = lerp(1, S, p), X = lerp(fx, CX, p), Y = lerp(fy, H / 2, p);
  return <AbsoluteFill style={{ transformOrigin: '0 0', transform: `translate(${X - fx * s}px, ${Y - fy * s}px) scale(${s})` }}>{children}</AbsoluteFill>;
};
// tâm (px khung) của một vùng nguồn khi bảng rộng 1184 nguồn đang mở ở đầu khung
const inPanel = (x: number, y: number) => [CX - 580 + (x - 1112) * PS, y * PS];
// bay về notch: p 0 → 1
const home = (x: number, y: number, p: number) => ({ x: lerp(x, CX, p), y: lerp(y, 50, p), s: 1 - 0.9 * p, op: 1 - interpolate(p, [0.8, 1], [0, 1], clamp) });

// ---------- Tệp: ném tệp vào notch theo nửa phách, notch mở ra khay, rồi kéo một tệp ra ----------
const FilesScene: React.FC = () => {
  const f = useF(), E = 6 * BEAT;
  const hits = [1.5 * BEAT, 2 * BEAT, 2.5 * BEAT], tOut = 4 * BEAT;
  const k = openK(f, 3 * BEAT, E - 12);
  const g = hits.reduce((a, t) => a + gulp(f, t), 0);
  const items = [<FileIcon n="notes.txt" i="txt" />, <FileIcon n="ideas.txt" i="txt" />, <FileIcon n={T("anh-1.png", "photo-1.png")} i="png" />];
  const pull = spring({ frame: f - tOut, fps, config: { damping: 14, stiffness: 120 } });
  const [sx0, sy0] = inPanel(1240, 215);
  const ox = lerp(sx0, vv(640, 700), pull), oy = lerp(sy0 + 18, vv(600, 760), pull);
  const outOp = f < tOut ? 0 : k01((f - tOut) / 3) * (1 - interpolate(f, [E - 10, E - 2], [0, 1], clamp));
  return (
    <AbsoluteFill>
      <Cap kind="pop" a={T("Kéo tệp vào notch,", "Drop files into the notch,")} b={T("lấy ra lúc cần.", "grab them when you need them.")} at={4} bAt={tOut + 2} outAt={E - 12} top={800} vTop={1000} size={80} />
      {items.map((el, i) => <Thrown key={i} cx={CX} x0={[660, 960, 1260][i]} y0={vv(560, 720)} z={NZ} at={i * 2} throwAt={hits[i] - HIT} eaten>{el}</Thrown>)}
      <Panel cx={CX} z={PS} nz={NZ} c={FULL} segs={fr(169.6)} masks={M.tray} k={k} />
      <NotchArt k={k01(1 - k * 4)} g={g} />
      {outOp > 0 && (
        <div style={{ position: 'absolute', left: ox, top: oy, opacity: outOp, transform: `translate(-50%, -50%) rotate(${lerp(0, -6, pull)}deg) scale(${lerp(0.5, 1, pull)})` }}>
          <FileIcon n="notes.txt" i="txt" />
        </div>
      )}
    </AbsoluteFill>
  );
};

// ---------- Giao diện: bốn giao diện lật xuống từ notch như thẻ rolodex ----------
const THEMES: { c: Crop; src: number; n: string }[] = [
  { c: { x: 1112, y: 0, w: 1184, h: 380 }, src: 190.8, n: T('MẶC ĐỊNH', 'DEFAULT') },
  { c: { x: 1111, y: 0, w: 1190, h: 385 }, src: 195.05, n: 'PIXEL 8-BIT' },
  { c: { x: 1116, y: 0, w: 1176, h: 388 }, src: 199.75, n: 'CASSETTE' },
  { c: { x: 1115, y: 0, w: 1180, h: 380 }, src: 202.82, n: 'BÉRET' },
];
const ThemesScene: React.FC = () => {
  const f = useF(), E = 6 * BEAT;
  const flips = [0, 1.5 * BEAT, 2.5 * BEAT, 3.5 * BEAT];
  const k = openK(f, 0, E - 12);
  const GW = 1184 * PS, GH = 380 * PS;
  const sx = lerp((568 * NZ) / GW, 1, k), sy = lerp((73 * NZ) / GH, 1, k);
  // lúc đóng: lớp thẻ giữ nguyên độ đục và tối dần sang đen, để bảng Mặc định bên dưới không lộ ra thành hình chồng
  const a = k01((k - 0.45) / 0.4), closing = f >= E - 12, top = THEMES[3].c;
  return (
    <AbsoluteFill>
      <Cap kind="outline" a={T("Một notch,", "One notch,")} b={T("bốn giao diện.", "four looks.")} at={6} outAt={E - 12} top={560} vTop={640} size={90} />
      <Panel cx={CX} z={PS} nz={NZ} c={THEMES[0].c} segs={fr(THEMES[0].src)} k={k} />
      {k > 0.001 && a > 0 && (
        <div style={{ position: 'absolute', left: CX - GW / 2, top: 0, width: GW, height: GH, transformOrigin: '50% 0', transform: `scale(${sx}, ${sy})`,
          perspective: 1400, perspectiveOrigin: '50% 0', opacity: closing ? 1 : a }}>
          {THEMES.slice(1).map((t, j) => {
            const i = j + 1;
            if (f < flips[i]) return null;
            const e = spring({ frame: f - flips[i], fps, config: { damping: 15, stiffness: 170 } });
            const w = t.c.w * PS;
            return (
              <div key={i} style={{ position: 'absolute', left: (GW - w) / 2, top: 0, transformOrigin: '50% 0', transform: `rotateX(${(1 - e) * 100}deg)` }}>
                <CropView c={t.c} segs={fr(t.src)} s={PS} r="0 0 34px 34px" />
                <div style={{ position: 'absolute', inset: 0, background: '#000', opacity: k01(1 - e) * 0.6, borderRadius: '0 0 34px 34px' }} />
              </div>
            );
          })}
          {closing && <div style={{ position: 'absolute', left: (GW - top.w * PS) / 2, top: 0, width: top.w * PS, height: top.h * PS, background: '#000', opacity: 1 - a, borderRadius: '0 0 34px 34px' }} />}
        </div>
      )}
      <NotchArt k={k01(1 - k * 4)} />
      <div style={{ position: 'absolute', left: 0, right: 0, top: 412, height: 40, opacity: k01((k - 0.6) / 0.4) }}>
        {THEMES.map((t, i) => (
          <div key={i} style={{ position: 'absolute', left: 0, right: 0, display: 'flex', justifyContent: 'center', font: `600 26px ${MONO}`, letterSpacing: '0.18em', whiteSpace: 'pre' }}>
            <Slot w={`0${i + 1}  ${t.n}`} at={flips[i] + (i ? 3 : 10)} outAt={i < 3 ? flips[i + 1] - 8 : E - 16} color={VIOLET} />
          </div>
        ))}
      </div>
    </AbsoluteFill>
  );
};

// ---------- Script: gõ lệnh roost push, Enter, notch thả thẻ tiến độ xuống ----------
const CMD = [{ t: 'roost push ', c: C.ink }, { t: '"Deploy to prod"', c: VIOLET }, { t: ' --progress 0.3', c: '#8a8a90' }];
const CMD_LEN = CMD.reduce((a, x) => a + x.t.length, 0);
const DeployScene: React.FC = () => {
  const f = useF(), E = 6 * BEAT, enter = 3 * BEAT;
  let n = Math.floor(interpolate(f, [3, enter - 8], [0, CMD_LEN], clamp));
  const parts = CMD.map((x) => { const s = x.t.slice(0, Math.max(0, n)); n -= x.t.length; return { ...x, t: s }; });
  const k = openK(f, enter, E - 12);
  const mv = soft(interpolate(f, [enter, enter + 12], [0, 1], clamp));
  const bump = Math.sin(Math.PI * interpolate(f, [enter - 2, enter + 4], [0, 1], clamp));
  const caret = f < enter && Math.floor(f / 7) % 2 === 0;
  const pillOp = interpolate(f, [0, 4, E - 16, E - 6], [0, 1, 1, 0], clamp);
  const prog = lerp(0.3, 1, Easing.bezier(0.45, 0, 0.25, 1)(interpolate(f, [enter + 4, E - 14], [0, 1], clamp)));
  return (
    <AbsoluteFill>
      <div style={{ position: 'absolute', left: CX, top: lerp(vv(520, 760), vv(880, 1060), mv), opacity: pillOp, transform: `translate(-50%, -50%) scale(${lerp(1, 0.78, mv) * (1 - 0.03 * bump)})`,
        background: '#fff', borderRadius: 22, padding: '30px 44px', boxShadow: '0 22px 50px rgba(20,14,40,.12), 0 0 0 1px rgba(20,14,40,.06)', whiteSpace: 'pre', font: `500 42px ${MONO}` }}>
        <span style={{ color: '#b0b0b6' }}>$ </span>
        {parts.map((x, i) => <span key={i} style={{ color: x.c }}>{x.t}</span>)}
        <span style={{ color: VIOLET, opacity: caret ? 1 : 0 }}>▍</span>
      </div>
      <Cap kind="chars" a={T("Script chạy tới đâu,", "Your script runs,")} b={T("notch báo tới đó.", "the notch keeps up.")} at={enter + 4} outAt={E - 12} top={440} vTop={470} size={80} />
      <Panel cx={CX} z={vv(1.12, 1.2)} nz={NZ} c={{ x: 1312, y: 0, w: 784, h: 213 }} segs={[{ at: 0, src: 91.5, rate: 0 }, { at: enter + 10, src: 91.5, rate: 1 }, { at: enter + 1.5 * BEAT, src: 94.0, rate: 1 }]} k={k}>
        {/* vạch tiến độ vẽ lại để chạy mượt (bản quay nhảy từ 30% lên 80%), đúng vị trí, cỡ và màu trong bản quay */}
        <div style={{ position: 'absolute', left: 1445, top: 170, width: 599, height: 10, borderRadius: 5, background: '#262626', overflow: 'hidden' }}>
          <div style={{ width: `${100 * prog}%`, height: '100%', borderRadius: 5, background: '#5aa8fd' }} />
        </div>
      </Panel>
      <NotchArt k={k01(1 - k * 4)} />
    </AbsoluteFill>
  );
};

// ---------- Máy: sáu ô số liệu nhấc khỏi bảng, xếp thành lưới lớn, rồi bay về notch ----------
const TILES: Crop[] = [
  { x: 1170, y: 95, w: 340, h: 115 }, { x: 1535, y: 95, w: 340, h: 115 }, { x: 1898, y: 95, w: 365, h: 115 },
  { x: 1170, y: 230, w: 340, h: 115 }, { x: 1535, y: 230, w: 340, h: 115 }, { x: 1898, y: 230, w: 365, h: 115 },
];
const VitalsScene: React.FC = () => {
  const f = useF(), E = 6 * BEAT, lift = 1.5 * BEAT, back = E - 22, TS = vv(1.1, 1.12), GAP = 28;
  const k = openK(f, 0, E - 12);
  const segs: Seg[] = [{ at: 0, src: 139.3, rate: 0 }, { at: lift, src: 139.3, rate: 1 }, { at: lift + 69, src: 141.6, rate: 0 }];
  const hP = interpolate(f, [lift, lift + 12], [380, 82], { ...clamp, easing: soft });
  const rowW = (TILES[0].w + TILES[1].w + TILES[2].w) * TS + 2 * GAP;
  return (
    <AbsoluteFill>
      <Cap kind="marker" a={T("Cả máy Mac,", "Your whole Mac,")} b={T("trong một cái liếc.", "at a glance.")} at={lift + 6} outAt={E - 12} top={810} vTop={960} size={76} />
      <Panel cx={CX} z={PS} nz={NZ} c={FULL} h={hP} segs={segs} k={k} />
      {f >= lift && TILES.map((c, i) => {
        const col = i % 3, row = Math.floor(i / 3);
        const [x0, y0] = inPanel(c.x + c.w / 2, c.y + c.h / 2);
        const left = CX - rowW / 2 + TILES.slice(0, col).reduce((a, t) => a + t.w * TS + GAP, 0);
        const x1 = left + (c.w * TS) / 2, y1 = vv(470, 600) + row * (115 * TS + GAP);
        const e = spring({ frame: f - lift - i * 2, fps, config: { damping: 15, stiffness: 120 } });
        let x = lerp(x0, x1, e), y = lerp(y0, y1, e), s = lerp(PS / TS, 1, e), op = 1;
        const p = Easing.in(Easing.cubic)(interpolate(f, [back + i * 1.5, back + i * 1.5 + 10], [0, 1], clamp));
        if (p > 0) { const h2 = home(x, y, p); x = h2.x; y = h2.y; s *= h2.s; op = h2.op; }
        if (op <= 0.001) return null;
        return (
          <div key={i} style={{ position: 'absolute', left: x, top: y, opacity: op, transform: `translate(-50%, -50%) scale(${s})`, filter: e > 0.05 ? `drop-shadow(0 ${18 * e}px ${28 * e}px rgba(20,14,40,.25))` : undefined }}>
            <CropView c={c} segs={segs} s={TS} r={20} />
          </div>
        );
      })}
      <NotchArt k={k01(1 - k * 4)} />
    </AbsoluteFill>
  );
};

// ---------- Duyệt quyền Claude Code: tách lớp 3D trong mười bốn phách; ba nhãn hiện cách nhau một phách rồi đứng yên
// khoảng ba giây cho kịp đọc, bấm Allow lúc nhãn cuối (một chạm để duyệt) đã hiện ----------
// 12 phách: thẻ phẳng kèm câu hỏi tới phách 3, nghiêng và tách lớp, ba nhãn ở phách 4,5 / 5,5 / 6,5, bấm Allow ở phách 7,
// gộp lại ở phách 9, đóng về notch ở phách 10,5
const PERM3: Spec = {
  ...PERM, bars: 3, iso: 3 * BEAT, lbl: 4.5 * BEAT, head: undefined,
  segs: [{ at: 0, src: 38.7, rate: 0 }, { at: 5.5 * BEAT, src: 38.7, rate: 0.5 }, { at: 5.5 * BEAT + ((39.32 - 38.7) / 0.5) * 30, src: 39.32, rate: 0 }],
  clicks: [{ at: 5.5 * BEAT + 27, x: 2200, y: 333 }],
  layers: PERM.layers.map((L, i) => (i === 0 ? { ...L, label: undefined } : { ...L, label: L.label && { ...L.label, n: `0${i}` } })),
  ...(V ? { scale: 0.7, gx: 930, gy: 620, vert: true } : {}),
};

// ---------- Ghép ----------
// độ dài từng cảnh tính bằng phách: 8 + 9 × 6 + 12 + 8 + 12 + 10 = 104 phách (26 ô nhịp, 62,4 giây); hợp âm cuối của nhạc rơi đúng phách 94, lúc notch mở thẻ kết
type Part = { beats: number; el: React.ReactNode };
const PARTS: Part[] = [
  { beats: 8, el: <Intro cap={<Cap kind="chars" a={T("Notch trên MacBook,", "That MacBook notch?")} b={T("đừng để trống.", "Put it to work.")} at={6} top={650} vTop={1250} size={92} />} /> },
  { beats: 6, el: <MusicScene2 /> },
  { beats: 6, el: <FilesScene /> },
  { beats: 6, el: <TeamScene /> },
  { beats: 6, el: <ThemesScene /> },
  { beats: 6, el: <DeployScene /> },
  { beats: 6, el: <VitalsScene /> },
  { beats: 12, el: <Anatomy sp={PERM3} /> },
  { beats: 6, el: <UsageScene2 /> },
  { beats: 6, el: <CatScene /> },
  { beats: 6, el: <FaceScene /> },
  // đoạn cuối (bản v9): chip bóc nhãn còn icon, icon bay vào tường bảng thật, tường dồn thành chữ Roost ghép ô, logo rơi khỏi notch
  { beats: WALL_BEATS, el: <WallScene peel /> },
  { beats: MOSAIC_BEATS, el: <MosaicScene word from={CHIP_SRC} /> },
  { beats: OUTRO_BEATS, el: <OutroBuild formed /> },
];
const STARTS = PARTS.reduce<number[]>((a, p, i) => [...a, i ? a[i - 1] + PARTS[i - 1].beats * BEAT : 0], []);
export const PRODUCT_STARTS = STARTS;
export const PRODUCT_DURATION = STARTS[STARTS.length - 1] + PARTS[PARTS.length - 1].beats * BEAT;

// alt: thay cảnh theo chỉ số trong PARTS (dùng cho các bản thử)
const ProductFilm: React.FC<{ alt?: Record<number, React.ReactNode> }> = ({ alt }) => (
  <AbsoluteFill style={{ fontFamily: FONT, background: '#eef0f3', overflow: 'hidden' }}>
    <Audio src={staticFile('product-music.m4a')} />
    <Audio src={staticFile('product2-sfx.m4a')} volume={0.7} />
    <AbsoluteFill style={{ backgroundImage: 'radial-gradient(rgba(29,29,31,.10) 1.4px, transparent 1.6px)', backgroundSize: '36px 36px', backgroundPosition: '18px 18px' }} />
    {PARTS.map((p, i) => <Sequence key={i} from={q(STARTS[i])} durationInFrames={q(p.beats * BEAT)}>{alt?.[i] ?? p.el}</Sequence>)}
  </AbsoluteFill>
);
// bản dọc: sân khấu 1920 × HV thu VS lần, lấy giữa; dải viền màn hình đen ở trên (notch treo từ đó) đẩy cả cảnh xuống giữa khung
const BEZEL = 140;
const ProductFilm916: React.FC = () => (
  <AbsoluteFill style={{ background: '#eef0f3', overflow: 'hidden' }}>
    <div style={{ position: 'absolute', left: 540 - CX * VS, top: BEZEL, width: W, height: HV, transformOrigin: '0 0', transform: `scale(${VS})` }}>
      <ProductFilm />
    </div>
    <div style={{ position: 'absolute', left: 0, top: 0, width: 1080, height: BEZEL + 1, background: '#000' }} />
  </AbsoluteFill>
);
export const ProductCompositions = () => (V
  ? <>
    <Composition id="Product916" component={ProductFilm916} durationInFrames={q(PRODUCT_DURATION)} fps={60} width={1080} height={1920} />
    <Composition id="Thumb916" component={Thumb916} durationInFrames={1} fps={60} width={1080} height={1920} />
  </>
  : <>
    <Composition id="Product169" component={ProductFilm} durationInFrames={q(PRODUCT_DURATION)} fps={60} width={W} height={H} />
    <Composition id="Thumb169" component={Thumb169} durationInFrames={1} fps={60} width={W} height={H} />
    {[OutroDrop, OutroBuild, OutroLoop].map((O, i) => (
      <Composition key={i} id={`OutroTest${i + 1}`} component={() => <ProductFilm alt={{ 13: <O /> }} />} durationInFrames={q(PRODUCT_DURATION)} fps={60} width={W} height={H} />
    ))}
    {[
      { 12: <MosaicScene word />, 13: <OutroBuild formed /> },
      { 11: <WallScene peel />, 12: <MosaicScene word from={CHIP_SRC} />, 13: <OutroBuild formed /> },
      { 11: <CountScene />, 12: <MosaicScene word from={GRID_SRC} />, 13: <OutroBuild formed /> },
    ].map((alt, i) => (
      <Composition key={`p${i}`} id={`PreTest${'ABC'[i]}`} component={() => <ProductFilm alt={alt} />} durationInFrames={q(PRODUCT_DURATION)} fps={60} width={W} height={H} />
    ))}
  </>
);
