// Input glue between the page and the engine. Port of RoostCatScene.swift (KuroCat by chanke17, MIT).
import { CatPhysics } from './physics.js';
import { roostSkin } from './skin.js';
import { hitTest, draw } from './renderer.js';

export class CatScene {
  constructor(now) {
    this.physics = new CatPhysics();
    this.skin = roostSkin(null);
    this.physics.skinId = this.skin.id;
    this.lastFrame = now;
    this.prevPet = null;
    this.input = {
      now, activeKeys: new Set(), orderedKeys: [], mouseScreenPos: { x: 0, y: 0 }, mouseVelocity: { dx: 0, dy: 0 },
      leftMouseDown: false, rightMouseDown: false, otherMouseDown: false,
      lastMouseMoveTime: now, lastMouseClickTime: 0, lastKeyActivityTime: 0,
      sleepTransitionDuration: 1.5, repeatsSleepParticles: false,
    };
  }

  /** json null means Classic Black. */
  showSkin(json, id) {
    this.skin = roostSkin(json, id);
    this.physics.skinId = this.skin.id;
  }

  get isAsleep() { return this.physics.sleepiness >= 0.95; }
  get hasHeldInput() { const i = this.input; return i.activeKeys.size > 0 || i.leftMouseDown || i.rightMouseDown || i.otherMouseDown; }
  /** Upstream hasMotion, minus the parts this port never has (tablet, scruff, skin swap, anger). */
  get hasMotion() {
    const p = this.physics;
    return p.sparkles.some((s) => !s.isSleepZ) || p.keyGlow.size > 0 || p.petHeadIntensity > 0.02 || p.petBodyIntensity > 0.02
      || p.huntIntensity.value > 0.02 || p.isChangingLie || p.dizzyIntensity.value > 0.02 || p.mousePressMiddle.value > 0.02
      || p.isYawning || (!this.isAsleep && p.isBlinking) || p.sparkles.length > 0 || p.agentIsAnimating;
  }
  /** Asleep with nothing left to settle: the frame can freeze. */
  get canFreeze() {
    const p = this.physics;
    return this.isAsleep && !this.hasHeldInput && !this.hasMotion && !p.isChangingLie && p.lieIntensity.value > 0.98;
  }

  key(key, pressed, now) {
    const i = this.input;
    if (!key) return;
    if (pressed) {
      if (i.activeKeys.has(key)) return;
      i.activeKeys.add(key); i.orderedKeys.push(key); i.lastKeyActivityTime = now;
      this.physics.triggerKeyDown(key, now);
    } else if (i.activeKeys.delete(key)) {
      i.orderedKeys = i.orderedKeys.filter((k) => k !== key); i.lastKeyActivityTime = now;
    }
  }

  mouse(button, pressed, now) {
    const i = this.input;
    if (button === 0) i.leftMouseDown = pressed; else if (button === 1) i.rightMouseDown = pressed; else if (button === 2) i.otherMouseDown = pressed; else return;
    i.lastMouseClickTime = now;
    this.physics.triggerMouseClick(button, pressed);
  }

  resetInput() {
    const i = this.input;
    i.activeKeys.clear(); i.orderedKeys = []; this.physics.keyGlow.clear();
    [i.leftMouseDown, i.rightMouseDown, i.otherMouseDown].forEach((down, b) => { if (down) this.mouse(b, false, i.now); });
  }

  /** point in canvas units, or null when off the cat. */
  pointerMoved(point, speed, now) {
    if (!point || speed >= 1500 || hitTest(point, this.physics, this.skin) !== 'head') { this.prevPet = null; return; }
    if (this.prevPet) {
      const d = Math.hypot(point.x - this.prevPet.x, point.y - this.prevPet.y);
      if (d <= 1.2) return;
      if (d < 80) this.physics.registerPetStroke(point, d, true, now);
    }
    this.prevPet = point;
  }

  /** Claude Code mood: 'idle' | 'thinking' | 'needsYou'; celebrate throws a short party. */
  setAgentMood(mood, celebrate, now) { this.physics.setAgentMood(mood, celebrate, now); }

  resumeFrames(now) { this.lastFrame = now; this.input.mouseVelocity = { dx: 0, dy: 0 }; }

  /** pointer and frame in screen space with y up, like AppKit. */
  step(pointer, frame, now) {
    const dt = Math.max(0.001, now - this.lastFrame);
    this.lastFrame = now;
    const i = this.input;
    i.now = now;
    const dx = pointer.x - i.mouseScreenPos.x, dy = pointer.y - i.mouseScreenPos.y;
    i.mouseScreenPos = pointer;
    if (Math.hypot(dx, dy) > 0.4) {
      i.lastMouseMoveTime = now;
      i.mouseVelocity = { dx: dx / dt, dy: dy / dt };
    } else {
      const decay = Math.pow(0.82, Math.max(1, dt * 60));
      i.mouseVelocity = { dx: i.mouseVelocity.dx * decay, dy: i.mouseVelocity.dy * decay };
    }
    this.physics.step(dt, frame, i);
  }

  draw(ctx, pixelScale) { draw(ctx, this.physics, this.skin, pixelScale); }
  hit(point) { return hitTest(point, this.physics, this.skin); }
}
