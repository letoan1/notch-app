import React from 'react';
import { AbsoluteFill, Audio, Composition, staticFile } from 'remotion';
import { BAR, BEAT, Crop, q, useF } from './GuideCut';
import { M } from './Real';
import { FONT, VIOLET } from './Exploded';
import { Seg } from './Anatomy';
import { AppIcon, FileIcon, Line, Notch, Panel, Thrown, gulp, k01, openK } from './Versus';

// Một notch ở giữa: mỗi cảnh ném vài thứ vào notch theo phách, notch nuốt từng cái rồi mở ra bảng thật đúng phách mạnh.
// Khung logic 30 fps (useF), xuất 60 fps; drop của bài rơi đúng lúc notch mở lần đầu (ô nhịp 2).

const W = 1920, H = 1080, Z = 1160 / 1184, CX = 960, HIT = 12, Y0 = 560;
const FULL: Crop = { x: 1112, y: 0, w: 1184, h: 380 };
const A2 = 2 * BAR, A3 = 4 * BAR, END = 6 * BAR;
// mỗi cảnh: lúc hiện đồ, các phách đồ chạm notch, lúc mở, lúc đóng
const MUSIC = { show: BAR + 4, hits: [A2 - 2 * BEAT, A2 - BEAT], open: A2, shut: A3 - 14 };
const FILES = { show: A3 - 2, hits: [A3 + 2 * BEAT, A3 + 2.5 * BEAT, A3 + 3 * BEAT], open: A3 + 4 * BEAT, shut: END - 14 };
const musicSegs: Seg[] = [{ at: 0, src: 190.0, rate: 0 }, { at: MUSIC.open + 10, src: 190.0, rate: 0.5 }, { at: MUSIC.open + 10 + 1.15 * 60, src: 191.15, rate: 0 }];
const row = (n: number) => Array.from({ length: n }, (_, i) => CX + (i - (n - 1) / 2) * 300);

const SoloFilm: React.FC = () => {
  const f = useF();
  const kM = openK(f, MUSIC.open, MUSIC.shut), kF = openK(f, FILES.open, FILES.shut), kR = Math.max(kM, kF);
  const art = f < MUSIC.shut ? 0 : k01((f - MUSIC.shut - 10) / 6);
  const g = [...MUSIC.hits, ...FILES.hits].reduce((a, t) => a + gulp(f, t), 0);
  const throwIn = (sc: typeof MUSIC, items: React.ReactNode[]) => {
    const xs = row(items.length);
    return items.map((el, i) => (
      <Thrown key={i} cx={CX} x0={xs[i]} y0={Y0} z={Z} at={sc.show + i * 3} throwAt={sc.hits[i] - HIT} eaten>{el}</Thrown>
    ));
  };
  return (
    <AbsoluteFill style={{ fontFamily: FONT, background: '#eef0f3', overflow: 'hidden' }}>
      <Audio src={staticFile('versus-test-music.m4a')} />
      <Audio src={staticFile('solo-test-sfx.m4a')} volume={0.75} />
      <AbsoluteFill style={{ backgroundImage: 'radial-gradient(rgba(29,29,31,.10) 1.4px, transparent 1.6px)', backgroundSize: '36px 36px', backgroundPosition: '18px 18px' }} />

      <Line t="Notch trên MacBook," at={6} outAt={BAR - 8} size={104} top={400} />
      <Line t="đừng để trống." at={6 + 1.5 * BEAT} outAt={BAR - 6} size={110} color={VIOLET} top={530} />

      <Line t="Cho nó nghe nhạc." at={BAR + 2} outAt={A3 - 10} size={96} top={810} />
      {throwIn(MUSIC, [<AppIcon name="spotify" />, <AppIcon name="music" />])}

      <Line t="Giữ hộ vài tệp." at={A3 + 2} outAt={END - 10} size={96} top={810} />
      {throwIn(FILES, [<FileIcon n="notes.txt" i="txt" />, <FileIcon n="ideas.txt" i="txt" />, <FileIcon n="anh-1.png" i="png" />])}

      <Panel cx={CX} z={Z} c={FULL} segs={musicSegs} k={kM} />
      <Panel cx={CX} z={Z} c={FULL} segs={[{ at: 0, src: 169.6, rate: 0 }]} masks={M.tray} k={kF} />
      {kR < 0.25 && <div style={{ opacity: k01(1 - kR * 4) }}><Notch cx={CX} z={Z} art={art} g={g} /></div>}
    </AbsoluteFill>
  );
};
export const SoloCompositions = () => (
  <Composition id="SoloTest" component={SoloFilm} durationInFrames={q(END + 8)} fps={60} width={W} height={H} />
);
void H;
