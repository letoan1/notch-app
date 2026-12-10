// Colour helpers. Built-in KuroCat colours are NSColor "calibrated" (Generic RGB, gamma 1.8); the Roost
// coats are sRGB. cal() converts the former so the canvas (sRGB) shows what CoreGraphics shows.
const enc = (l) => (l <= 0.0031308 ? 12.92 * l : 1.055 * Math.pow(l, 1 / 2.4) - 0.055);
export function calibrated(c) {
  const r = Math.pow(c.r, 1.8), g = Math.pow(c.g, 1.8), b = Math.pow(c.b, 1.8);
  // Generic RGB primaries -> sRGB (linear, D65-adapted).
  const R = 1.0246 * r + -0.0233 * g + -0.0013 * b;
  const G = 0.0270 * r + 0.9648 * g + 0.0082 * b;
  const B = -0.0010 * r + 0.0120 * g + 0.9890 * b;
  const cl = (v) => Math.max(0, Math.min(1, enc(Math.max(0, v))));
  return { r: cl(R), g: cl(G), b: cl(B), a: c.a };
}
export const cal = (r, g, b, a = 1) => calibrated({ r, g, b, a });
export function css(c) {
  const f = (v) => Math.round(Math.max(0, Math.min(1, v)) * 255);
  return `rgba(${f(c.r)},${f(c.g)},${f(c.b)},${Math.max(0, Math.min(1, c.a)).toFixed(4)})`;
}
export function blend(a, b, t) {
  const k = Math.max(0, Math.min(1, t));
  return { r: a.r + (b.r - a.r) * k, g: a.g + (b.g - a.g) * k, b: a.b + (b.b - a.b) * k, a: a.a + (b.a - a.a) * k };
}
