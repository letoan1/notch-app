// Draws one frame of the desk cat. Port of CatRenderer.draw / drawStandardCatAndEffects
// (KuroCat by chanke17, MIT; see LICENSE.txt next to this file).
import { cal, css } from './color.js';
import { SEAT } from './physics.js';
import { project3D, build, smooth, SHARED_SLEEP_IDS, STD, tailCurve, tailFrontSplitT, drawTail, drawEars, drawSilhouette, RIG } from './body.js';
import { drawFrontPaws, drawHindFoot } from './paws.js';
import { drawHeadFeatures } from './face.js';
import { drawKeyboard, drawMouse } from './draw-desk.js';

const PRIMARY = cal(0.79, 0.95, 0.25);
const STAR = cal(1, 0.86, 0.22);
const clamp01 = (v) => Math.max(0, Math.min(1, v));

export function headPosition(ph, skin) {
  const headLift = build(skin).headLift;
  return {
    x: SEAT.x + ph.bodyShiftX.value + ph.bodyTilt.value * 36 + ph.headYaw.value * RIG.headShiftPerYaw,
    y: 126 + headLift + ph.headOffsetY.value + ph.headPitch.value * 4.8 + ph.breathingOffset * 1.1,
  };
}

// 'head' | 'body' | 'none', in the 360x320 canvas.
export function hitTest(p, ph, skin) {
  const sh = skin.shape;
  const cx = SEAT.x + ph.bodyShiftX.value;
  const hc = { x: cx + ph.bodyTilt.value * 42, y: 124 + build(skin).headLift + ph.headOffsetY.value + ph.breathingOffset };
  const hdx = (p.x - hc.x) / (44 * sh.headScale * sh.cheekFullness), hdy = (p.y - hc.y) / (38 * sh.headScale);
  if (hdx * hdx + hdy * hdy <= 1) return 'head';
  const bdx = (p.x - cx) / (58 * sh.bodyWidth), bdy = (p.y - 196) / 56;
  return bdx * bdx + bdy * bdy <= 1 ? 'body' : 'none';
}

function drawSparkles(ctx, ph) {
  for (const sp of ph.sparkles) {
    const p = sp.age / sp.lifetime;
    const alpha = Math.sin(Math.min(1, p) * Math.PI);
    ctx.save();
    ctx.globalAlpha = alpha * 0.85;
    ctx.fillStyle = css(PRIMARY);
    if (sp.isSleepZ) {
      // NSAttributedString draws from the top-left of the line box.
      ctx.font = `bold ${11 + p * 3}px -apple-system, system-ui, sans-serif`;
      ctx.textBaseline = 'top';
      ctx.fillText('z', sp.position.x, sp.position.y);
    } else {
      const r = 3.5 + p * 1.5;
      ctx.translate(sp.position.x, sp.position.y);
      ctx.beginPath();
      ctx.moveTo(0, -r);
      ctx.quadraticCurveTo(0.8, -0.8, r, 0);
      ctx.quadraticCurveTo(0.8, 0.8, 0, r);
      ctx.quadraticCurveTo(-0.8, 0.8, -r, 0);
      ctx.quadraticCurveTo(-0.8, -0.8, 0, -r);
      ctx.closePath();
      ctx.fill();
    }
    ctx.restore();
  }
}

