// Port of SkinSpec (KuroCatEngine/CatPhysics.swift; KuroCat by chanke17, MIT): the .kurocat format and Classic Black.

export const rgba = (r, g, b, a = 1) => ({ r, g, b, a });
export const hex = (v, a = 1) => rgba(((v >> 16) & 255) / 255, ((v >> 8) & 255) / 255, (v & 255) / 255, a);
export const lum = (c) => 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
export const withA = (c, a) => ({ r: c.r, g: c.g, b: c.b, a: c.a * a });

function parseColor(s) {
  if (s == null) return null;
  const m = /^#([0-9a-f]{6})([0-9a-f]{2})?$/i.exec(s);
  if (!m) throw new Error('bad color ' + s);
  const v = parseInt(m[1], 16);
  return hex(v, m[2] ? parseInt(m[2], 16) / 255 : 1);
}
const clampNum = (v, lo, hi, def) => (v == null ? def : Math.min(hi, Math.max(lo, +v)));

function defaultShape() {
  return { build: 'standard', bodyWidth: 1, headScale: 1, earSize: 1, earBaseWidth: 1, earPointiness: 1, earSpacing: 1,
    tailLength: 1, tailThickness: 1, tailRootY: 0, cheekFullness: 1, neckWidth: 1, pawStagger: 1,
    armSpacing: 1, armLength: 1, armRootY: 0, hindLegRootX: 0, hindLegRootY: 0, hindLegWidth: 1, hindLegReach: 1 };
}

function blank() {
  return { id: '', name: '', author: '', builtIn: false, palette: {}, partGradients: {}, regions: [], marks: [],
    shape: defaultShape(), headSurface: 'dome', roundEyes: false, renderStyle: 'standard', typingStyle: 'standard',
    idleLegsTinted: true, decorations: [], partTextures: {}, partTextureOptions: {} };
}

/** Built-in Classic Black ("builtin:0"). */
export function classicBlack() {
  const s = blank();
  s.id = 'builtin:0'; s.name = 'Classic Black'; s.builtIn = true;
  const black = rgba(0.085, 0.085, 0.095);
  s.palette = { body: black, legs: black, paws: black, earOuter: black, tail: black,
    whiskers: rgba(0.88, 0.90, 0.92, 0.68), crease: rgba(0.82, 0.92, 0.89, 0.76) };
  s.idleLegsTinted = false;
  return s;
}

