// Eyes, nose, mouth, yawn and whiskers. Port of CatRenderer.swift (KuroCat by chanke17, MIT).
import { cal, css } from './color.js';
import { RIG, sc, project3D } from './body.js';

const PRIMARY = cal(0.79, 0.95, 0.25); // EyeColorTheme.neonChartreuse.primaryColor
const CAT_BLACK = cal(0.085, 0.085, 0.095);

function drawEye(ctx, isLeft, yr, pr, ph, skin) {
  const sign = isLeft ? -1 : 1;
  const pal = skin.palette;
  const iris = (isLeft ? pal.irisLeft : pal.irisRight) || pal.iris;
  const pupil = (isLeft ? pal.pupilLeft : pal.pupilRight) || pal.pupil;
  const eyeColor = iris ? sc(iris, skin) : css(PRIMARY);
  const proj = project3D(sign * 17.2, -2, 27.5, yr, pr);
  const fx = Math.max(0.64, Math.min(1.06, Math.cos(yr + sign * 0.34) / Math.cos(0.34)));
  const fy = Math.max(0.78, Math.min(1.03, Math.cos(pr * 0.85)));
  ctx.save();
  ctx.translate(proj.x, proj.y);
  ctx.scale(fx, fy);
  ctx.lineCap = 'round';
  const dizzy = Math.max(0, Math.min(1, ph.dizzyIntensity.value));
  if (dizzy > 0.28 && !ph.passwordFieldFocused) {
    ctx.fillStyle = css(cal(0.98, 0.98, 0.96, 0.95));
    ctx.beginPath(); ctx.ellipse(0, 0, 11.5, 11, 0, 0, Math.PI * 2); ctx.fill();
    ctx.strokeStyle = css(cal(0.14, 0.14, 0.18, 0.95)); ctx.lineWidth = 1.85;
    ctx.beginPath();
    const spin = ph.dizzyPhase * (isLeft ? 1 : -1);
    for (let s = 0; s <= 42; s++) {
      const t = s / 42, th = spin + t * Math.PI * 5.2, r = 1 + t * 8.6;
      if (s === 0) ctx.moveTo(Math.cos(th) * r, Math.sin(th) * r); else ctx.lineTo(Math.cos(th) * r, Math.sin(th) * r);
    }
    ctx.stroke(); ctx.restore(); return;
  }
  const hc = pal.headBody || pal.body;
  const dark = 0.299 * hc.r + 0.587 * hc.g + 0.114 * hc.b < 0.28;
  if (ph.isHappyClosedEyes) {
    ctx.strokeStyle = eyeColor; ctx.lineWidth = 2.6;
    ctx.beginPath(); ctx.moveTo(-11.5, 1); ctx.quadraticCurveTo(sign * 1.5, 3.4, 11.5, 1); ctx.stroke();
    ctx.restore(); return;
  }
  if (!dark && ph.sleepiness > 0.62) {
    ctx.strokeStyle = eyeColor; ctx.lineWidth = 2.5;
    ctx.beginPath(); ctx.moveTo(-10.5, 0.4); ctx.quadraticCurveTo(0, 5.2, 10.5, 0.4); ctx.stroke();
    ctx.restore(); return;
  }
  if (ph.isBlissfulSquint) {
    ctx.fillStyle = eyeColor;
    ctx.beginPath(); ctx.moveTo(-11.5, -0.5); ctx.quadraticCurveTo(0, 0.6, 11.5, -0.5); ctx.quadraticCurveTo(0, 4.8, -11.5, -0.5); ctx.closePath(); ctx.fill();
    if (!dark) {
      ctx.strokeStyle = eyeColor; ctx.lineWidth = 1.6;
      ctx.beginPath(); ctx.moveTo(-11.2, -0.5); ctx.quadraticCurveTo(0, 0.6, 11.2, -0.5); ctx.stroke();
    }
    ctx.restore(); return;
  }
  const hunt = Math.max(0, Math.min(1, ph.huntIntensity.value));
  ctx.rotate(sign * 0.06 * (1 - hunt * 0.6));
  const rx = 12 + hunt * 1.1;
  const ry = skin.roundEyes ? rx : 10.8 + hunt * 1.8;
  ctx.save();
  ctx.beginPath(); ctx.ellipse(0, 0, rx, ry, 0, 0, Math.PI * 2); ctx.clip();
  const closure = Math.max(0, Math.min(1, ph.effectiveEyeClosure));
  if (closure >= 1) { ctx.restore(); ctx.restore(); return; }
  if (closure > 0) { ctx.beginPath(); ctx.rect(-rx - 2, -ry + 2 * ry * closure, 2 * rx + 4, 2 * ry * (1 - closure)); ctx.clip(); }
  ctx.fillStyle = eyeColor; ctx.fillRect(-rx, -ry, rx * 2, ry * 2);
  const gaze = ph.eyeGaze.point;
  const px = gaze.x * (4.2 - hunt * 1.2), py = gaze.y * (3.6 - hunt * 1.0);
  const ps = ph.pupilScale.value;
  const nW = 5 * ps, nH = 13.5 * Math.min(1.12, ps), hd = 18.8;
  const pw = nW + (hd - nW) * hunt, phh = nH + (hd - nH) * hunt;
  ctx.fillStyle = pupil ? sc(pupil, skin) : css(CAT_BLACK);
  ctx.beginPath(); ctx.ellipse(px, py, pw / 2, phh / 2, 0, 0, Math.PI * 2); ctx.fill();
  if (hunt > 0.25) {
    ctx.fillStyle = css(cal(1, 1, 1, Math.min(1, (hunt - 0.25) / 0.55) * 0.92));
    const gr = 2.1 + hunt * 0.9;
    ctx.beginPath(); ctx.arc(px - pw * 0.22 - gr * 0.5 + gr, py - phh * 0.22 - gr * 0.5 + gr, gr, 0, Math.PI * 2); ctx.fill();
  }
  ctx.restore();
  ctx.restore();
}