// Roost: reading glasses while Claude Code thinks.
function drawAgentGlasses(ctx, center, ph, skin) {
  const t = clamp01(ph.agentGlasses.value), pop = t * t * (3 - 2 * t);
  ctx.save();
  ctx.translate(center.x, center.y - (1 - pop) * 16);
  ctx.rotate(ph.headTilt.value);
  const hs = skin.shape.headScale;
  if (hs !== 1) ctx.scale(hs, hs);
  ctx.globalAlpha = pop;
  const yaw = ph.headYaw.value * RIG.yawPerUnit, pitch = ph.headPitch.value * RIG.pitchPerUnit;
  const P = (x, y, z) => project3D(x, y, z, yaw, pitch);
  const left = P(-17.2, -1, 29.5), right = P(17.2, -1, 29.5), lT = P(-33, -4, 14), rT = P(33, -4, 14);
  const sq = Math.max(0.55, Math.cos(yaw)), rimW = 29, rimH = 24;
  const frame = 'rgb(245,194,84)', edge = 'rgba(41,28,15,0.9)';
  ctx.lineCap = 'round';
  const arms = () => {
    ctx.beginPath();
    ctx.moveTo(left.x - rimW * 0.5 * sq, left.y - 3); ctx.lineTo(lT.x, lT.y);
    ctx.moveTo(right.x + rimW * 0.5 * sq, right.y - 3); ctx.lineTo(rT.x, rT.y);
    ctx.moveTo(left.x + rimW * 0.5 * sq, left.y - 3);
    ctx.quadraticCurveTo((left.x + right.x) / 2, (left.y + right.y) / 2 - 8, right.x - rimW * 0.5 * sq, right.y - 3);
  };
  for (const [c, w] of [[edge, 4.6], [frame, 2.6]]) { arms(); ctx.strokeStyle = c; ctx.lineWidth = w; ctx.stroke(); }
  for (const e of [left, right]) {
    const x = e.x - rimW * 0.5 * sq, y = e.y - rimH * 0.5, w = rimW * sq;
    const lens = () => { ctx.beginPath(); ctx.roundRect(x, y, w, rimH, [Math.min(8 * sq, 8)]); };
    lens(); ctx.fillStyle = 'rgba(199,230,255,0.16)'; ctx.fill();
    ctx.beginPath(); ctx.moveTo(x + w * 0.24, y + 5); ctx.lineTo(x + w * 0.42, y + 3.2);
    ctx.strokeStyle = 'rgba(255,255,255,0.75)'; ctx.lineWidth = 1.6; ctx.stroke();
    for (const [c, lw] of [[edge, 5], [frame, 3]]) { lens(); ctx.strokeStyle = c; ctx.lineWidth = lw; ctx.stroke(); }
  }
  ctx.restore();
}

const CONFETTI = ['rgb(250,107,115)', 'rgb(252,196,64)', 'rgb(102,204,133)', 'rgb(97,168,250)', 'rgb(184,133,245)', 'rgb(247,148,209)'];

// Roost: "!" bubble while Claude Code waits on you, check badge and confetti when a turn ends.
function drawAgentBadges(ctx, head, ph) {
  for (const c of ph.agentConfetti) {
    ctx.save();
    ctx.globalAlpha = Math.max(0, Math.min(1, (2 - c.age) / 0.5));
    ctx.translate(c.position.x, c.position.y);
    ctx.rotate(c.angle);
    ctx.scale(1, Math.max(0.25, Math.abs(Math.cos(c.angle * 1.7))));
    ctx.fillStyle = CONFETTI[c.hue % 6];
    ctx.fillRect(-3.2, -1.6, 6.4, 3.2);
    ctx.restore();
  }
  const cheer = clamp01(ph.agentCheer.value);
  if (cheer > 0.01) {
    ctx.save();
    ctx.translate(head.x + 50, head.y - 52 - cheer * 6);
    ctx.scale(cheer, cheer);
    ctx.beginPath(); ctx.arc(0, 0, 12, 0, Math.PI * 2); ctx.fillStyle = 'rgb(69,189,110)'; ctx.fill();
    ctx.beginPath(); ctx.moveTo(-5.5, 0.5); ctx.lineTo(-1.5, 4.5); ctx.lineTo(6, -4.5);
    ctx.strokeStyle = '#fff'; ctx.lineWidth = 3.4; ctx.lineCap = 'round'; ctx.lineJoin = 'round'; ctx.stroke();
    ctx.restore();
  }
  const wave = clamp01(ph.agentWave.value) * (1 - cheer);
  if (wave > 0.01) {
    ctx.save();
    ctx.translate(head.x - 48, head.y - 50);
    ctx.scale(wave, wave);
    ctx.beginPath(); ctx.roundRect(-12, -13, 24, 22, 9);
    ctx.moveTo(2, 8); ctx.lineTo(9, 15); ctx.lineTo(8, 6);
    ctx.fillStyle = 'rgb(255,184,51)'; ctx.fill();
    ctx.fillStyle = 'rgb(51,33,13)';
    ctx.fillRect(-1.7, -8.5, 3.4, 10);
    ctx.beginPath(); ctx.ellipse(0, 5, 2, 2, 0, 0, Math.PI * 2); ctx.fill();
    ctx.restore();
  }
}

