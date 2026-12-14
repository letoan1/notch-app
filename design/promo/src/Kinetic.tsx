import React from 'react';
import { V, VCAP } from './layout';
import { Easing, interpolate, spring } from 'remotion';
import { C, Slot, clamp, lerp, useF } from './GuideCut';
import { VIOLET, base } from './Exploded';

// Bộ chữ động cho video ra mắt: mỗi đoạn một kiểu, không làm mờ, chữ ra khỏi khung thì ẩn hẳn (không sót dấu).
//   chars  : từng ký tự bật lên, hơi xoay, rồi rơi ra từng ký tự
//   marker : dòng hai có khối tím quét qua như bút dạ, chữ trắng hiện theo khối
//   pop    : từng từ phóng ra có nảy
//   wipe   : cả dòng hiện theo một vạch tím chạy từ trái sang
//   outline: dòng hai là chữ viền, màu tô đầy dần từ trái sang
//   rise   : từng từ trồi lên trong khe (kiểu cũ)
export type Kind = 'chars' | 'marker' | 'pop' | 'wipe' | 'outline' | 'rise';
const fps = 30;
const k01 = (v: number) => Math.min(1, Math.max(0, v));
const BACK = Easing.bezier(0.34, 1.56, 0.64, 1);

const Chars: React.FC<{ t: string; at: number; outAt?: number; color: string }> = ({ t, at, outAt, color }) => {
  const f = useF();
  let n = 0;
  return (
    <>
      {t.normalize('NFC').split(' ').map((w, wi) => (
        <span key={wi} style={{ display: 'inline-flex', marginRight: '0.24em' }}>
          {Array.from(w).map((ch, ci) => {
            const i = n++;
            const k = BACK(k01((f - at - i * 0.9) / 11));
            const e = outAt === undefined ? 0 : Easing.in(Easing.cubic)(k01((f - outAt - i * 0.35) / 8));
            const op = k01((f - at - i * 0.9) / 4) * (1 - e);
            return <span key={ci} style={{ display: 'inline-block', color, opacity: op, transform: `translateY(${(1 - k) * 55 + e * 40}%) rotate(${(1 - k) * 14}deg)`, transformOrigin: '50% 100%' }}>{ch}</span>;
          })}
        </span>
      ))}
    </>
  );
};

const Words: React.FC<{ t: string; at: number; outAt?: number; color: string; step?: number }> = ({ t, at, outAt, color, step = 3 }) => {
  const f = useF();
  return (
    <>
      {t.split(' ').map((w, i) => {
        const k = spring({ frame: f - at - i * step, fps, config: { damping: 11, stiffness: 190 } });
        const e = outAt === undefined ? 0 : Easing.in(Easing.cubic)(k01((f - outAt - i * 0.8) / 7));
        return <span key={i} style={{ display: 'inline-block', marginRight: '0.24em', color, opacity: k01(k * 3) * (1 - e), transform: `scale(${lerp(0.35, 1, k) * (1 - 0.2 * e)})` }}>{w}</span>;
      })}
    </>
  );
};

// khối tím quét qua, chữ trắng hiện theo; ra thì khối co về bên phải
const Marker: React.FC<{ t: string; at: number; outAt?: number; bg?: string; color?: string }> = ({ t, at, outAt, bg = VIOLET, color = '#fff' }) => {
  const f = useF();
  const k = Easing.bezier(0.6, 0, 0.1, 1)(k01((f - at) / 12));
  const e = outAt === undefined ? 0 : Easing.bezier(0.6, 0, 0.4, 1)(k01((f - outAt) / 9));
  return (
    <span style={{ position: 'relative', display: 'inline-block', padding: '0.02em 0.22em 0.08em' }}>
      <span style={{ position: 'absolute', inset: 0, background: bg, borderRadius: '0.16em', transformOrigin: e > 0 ? '100% 50%' : '0 50%', transform: `scaleX(${e > 0 ? 1 - e : k})` }} />
      <span style={{ position: 'relative', color, clipPath: `inset(-20% ${(1 - k01((f - at - 3) / 10)) * 100}% -20% ${e * 100}%)` }}>{t}</span>
    </span>
  );
};

const Wipe: React.FC<{ t: string; at: number; outAt?: number; color: string }> = ({ t, at, outAt, color }) => {
  const f = useF();
  const k = Easing.bezier(0.5, 0, 0.1, 1)(k01((f - at) / 14));
  const e = outAt === undefined ? 0 : Easing.bezier(0.6, 0, 0.4, 1)(k01((f - outAt) / 9));
  const bar = k > 0 && k < 1 ? 1 : 0;
  return (
    <span style={{ position: 'relative', display: 'inline-block' }}>
      <span style={{ color, clipPath: `inset(-25% ${(1 - k) * 100}% -25% ${e * 100}%)`, display: 'inline-block' }}>{t}</span>
      <span style={{ position: 'absolute', top: '6%', bottom: '2%', left: `${k * 100}%`, width: '0.07em', background: VIOLET, borderRadius: 4, opacity: bar }} />
    </span>
  );
};