function drawYawn(ctx, yr, pr, yawn, skin) {
  const y = Math.max(0, Math.min(1, yawn));
  const c = project3D(0, 16.2 + y * 2.2, 30.2, yr, pr);
  const rx = 3 + y * 6.2, ry = 1.6 + y * 8.2;
  ctx.save();
  ctx.translate(c.x, c.y);
  const mouth = () => {
    ctx.beginPath(); ctx.moveTo(0, -ry * 0.86);
    ctx.bezierCurveTo(rx * 0.62, -ry * 0.88, rx * 1.06, -ry * 0.64, rx * 0.96, -ry * 0.18);
    ctx.bezierCurveTo(rx * 0.84, ry * 0.34, rx * 0.42, ry * 0.96, 0, ry * 1.02);
    ctx.bezierCurveTo(-rx * 0.42, ry * 0.96, -rx * 0.84, ry * 0.34, -rx * 0.96, -ry * 0.18);
    ctx.bezierCurveTo(-rx * 1.06, -ry * 0.64, -rx * 0.62, -ry * 0.88, 0, -ry * 0.86);
    ctx.closePath();
  };
  const fillE = (x, yy, w, h) => { ctx.beginPath(); ctx.ellipse(x + w / 2, yy + h / 2, w / 2, h / 2, 0, 0, Math.PI * 2); ctx.fill(); };
  mouth(); ctx.fillStyle = css(cal(0.76, 0.18, 0.24, 0.98)); ctx.fill();
  ctx.save(); mouth(); ctx.clip();
  ctx.fillStyle = css(cal(0.48, 0.08, 0.14, 0.6)); fillE(-rx * 0.54, -ry * 0.8, rx * 1.08, ry * 0.94);
  ctx.fillStyle = css(cal(0.36, 0.05, 0.10, 0.4)); fillE(-rx * 0.34, -ry * 0.52, rx * 0.68, ry * 0.56);
  ctx.lineCap = 'round';
  if (y > 0.18) {
    const ta = Math.min(1, (y - 0.18) / 0.32);
    ctx.fillStyle = css(cal(0.96, 0.48, 0.56, 0.95 * ta));
    ctx.beginPath(); ctx.moveTo(-rx * 0.72, ry * 0.62);
    ctx.bezierCurveTo(-rx * 0.66, ry * 0.14, -rx * 0.26, ry * 0.06, 0, ry * 0.22);
    ctx.bezierCurveTo(rx * 0.26, ry * 0.06, rx * 0.66, ry * 0.14, rx * 0.72, ry * 0.62);
    ctx.quadraticCurveTo(0, ry * 1.24, -rx * 0.72, ry * 0.62); ctx.closePath(); ctx.fill();
    ctx.fillStyle = css(cal(1, 0.72, 0.78, 0.48 * ta)); fillE(-rx * 0.34, ry * 0.16, rx * 0.68, ry * 0.24);
    ctx.strokeStyle = css(cal(0.78, 0.25, 0.34, 0.5 * ta)); ctx.lineWidth = 0.85;
    ctx.beginPath(); ctx.moveTo(0, ry * 0.22); ctx.lineTo(0, ry * 0.5); ctx.stroke();
    ctx.strokeStyle = css(cal(0.72, 0.20, 0.29, 0.45 * ta)); ctx.lineWidth = 0.95;
    ctx.beginPath(); ctx.moveTo(-rx * 0.42, ry * 0.56); ctx.quadraticCurveTo(0, ry * 0.42, rx * 0.42, ry * 0.56); ctx.stroke();
  }
  if (y > 0.28) {
    const f = Math.min(1, (y - 0.28) / 0.32);
    ctx.fillStyle = css(cal(1, 0.99, 0.96, 0.98));
    const ub = -ry * 0.68, ul = (2.1 + y * 1.9) * f, uw = (0.95 + y * 0.42) * f;
    for (const s of [-1, 1]) {
      const fx = s * rx * 0.26;
      ctx.beginPath(); ctx.moveTo(fx - uw, ub - 0.8); ctx.lineTo(fx + uw, ub - 0.8);
      ctx.quadraticCurveTo(fx + uw * 0.45, ub + ul * 0.62, fx - s * 0.18, ub + ul);
      ctx.quadraticCurveTo(fx - uw * 0.45, ub + ul * 0.62, fx - uw, ub - 0.8); ctx.closePath(); ctx.fill();
    }
    const lb = ry * 0.84, ll = (1.4 + y * 1.2) * f, lw = (0.78 + y * 0.3) * f;
    for (const s of [-1, 1]) {
      const fx = s * rx * 0.42;
      ctx.beginPath(); ctx.moveTo(fx - lw, lb + 0.8); ctx.lineTo(fx + lw, lb + 0.8);
      ctx.quadraticCurveTo(fx + lw * 0.4, lb - ll * 0.55, fx - s * 0.12, lb - ll);
      ctx.quadraticCurveTo(fx - lw * 0.4, lb - ll * 0.55, fx - lw, lb + 0.8); ctx.closePath(); ctx.fill();
    }
  }
  ctx.restore();
  const b = skin.palette.body, lumB = 0.2126 * b.r + 0.7152 * b.g + 0.0722 * b.b;
  ctx.strokeStyle = css(lumB < 0.25 ? cal(0.42, 0.08, 0.12, 0.85) : cal(0.56, 0.22, 0.26, 0.72));
  ctx.lineWidth = 1; mouth(); ctx.stroke();
  ctx.restore();
}