function drawCat(ctx, ph, skin) {
  const breath = ph.breathingOffset;
  const lie = clamp01(ph.lieIntensity.value);
  const dizzy = clamp01(ph.dizzyIntensity.value);
  const lieS = smooth(lie);
  const fallRaw = clamp01((dizzy - 0.5) / 0.5);
  const dizzyFall = fallRaw * fallRaw * (3 - 2 * fallRaw);
  const preWobble = clamp01((dizzy - 0.12) / 0.38) * (1 - dizzyFall);
  const seatX = SEAT.x + ph.bodyShiftX.value;
  const seatY = SEAT.y + lieS * 10;
  const fallAngle = -dizzyFall * 1.46 + Math.sin(ph.time * 9.5) * 0.16 * preWobble;
  const fallShiftX = dizzyFall * 56, fallShiftY = dizzyFall * 20;
  const base = headPosition(ph, skin);
  const sharedSleepHead = SHARED_SLEEP_IDS.includes(skin.id) ? (STD.headLift - build(skin).headLift) * lieS : 0;
  const head = { x: base.x - lieS * 4, y: base.y + lieS * 60 + sharedSleepHead };
  const tailInFront = ph.tailTyping.value > 0.05 || lieS >= 0.45;

  ctx.save();
  if (dizzy > 0.01) {
    ctx.translate(seatX + fallShiftX, seatY + fallShiftY);
    ctx.rotate(fallAngle);
    ctx.translate(-seatX, -seatY);
  }

  // Pass 1: the white sticker outline, under every fill.
  drawTail(ctx, seatX, seatY, ph, skin, true);
  drawEars(ctx, head, ph, skin, true);
  drawSilhouette(ctx, seatX, seatY, head, breath, ph, skin, true);
  if (ph.hindFootActive.value > 0.03) drawHindFoot(ctx, seatX, seatY, ph, skin, true);
  drawFrontPaws(ctx, seatX, seatY, breath, ph, skin, true);

  const splitT = tailInFront ? tailFrontSplitT(tailCurve(seatX, seatY, ph, skin), seatX, skin.shape.bodyWidth, ph.lieIntensity.value) : 1;
  if (!tailInFront) drawTail(ctx, seatX, seatY, ph, skin, false, 0, 1);
  else if (splitT > 0.01) drawTail(ctx, seatX, seatY, ph, skin, false, 0, splitT);

  drawEars(ctx, head, ph, skin);
  drawSilhouette(ctx, seatX, seatY, head, breath, ph, skin);
  if (ph.hindFootActive.value > 0.03) drawHindFoot(ctx, seatX, seatY, ph, skin);
  drawFrontPaws(ctx, seatX, seatY, breath, ph, skin);
  drawHeadFeatures(ctx, head, ph, skin);
  if (ph.agentGlasses.value > 0.01) drawAgentGlasses(ctx, head, ph, skin);
  if (tailInFront) drawTail(ctx, seatX, seatY, ph, skin, false, splitT, 1);
  ctx.restore();

  if (dizzy > 0.1) {
    const relX = head.x - seatX, relY = head.y - seatY;
    const wx = seatX + fallShiftX + relX * Math.cos(fallAngle) - relY * Math.sin(fallAngle);
    const wy = seatY + fallShiftY + relX * Math.sin(fallAngle) + relY * Math.cos(fallAngle);
    const dAlpha = Math.min(1, (dizzy - 0.1) / 0.22);
    ctx.save();
    ctx.translate(wx, wy - (42 + dizzyFall * 10));
    ctx.fillStyle = css({ ...STAR, a: 0.96 * dAlpha });
    for (let i = 0; i < 3; i++) {
      const ang = ph.dizzyPhase * 0.85 + i * (Math.PI * 2 / 3);
      const r = 4.4 * (0.75 + 0.25 * Math.sin(ang));
      ctx.save();
      ctx.translate(Math.cos(ang) * 26, Math.sin(ang) * 6.5);
      ctx.rotate(ph.dizzyPhase + i);
      ctx.beginPath();
      for (let k = 0; k < 8; k++) {
        const rad = k % 2 === 0 ? r : r * 0.42, a = k * Math.PI * 0.25;
        if (k === 0) ctx.moveTo(Math.cos(a) * rad, Math.sin(a) * rad); else ctx.lineTo(Math.cos(a) * rad, Math.sin(a) * rad);
      }
      ctx.closePath();
      ctx.fill();
      ctx.restore();
    }
    ctx.restore();
  }
  if (ph.sparkles.length) drawSparkles(ctx, ph);
  drawAgentBadges(ctx, head, ph);
}

// ctx is already scaled so one unit is one logical canvas point; pixelScale is device pixels per point.
export function draw(ctx, ph, skin, pixelScale) {
  ctx.save();
  ctx.lineJoin = 'round';
  drawMouse(ctx, ph);
  drawKeyboard(ctx, ph, pixelScale);
  drawCat(ctx, ph, skin);
  ctx.restore();
}