const Outline: React.FC<{ t: string; at: number; outAt?: number; color: string }> = ({ t, at, outAt, color }) => {
  const f = useF();
  const a = k01((f - at) / 6);
  const k = Easing.bezier(0.55, 0, 0.2, 1)(k01((f - at - 8) / 16));
  const e = outAt === undefined ? 0 : k01((f - outAt) / 8);
  return (
    <span style={{ position: 'relative', display: 'inline-block', opacity: a * (1 - e), transform: `translateY(${(1 - a) * 18}px)` }}>
      <span style={{ color: 'transparent', WebkitTextStroke: `2.5px ${color}` }}>{t}</span>
      <span style={{ position: 'absolute', left: 0, top: 0, color, clipPath: `inset(-25% ${(1 - k) * 100}% -25% 0)` }}>{t}</span>
    </span>
  );
};

const Line1: React.FC<{ kind: Kind; t: string; at: number; outAt?: number; color: string; accent: boolean }> = ({ kind, t, at, outAt, color, accent }) => {
  if (kind === 'chars') return <Chars t={t} at={at} outAt={outAt} color={color} />;
  if (kind === 'pop') return <Words t={t} at={at} outAt={outAt} color={color} />;
  if (kind === 'wipe') return <Wipe t={t} at={at} outAt={outAt} color={color} />;
  if (kind === 'marker' && accent) return <Marker t={t} at={at} outAt={outAt} />;
  if (kind === 'outline' && accent) return <Outline t={t} at={at} outAt={outAt} color={color} />;
  return <>{t.split(' ').map((w, i) => <span key={i} style={{ marginRight: '0.24em', display: 'inline-block' }}><Slot w={w} at={at + i * 1.6} outAt={outAt === undefined ? undefined : outAt + i * 0.7} color={color} /></span>)}</>;
};

// hai dòng chữ: dòng một màu mực, dòng hai màu nhấn
export const Cap: React.FC<{ a: string; b?: string; at: number; bAt?: number; outAt?: number; top: number; vTop?: number; size?: number; kind?: Kind; left?: number; width?: number; align?: 'center' | 'left'; aColor?: string; bColor?: string }> = ({
  a, b, at, bAt, outAt, top: top0, vTop, size = 84, kind = 'rise', left: left0 = 0, width: width0 = 1920, align: align0 = 'center', aColor = C.ink, bColor,
}) => {
  // khung dọc: chữ luôn căn giữa, đặt ở dải chữ phía dưới (hoặc vTop riêng của cảnh)
  const top = V ? vTop ?? VCAP : top0, left = V ? 0 : left0, width = V ? 1920 : width0, align = V ? 'center' : align0;
  const row = (t: string, t0: number, color: string, sz: number, accent: boolean) => (
    <div style={{ ...base(sz, kind === 'pop' ? 760 : 700), letterSpacing: '-0.035em', display: 'flex', justifyContent: align === 'center' ? 'center' : 'flex-start', whiteSpace: 'pre' }}>
      <span style={{ display: 'inline-block', marginRight: kind === 'wipe' || (accent && (kind === 'marker' || kind === 'outline')) ? 0 : '-0.24em' }}>
        <Line1 kind={kind} t={t} at={t0} outAt={outAt} color={color} accent={accent} />
      </span>
    </div>
  );
  return (
    <div style={{ position: 'absolute', left, width, top, display: 'flex', flexDirection: 'column', alignItems: align === 'center' ? 'center' : 'flex-start', gap: kind === 'marker' ? 14 : 6 }}>
      {row(a, at, aColor, size, false)}
      {b && row(b, bAt ?? at + (kind === 'chars' ? 10 : 7), bColor ?? (kind === 'marker' ? '#fff' : VIOLET), size * 1.04, true)}
    </div>
  );
};

// một nhãn chữ trắng trên nền khối (dùng cho đoạn tổng kết), bật theo phách
export const Pill: React.FC<{ t: string; at: number; outAt?: number; size: number; bg?: string; color?: string }> = ({ t, at, outAt, size, bg = '#fff', color = C.ink }) => {
  const f = useF();
  const k = spring({ frame: f - at, fps, config: { damping: 12, stiffness: 200 } });
  const e = outAt === undefined ? 0 : k01((f - outAt) / 6);
  if (k <= 0.001 || e >= 1) return null;
  return (
    <span style={{ display: 'inline-block', ...base(size, 760), letterSpacing: '-0.04em', color, background: bg, borderRadius: size * 0.22, padding: `${size * 0.06}px ${size * 0.26}px ${size * 0.12}px`,
      boxShadow: '0 24px 60px rgba(20,14,40,.22)', opacity: k01(k * 3) * (1 - e), transform: `scale(${lerp(0.5, 1, k)}) rotate(${(1 - k) * -6}deg)` }}>{t}</span>
  );
};

export const clampK = (f: number, a: number, b: number) => interpolate(f, [a, b], [0, 1], clamp);