export function drawHeadFeatures(ctx, center, ph, skin) {
  ctx.save();
  ctx.translate(center.x, center.y);
  ctx.rotate(ph.headTilt.value);
  if (skin.shape.headScale !== 1) ctx.scale(skin.shape.headScale, skin.shape.headScale);
  const yr = ph.headYaw.value * RIG.yawPerUnit, pr = ph.headPitch.value * RIG.pitchPerUnit;
  drawEye(ctx, true, yr, pr, ph, skin);
  drawEye(ctx, false, yr, pr, ph, skin);
  const pal = skin.palette;
  if (pal.nose) {
    const n = project3D(0, 8.2, 29, yr, pr);
    ctx.beginPath(); ctx.moveTo(n.x - 2.3, n.y - 1.1);
    ctx.quadraticCurveTo(n.x, n.y - 1.6, n.x + 2.3, n.y - 1.1);
    ctx.quadraticCurveTo(n.x + 1.8, n.y + 0.6, n.x, n.y + 1.5);
    ctx.quadraticCurveTo(n.x - 1.8, n.y + 0.6, n.x - 2.3, n.y - 1.1);
    ctx.closePath(); ctx.fillStyle = sc(pal.nose, skin); ctx.fill();
  }
  if (pal.mouth && pal.mouth.a >= 0.01 && ph.yawnAmount < 0.15) {
    const L = project3D(-4.2, 12.2, 28.4, yr, pr), M = project3D(0, 11.2, 28.8, yr, pr), R = project3D(4.2, 12.2, 28.4, yr, pr);
    ctx.strokeStyle = sc(pal.mouth, skin); ctx.lineWidth = 1.05; ctx.lineCap = 'round';
    ctx.beginPath(); ctx.moveTo(L.x, L.y);
    ctx.quadraticCurveTo((L.x + M.x) / 2, L.y + 1.6, M.x, M.y);
    ctx.quadraticCurveTo((M.x + R.x) / 2, R.y + 1.6, R.x, R.y);
    ctx.stroke();
  }
  if (ph.yawnAmount > 0.03) drawYawn(ctx, yr, pr, ph.yawnAmount, skin);
  // Whiskers
  const wig = Math.sin(ph.time * 4.5) * Math.max(ph.petHeadIntensity, ph.petBodyIntensity) * 1.2;
  ctx.strokeStyle = sc(pal.whiskers, skin); ctx.lineWidth = 1; ctx.lineCap = 'round';
  ctx.beginPath();
  for (const s of [-1, 1]) {
    for (const [y0, xe, ye] of [[10.5, 36.5, 8.8 + wig], [14.2, 37.8, 14.2 + wig * 0.5], [18, 35.5, 19.6 - wig * 0.4]]) {
      const p0 = project3D(s * 24, y0, 23, yr, pr), p2 = project3D(s * xe, ye, 14, yr, pr);
      ctx.moveTo(p0.x, p0.y); ctx.quadraticCurveTo((p0.x + p2.x) / 2, (p0.y + p2.y) / 2 - 0.8, p2.x, p2.y);
    }
  }
  ctx.stroke();
  ctx.restore();
}
