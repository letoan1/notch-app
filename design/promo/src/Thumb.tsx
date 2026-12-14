import React from 'react';
import { AbsoluteFill, Img, staticFile } from 'remotion';
import { C } from './GuideCut';
import { FONT, VIOLET, base } from './Exploded';
import { FULL, Seg } from './Anatomy';
import { Panel } from './Versus';
import { T } from './lang';

// Ảnh bìa (thumbnail) của video ra mắt: notch mở bảng nhạc thật, câu mở đầu thật to, biểu tượng Roost, icon tính năng hai bên.
// Bản ngang 16:9 (YouTube, Reddit) và bản dọc 9:16 (ảnh bìa TikTok: chữ chính nằm trong vùng 3:4 ở giữa).
const PS = 1160 / 1184, NZ = 1.1, CX = 960;
const SEGS: Seg[] = [{ at: 0, src: 190.9, rate: 0 }];
const Dots: React.FC = () => (
  <AbsoluteFill style={{ backgroundImage: 'radial-gradient(rgba(29,29,31,.10) 1.4px, transparent 1.6px)', backgroundSize: '36px 36px', backgroundPosition: '18px 18px' }} />
);
const Icon: React.FC<{ id: string; x: number; y: number; s: number; r: number }> = ({ id, x, y, s, r }) => (
  <Img src={staticFile(`feat/${id}.png`)} style={{ position: 'absolute', left: x - s / 2, top: y - s / 2, width: s, height: s, borderRadius: s * 0.225,
    transform: `rotate(${r}deg)`, boxShadow: '0 18px 40px rgba(20,14,40,.18)' }} />
);
const Brand: React.FC<{ top: number; s: number }> = ({ top, s }) => (
  <div style={{ position: 'absolute', left: 0, right: 0, top, display: 'flex', justifyContent: 'center', alignItems: 'center', gap: s * 0.28 }}>
    <Img src={staticFile('icon.png')} style={{ width: s * 1.25, height: s * 1.25, filter: 'drop-shadow(0 16px 30px rgba(20,14,40,.25))' }} />
    <span style={{ ...base(s, 780), letterSpacing: '-0.045em', color: C.ink }}>Roost</span>
  </div>
);
const Line: React.FC<{ t: string; size: number; color: string }> = ({ t, size, color }) => (
  <div style={{ ...base(size, 780), letterSpacing: '-0.045em', color, textAlign: 'center' }}>{t}</div>
);

export const Thumb169: React.FC = () => (
  <AbsoluteFill style={{ fontFamily: FONT, background: '#eef0f3' }}>
    <Dots />
    <div style={{ position: 'absolute', inset: 0, filter: 'drop-shadow(0 26px 40px rgba(20,14,40,.22))' }}>
      <Panel cx={CX} z={PS} nz={NZ} c={FULL} segs={SEGS} k={1} />
    </div>
    {[['music', 170, 470, 150, -8], ['claude', 330, 650, 120, 6], ['usage', 150, 820, 128, 5], ['pet', 320, 960, 112, -6],
      ['team', 1760, 470, 150, 8], ['tray', 1590, 650, 120, -6], ['face', 1770, 820, 128, -5], ['calendar', 1600, 960, 112, 7]].map(([id, x, y, s, r]) => (
      <Icon key={id as string} id={id as string} x={x as number} y={y as number} s={s as number} r={r as number} />
    ))}
    <div style={{ position: 'absolute', left: 0, right: 0, top: 425, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 4 }}>
      <Line t={T('Notch trên MacBook,', 'That MacBook notch?')} size={124} color={C.ink} />
      <Line t={T('đừng để trống.', 'Put it to work.')} size={136} color={VIOLET} />
    </div>
    <Brand top={830} s={92} />
  </AbsoluteFill>
);

// dọc 1080 × 1920: dải viền màn hình ở trên như bản video dọc, bảng nhạc thu 0,82 lần
const VS = 0.82, BEZEL = 140;
export const Thumb916: React.FC = () => (
  <AbsoluteFill style={{ fontFamily: FONT, background: '#eef0f3' }}>
    <Dots />
    <div style={{ position: 'absolute', left: 540 - CX * VS, top: BEZEL, width: 1920, height: 600, transformOrigin: '0 0', transform: `scale(${VS})`,
      filter: 'drop-shadow(0 26px 40px rgba(20,14,40,.22))' }}>
      <Panel cx={CX} z={PS} nz={NZ} c={FULL} segs={SEGS} k={1} />
    </div>
    <div style={{ position: 'absolute', left: 0, top: 0, width: 1080, height: BEZEL + 1, background: '#000' }} />
    {[['music', 150, 610, 132, -8], ['claude', 930, 640, 120, 7], ['usage', 120, 1470, 120, 6], ['team', 950, 1440, 132, -7],
      ['pet', 260, 1640, 104, -5], ['face', 820, 1650, 104, 6]].map(([id, x, y, s, r]) => (
      <Icon key={id as string} id={id as string} x={x as number} y={y as number} s={s as number} r={r as number} />
    ))}
    <div style={{ position: 'absolute', left: 0, right: 0, top: 760, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 2 }}>
      {T('Notch trên|MacBook,', 'That MacBook|notch?').split('|').map((t) => <Line key={t} t={t} size={150} color={C.ink} />)}
      <Line t={T('đừng để trống.', 'Put it to work.')} size={128} color={VIOLET} />
    </div>
    <Brand top={1300} s={96} />
  </AbsoluteFill>
);