export function parseSkin(root, id) {
  const s = blank();
  s.name = String(root.name || '').trim().slice(0, 40);
  s.author = String(root.author || '').trim().slice(0, 40);
  const pal = root.palette || {};
  const pc = (k) => parseColor(pal[k]);
  const body = pc('body');
  const points = pc('points');
  const p = { body };
  p.headBody = pc('headBody'); p.bodyShade = pc('bodyShade'); p.belly = pc('belly');
  p.legs = pc('legs') || body;
  p.paws = pc('paws') || points || p.legs;
  p.hindLeg = pc('hindLeg'); p.hindPaw = pc('hindPaw'); p.pawPads = pc('pawPads');
  p.earOuter = pc('earOuter') || points || p.legs;
  p.earInner = pc('earInner'); p.nose = pc('nose'); p.mouth = pc('mouth');
  p.iris = pc('iris'); p.irisLeft = pc('irisLeft'); p.irisRight = pc('irisRight');
  p.pupil = pc('pupil'); p.pupilLeft = pc('pupilLeft'); p.pupilRight = pc('pupilRight');
  p.tail = pc('tail') || p.earOuter;
  p.tailTip = pc('tailTip'); p.stripes = pc('stripes'); p.outline = pc('outline'); p.points = points;
  if (points) p.pointsMid = pc('pointsMid') || rgba((points.r + body.r) / 2, (points.g + body.g) / 2, (points.b + body.b) / 2);
  const dark = lum(body) < 0.45;
  p.whiskers = pc('whiskers') || (dark ? rgba(0.88, 0.90, 0.92, 0.68) : hex(0x8D8170, 0.68));
  p.crease = pc('crease') || (dark ? rgba(0.82, 0.92, 0.89, 0.76) : hex(0x8B8171, 0.60));
  s.palette = p;

  const sh = root.shape;
  if (sh) {
    const S = s.shape;
    if (sh.build) S.build = sh.build;
    S.bodyWidth = clampNum(sh.bodyWidth, 0.85, 1.35, 1);
    S.headScale = clampNum(sh.headScale, 0.90, 1.15, 1);
    S.earSize = clampNum(sh.earSize, 0.80, 1.25, 1);
    S.earBaseWidth = clampNum(sh.earBaseWidth, 0.65, 1.40, 1);
    S.earPointiness = clampNum(sh.earPointiness, 0.50, 1.50, 1);
    S.earSpacing = clampNum(sh.earSpacing, 0.60, 1.50, 1);
    S.tailLength = clampNum(sh.tailLength, 0.70, 1.30, 1);
    S.tailThickness = clampNum(sh.tailThickness, 0.70, 1.50, 1);
    S.tailRootY = clampNum(sh.tailRootY, -30, 30, 0);
    S.cheekFullness = clampNum(sh.cheekFullness, 0.85, 1.25, 1);
    S.neckWidth = clampNum(sh.neckWidth, 0.65, 1.40, 1);
    S.pawStagger = clampNum(sh.pawStagger, 0, 1, 1);
    S.armSpacing = clampNum(sh.armSpacing, 0.50, 1.60, 1);
    S.armLength = clampNum(sh.armLength, 0.60, 1.50, 1);
    S.armRootY = clampNum(sh.armRootY, -30, 30, 0);
    S.hindLegRootX = clampNum(sh.hindLegRootX, -24, 24, 0);
    S.hindLegRootY = clampNum(sh.hindLegRootY, -24, 24, 0);
    S.hindLegWidth = clampNum(sh.hindLegWidth, 0.60, 1.60, 1);
    S.hindLegReach = clampNum(sh.hindLegReach, 0.65, 1.50, 1);
  }
  for (const [k, g] of Object.entries(root.partGradients || {})) {
    const from = parseColor(g.from ?? g.start), to = parseColor(g.to ?? g.end);
    if (from && to) s.partGradients[k] = { from, to, angle: clampNum(g.angle, -360, 360, 90), stop: clampNum(g.stop, 0.1, 0.9, 0.5) };
  }
  if (root.headSurface) s.headSurface = root.headSurface;
  if (root.idleLegs) s.idleLegsTinted = root.idleLegs === 'legs';
  const SPACES = ['head', 'skull', 'body', 'tail', 'leftEar', 'rightEar', 'leftArm', 'rightArm', 'hindLeg'];
  for (const r of root.regions || []) {
    if (!SPACES.includes(r.space)) continue;
    const fill = parseColor(r.fill);
    fill.a *= clampNum(r.alpha, 0, 1, 1);
    const anchors = r.anchors.map((a) => {
      const x = clampNum(a.x, -400, 400, 0), y = clampNum(a.y, -400, 400, 0);
      return { x, y, inX: clampNum(a.inX, -400, 400, x), inY: clampNum(a.inY, -400, 400, y),
        outX: clampNum(a.outX, -400, 400, x), outY: clampNum(a.outY, -400, 400, y) };
    });
    const flat = [];
    for (let k = 0; k < anchors.length; k++) {
      const a = anchors[k], b = anchors[(k + 1) % anchors.length];
      for (let st = 0; st < 16; st++) {
        const t = st / 16, u = 1 - t;
        flat.push({ x: u * u * u * a.x + 3 * u * u * t * a.outX + 3 * u * t * t * b.inX + t * t * t * b.x,
          y: u * u * u * a.y + 3 * u * u * t * a.outY + 3 * u * t * t * b.inY + t * t * t * b.y });
      }
    }
    s.regions.push({ space: r.space, fill, anchors, flat });
  }
  for (const m of root.marks || []) {
    if (!SPACES.includes(m.space)) continue;
    const stroke = m.kind === 'stroke';
    const c = { ...(parseColor(m.color) || p.stripes) };
    c.a *= clampNum(m.alpha, 0, 1, 1);
    s.marks.push({ space: m.space, stroke, width: stroke ? clampNum(m.width, 0.2, 24, 2) : 0, color: c,
      points: m.points.map(([x, y]) => ({ x: Math.min(400, Math.max(-400, x)), y: Math.min(400, Math.max(-400, y)) })),
      clipToBib: m.clipToBib === true, brush: m.brush || 'round', softness: clampNum(m.softness, 0, 1, 0.65) });
  }
  s.id = id;
  return s;
}

/** RoostCatScene.skin: bundled coats wear round eyes. */
export function roostSkin(json, id) {
  if (!json) return classicBlack();
  const s = parseSkin(json, 'roost:' + id);
  s.roundEyes = true;
  return s;
}

export function jawSide(headSide, c) {
  const edgeY = headSide ? -400 : 400;
  const pts = [{ x: -400, y: edgeY }, { x: 400, y: edgeY }, { x: 400, y: 8 }];
  const cubicTo = (p0, p1, p2, p3) => {
    for (let i = 1; i <= 16; i++) {
      const t = i / 16, u = 1 - t;
      pts.push({ x: u * u * u * p0.x + 3 * u * u * t * p1.x + 3 * u * t * t * p2.x + t * t * t * p3.x,
        y: u * u * u * p0.y + 3 * u * u * t * p1.y + 3 * u * t * t * p2.y + t * t * t * p3.y });
    }
  };
  pts.push({ x: 44 * c, y: 8 });
  cubicTo({ x: 44 * c, y: 8 }, { x: 44 * c, y: 22 }, { x: 24 * c, y: 34 }, { x: 0, y: 34 });
  cubicTo({ x: 0, y: 34 }, { x: -24 * c, y: 34 }, { x: -44 * c, y: 22 }, { x: -44 * c, y: 8 });
  pts.push({ x: -400, y: 8 });
  return pts;
}
