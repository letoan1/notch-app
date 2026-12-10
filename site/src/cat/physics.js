// Port of CatPhysics (KuroCatEngine/CatPhysics.swift; KuroCat by chanke17, MIT), trimmed to what the Roost
// desk cat uses: keyboard + mouse, petting, hunting, dizzy, yawn and sleep. No tablet, trackpad, gamepad,
// carrying, music or douni skins.
import { canvasPoint, prefersLeftPaw, visualKey } from './keymap.js';

export class Spring1D {
  constructor(v) { this.value = v; this.target = v; this.velocity = 0; }
  step(dt, stiffness = 260, damping = 22) {
    if (this.value === this.target && this.velocity === 0) return;
    const force = (this.target - this.value) * stiffness;
    this.velocity += (force - this.velocity * damping) * dt;
    this.value += this.velocity * dt;
    if (Math.abs(this.target - this.value) < 1e-5 && Math.abs(this.velocity) < 1e-4) { this.value = this.target; this.velocity = 0; }
  }
}
export class Spring2D {
  constructor(x, y) { this.x = new Spring1D(x); this.y = new Spring1D(y); }
  get point() { return { x: this.x.value, y: this.y.value }; }
  setTarget(p) { this.x.target = p.x; this.y.target = p.y; }
  step(dt, stiffness = 340, damping = 25) { this.x.step(dt, stiffness, damping); this.y.step(dt, stiffness, damping); }
}

const rand = (a, b) => a + Math.random() * (b - a);
const clamp01 = (v) => Math.max(0, Math.min(1, v));

export const CANVAS = { width: 360, height: 320 };
export const SEAT = { x: 184, y: 226 };
export const LEFT_PAW_REST = { x: 164, y: 235 };
export const RIGHT_PAW_REST = { x: 204, y: 235 };
export const HIND_FOOT_REST = { x: 214, y: 234 };
export const MOUSE_BASE = { x: 78, y: 258 };
export const IDLE_YAWN = 42;
export const IDLE_SLEEP = 45;

export class CatPhysics {
  constructor() {
    this.skinId = 'builtin:0';
    this.leftPaw = new Spring2D(LEFT_PAW_REST.x, LEFT_PAW_REST.y);
    this.rightPaw = new Spring2D(RIGHT_PAW_REST.x, RIGHT_PAW_REST.y);
    this.hindFoot = new Spring2D(HIND_FOOT_REST.x, HIND_FOOT_REST.y);
    this.hindFootActive = new Spring1D(0);
    this.tailTip = new Spring2D(275, 196);
    this.tailTyping = new Spring1D(0);
    this.tailFlick = new Spring2D(0, 0);
    this.tailCurl = new Spring1D(0);
    this.tailAgility = new Spring1D(0);
    this.tailFlickHold = 0; this.tailFlickCooldown = 0;
    this.bodyShiftX = new Spring1D(0);
    this.bodyTilt = new Spring1D(0);
    this.bodySquash = new Spring1D(1);
    this.headTilt = new Spring1D(0);
    this.headYaw = new Spring1D(0);
    this.headPitch = new Spring1D(0);
    this.headOffsetY = new Spring1D(0);
    this.earFold = new Spring1D(0);
    this.earTwitch = new Spring1D(0);
    this.eyeGaze = new Spring2D(0, 0);
    this.pupilScale = new Spring1D(1);
    this.huntIntensity = new Spring1D(0);
    this.scruffDrag = new Spring1D(0);
    this.scruffSwing = new Spring1D(0);
    this.lieIntensity = new Spring1D(0);
    this.angerIntensity = new Spring1D(0);
    this.dizzyIntensity = new Spring1D(0);
    this.scruffDizzyIntensity = new Spring1D(0);
    this.dizzyPhase = 0;
    this.fastMouseDuration = 0; this.dizzyTimer = 0;
    this.mouseOffset = new Spring2D(0, 0);
    this.mousePressLeft = new Spring1D(0);
    this.mousePressRight = new Spring1D(0);
    this.mousePressMiddle = new Spring1D(0);
    this.leftPawOnMouse = false; this.leftPawTyping = false; this.rightPawTyping = false;
    this.keyGlow = new Map();
    this.floatingKeycaps = [];
    this.sparkles = [];
    this.time = 0; this.tailPhase = 0;
    this.nextBlinkTime = 3.2; this.blinkProgress = 0; this.isBlinking = false; this.blinkTimer = 0;
    this.petHeadIntensity = 0; this.petBodyIntensity = 0;
    this.petStrokeAccumulator = 0; this.lastPetTime = 0; this.isCurrentlyPetting = false; this.petSparkleCooldown = 0;
    this.sleepiness = 0;
    this.musicIntensity = 0; this.musicPhase = 0;
    this.yawnAmount = 0; this.yawnTimer = 0; this.isYawning = false; this.hasYawnedThisIdle = false; this.sleepZCooldown = 0;
    this.recentLeftKey = null; this.recentRightKey = null; this.lastTypedPoint = null;
    this.passwordFieldFocused = false;
    // Fixed in this port (no gamepad, tablet, trackpad or skin swap).
    this.isTabletActive = false; this.isTrackpadActive = false; this.holdsGamepad = false; this.skinSwap = null;
    this.isScruffDragging = false;
    // Roost: Claude Code mood (glasses while thinking, a wave while it waits on you, a party when done).
    this.agentMood = 'idle';
    this.agentGlasses = new Spring1D(0); this.agentWave = new Spring1D(0); this.agentCheer = new Spring1D(0);
    this.agentConfetti = [];
    this.agentWaveUntil = 0; this.agentCheerUntil = 0; this.lastAgentChange = 0; this.lastNow = 0;
  }

  get agentIsAnimating() {
    const n = this.lastNow, near = (s) => Math.abs(s.target - s.value) > 0.004 || Math.abs(s.velocity) > 0.01;
    return n < this.agentWaveUntil || n < this.agentCheerUntil || this.agentConfetti.length > 0
      || near(this.agentGlasses) || near(this.agentWave) || near(this.agentCheer);
  }

  /** mood: 'idle' | 'thinking' | 'needsYou'. */
  setAgentMood(mood, celebrate, now) {
    if (mood === 'needsYou' && this.agentMood !== 'needsYou') this.agentWaveUntil = now + 4.5;
    if (mood !== 'needsYou') this.agentWaveUntil = 0;
    this.agentMood = mood;
    this.lastAgentChange = now;
    this.lastNow = Math.max(this.lastNow, now);
    if (!celebrate) return;
    this.agentCheerUntil = now + 3.2;
    const hx = SEAT.x + this.bodyShiftX.value;
    for (let i = 0; i < 28; i++) {
      const spread = i / 27 * 2 - 1;
      this.agentConfetti.push({ position: { x: hx + spread * 30, y: 70 + rand(-8, 8) },
        velocity: { x: spread * rand(70, 150), y: rand(-210, -120) }, spin: rand(-9, 9), angle: rand(0, Math.PI), hue: i % 6, age: 0 });
    }
  }

  stepAgent(dt, now) {
    this.agentGlasses.target = this.agentMood === 'thinking' ? 1 : 0;
    this.agentWave.target = this.agentMood === 'needsYou' ? 1 : 0;
    this.agentCheer.target = now < this.agentCheerUntil ? 1 : 0;
    this.agentGlasses.step(dt, 140, 18);
    this.agentWave.step(dt, 160, 20);
    this.agentCheer.step(dt, 180, 18);
    for (let i = this.agentConfetti.length - 1; i >= 0; i--) {
      const c = this.agentConfetti[i];
      c.age += dt;
      c.velocity.y += 260 * dt;
      c.velocity.x *= 1 - Math.min(1, dt * 1.6);
      c.position.x += c.velocity.x * dt; c.position.y += c.velocity.y * dt;
      c.angle += c.spin * dt;
      if (c.age >= 2) this.agentConfetti.splice(i, 1);
    }
  }

  get effectiveEyeClosure() {
    const petClose = Math.max(this.petHeadIntensity, this.petBodyIntensity * 0.62);
    const sleepClose = Math.max(this.sleepiness * 0.92, this.yawnAmount * 0.96);
    return this.passwordFieldFocused ? 1 : Math.min(1, Math.max(this.blinkProgress, Math.max(petClose, sleepClose)));
  }
  get breathingOffset() { return Math.sin(this.time * 2.1) * 1.6; }
  get isHappyClosedEyes() { return this.passwordFieldFocused || this.petHeadIntensity > 0.45 || this.agentCheer.value > 0.5; }
  get isBlissfulSquint() { return this.petBodyIntensity > 0.35 && !this.isHappyClosedEyes; }
  get isChangingLie() { return Math.abs(this.lieIntensity.target - this.lieIntensity.value) > 0.02 || Math.abs(this.lieIntensity.velocity) > 0.02; }

  triggerKeyDown(key, now) {
    const vk = visualKey(key);
    this.keyGlow.set(vk, 1);
    this.lastTypedPoint = canvasPoint(vk);
    if (prefersLeftPaw(key)) { this.recentLeftKey = { key: vk, time: now }; this.leftPaw.y.velocity -= 180; }
    else { this.recentRightKey = { key: vk, time: now }; this.rightPaw.y.velocity -= 180; }
    this.bodySquash.velocity -= 1.3;
    this.earTwitch.velocity += prefersLeftPaw(key) ? -3.8 : 3.8;
    this.headTilt.velocity += prefersLeftPaw(key) ? -1.4 : 1.4;
    this.pupilScale.target = 1.16;
    this.sleepiness = 0;
  }

  triggerMouseClick(button, isDown) {
    this.sleepiness = 0;
    if (isDown) {
      const s = button === 0 ? this.mousePressLeft : button === 1 ? this.mousePressRight : this.mousePressMiddle;
      s.target = 1; s.value = Math.max(s.value, 0.35);
      this.leftPaw.y.velocity += button === 0 ? 130 : button === 1 ? 110 : 120;
      this.pupilScale.target = 1.12;
      this.earTwitch.velocity -= 2.2;
    } else {
      (button === 0 ? this.mousePressLeft : button === 1 ? this.mousePressRight : this.mousePressMiddle).target = 0;
    }
  }

  registerPetStroke(p, delta, isHead, now) {
    this.lastPetTime = now;
    this.sleepiness = 0;
    const energy = Math.min(delta / 26, 0.35);
    if (isHead) {
      this.petHeadIntensity = Math.min(1, this.petHeadIntensity + energy + 0.08);
      this.petBodyIntensity = Math.max(this.petBodyIntensity, this.petHeadIntensity * 0.6);
    } else {
      this.petBodyIntensity = Math.min(1, this.petBodyIntensity + energy + 0.07);
    }
    this.petStrokeAccumulator += delta;
    if (!this.isCurrentlyPetting && this.petStrokeAccumulator > 45) this.isCurrentlyPetting = true;
    const dx = (p.x - SEAT.x) / 60;
    this.headTilt.target = Math.max(-0.18, Math.min(0.18, dx * 0.16));
    this.headOffsetY.velocity += 18;
  }

  step(rawDt, frame, input) {
    const totalDt = Math.max(0, Math.min(rawDt, 0.15));
    const sub = totalDt > 1 / 28 ? Math.min(4, Math.ceil(totalDt / (1 / 30))) : 1;
    const dt = totalDt / sub;
    for (let i = 0; i < sub; i++) this.stepSingle(dt, input.now, frame, input);
  }

  stepSingle(dt, now, frame, inp) {
    this.time += dt;
    const kpm = 0; // Roost never feeds InputEngine's own counter, so the desk cat is never angry.
    const activeKeys = this.passwordFieldFocused ? new Set() : inp.activeKeys;
    const orderedKeys = this.passwordFieldFocused ? [] : inp.orderedKeys;
    const vel = inp.mouseVelocity;
    const curLeft = inp.leftMouseDown, curRight = inp.rightMouseDown, curOther = inp.otherMouseDown;
    const lastMove = inp.lastMouseMoveTime, lastClick = inp.lastMouseClickTime, lastKey = inp.lastKeyActivityTime;

    // 1. Petting decay
    if (now - this.lastPetTime > 0.28) {
      this.petHeadIntensity = Math.max(0, this.petHeadIntensity - dt * 1.4);
      this.petBodyIntensity = Math.max(0, this.petBodyIntensity - dt * 1.2);
      if (this.petHeadIntensity < 0.05 && this.petBodyIntensity < 0.05) { this.isCurrentlyPetting = false; this.petStrokeAccumulator = 0; }
    } else if (this.petHeadIntensity > 0.55 || this.petBodyIntensity > 0.55) {
      this.petSparkleCooldown -= dt;
      if (this.petSparkleCooldown <= 0) {
        this.petSparkleCooldown = 0.42;
        this.sparkles.push({ position: { x: SEAT.x + rand(-44, 44), y: 88 + rand(-14, 18) },
          velocity: { x: rand(-10, 10), y: -24 }, age: 0, lifetime: 0.9, isSleepZ: false });
      }
    }

    // 2. Yawn and sleep
    const lastAny = Math.max(lastKey, lastMove, lastClick, this.lastPetTime, this.lastAgentChange);
    const idle = this.agentMood !== 'needsYou' && lastAny > 0 ? now - lastAny : 0;
    const hasInput = activeKeys.size > 0 || curLeft || curRight || curOther;
    if (!hasInput && idle > IDLE_YAWN && !this.isYawning && !this.hasYawnedThisIdle) {
      this.isYawning = true; this.hasYawnedThisIdle = true; this.yawnTimer = 0;
    }
    if (hasInput || idle < 5) {
      this.isYawning = false; this.hasYawnedThisIdle = false;
      this.yawnAmount = Math.max(0, this.yawnAmount - dt * 6);
    } else if (this.isYawning) {
      this.yawnTimer += dt;
      const t = this.yawnTimer;
      if (t < 0.65) { const u = t / 0.65; this.yawnAmount = u * u * (3 - 2 * u); }
      else if (t < 1.55) this.yawnAmount = 1;
      else if (t < 2.35) { const u = (2.35 - t) / 0.8; this.yawnAmount = u * u * (3 - 2 * u); }
      else { this.yawnAmount = 0; this.isYawning = false; }
    } else {
      this.yawnAmount = Math.max(0, this.yawnAmount - dt * 4);
    }
    if (!hasInput && idle > IDLE_SLEEP) {
      const wasSleeping = this.sleepiness > 0.8;
      const target = Math.min(1, (idle - IDLE_SLEEP) / inp.sleepTransitionDuration);
      this.sleepiness += (target - this.sleepiness) * dt * 1.5;
      if (this.sleepiness > 0.8 && (inp.repeatsSleepParticles || !wasSleeping)) {
        this.sleepZCooldown -= dt;
        if (this.sleepZCooldown <= 0) {
          this.sleepZCooldown = 2.6;
          this.sparkles.push({ position: { x: SEAT.x + 42, y: 100 }, velocity: { x: 12, y: -18 }, age: 0, lifetime: 0.9, isSleepZ: true });
        }
      }
    } else {
      this.sleepiness = Math.max(0, this.sleepiness - dt * 5);
      if (!inp.repeatsSleepParticles) this.sleepZCooldown = 0;
    }

    // 2b. Hunting and dizzy from fast mouse movement
    const mouseSpeed = Math.hypot(vel.dx, vel.dy);
    if (this.dizzyTimer <= 0 && mouseSpeed > 1500 && this.petHeadIntensity < 0.25 && this.petBodyIntensity < 0.25) {
      const boost = Math.min(1, (mouseSpeed - 1500) / 1800);
      this.huntIntensity.target = Math.min(1, this.huntIntensity.target + (0.4 + boost * 1.25) * dt);
      this.sleepiness = 0;
    } else {
      this.huntIntensity.target = Math.max(0, this.huntIntensity.target - dt * 1.15);
    }
    this.huntIntensity.step(dt, 85, 16);
    const hunt = clamp01(this.huntIntensity.value);
    if (this.dizzyTimer <= 0 && hunt > 0.42) {
      this.fastMouseDuration += dt;
      if (this.fastMouseDuration >= 10) { this.dizzyTimer = 6; this.fastMouseDuration = 0; this.huntIntensity.target = 0; this.sleepiness = 0; }
    } else if (this.dizzyTimer <= 0) {
      this.fastMouseDuration = Math.max(0, this.fastMouseDuration - dt * 1.5);
    }
    if (this.dizzyTimer > 0) {
      this.dizzyTimer = Math.max(0, this.dizzyTimer - dt);
      this.dizzyIntensity.target = 1; this.dizzyPhase += dt * 7.5;
    } else if (this.fastMouseDuration > 6.8) {
      this.dizzyIntensity.target = Math.min(1, (this.fastMouseDuration - 6.8) / 3.2) * 0.48;
      this.dizzyPhase += dt * 7.5;
    } else {
      this.dizzyIntensity.target = 0;
    }
    this.dizzyIntensity.step(dt, 75, 14);
    const dizzy = clamp01(this.dizzyIntensity.value);

    this.lieIntensity.target = (this.dizzyTimer <= 0 && this.sleepiness > 0.65) ? Math.min(1, (this.sleepiness - 0.65) / 0.3) : 0;
    this.lieIntensity.step(dt, 55, 14);
    const lie = clamp01(this.lieIntensity.value);
    this.angerIntensity.target = 0;
    this.angerIntensity.step(dt, 70, 14);
    const anger = clamp01(this.angerIntensity.value);

    // 3. Limb targets
    const mouseHeld = curLeft || curRight || curOther;
    const clickedRecently = now - lastClick < 0.45;
    const mouseRecent = (now - lastMove < 2.2) || mouseHeld || clickedRecently;
    const mouseActive = (now - lastMove < 0.75) || mouseHeld || clickedRecently;
    const leftC = [], rightC = [];
    for (const k of orderedKeys) (prefersLeftPaw(k) ? leftC : rightC).push(k);
    let leftKey = leftC.length ? leftC[leftC.length - 1] : null;
    let rightKey = rightC.length ? rightC[rightC.length - 1] : null;
    let footKey = null;
    const byX = (a, b) => canvasPoint(a).x - canvasPoint(b).x;
    if (leftKey == null && rightC.length >= 2 && !mouseActive) {
      const s = [...rightC].sort(byX); leftKey = s[0]; rightKey = s[s.length - 1];
    } else if (rightKey == null && leftC.length >= 2) {
      const s = [...leftC].sort(byX); leftKey = s[0]; rightKey = s[s.length - 1];
    }
    if (orderedKeys.length >= 3) footKey = orderedKeys.find((k) => k !== leftKey && k !== rightKey) ?? null;
    else if (mouseActive && leftKey == null && rightC.length >= 2) footKey = rightC.find((k) => k !== rightKey) ?? null;
    if (leftKey == null && this.recentLeftKey) {
      if (now - this.recentLeftKey.time < 0.14) leftKey = this.recentLeftKey.key; else this.recentLeftKey = null;
    }
    if (rightKey == null && this.recentRightKey) {
      if (now - this.recentRightKey.time < 0.14) rightKey = this.recentRightKey.key; else this.recentRightKey = null;
    }

    const velDownY = -vel.dy;
    this.mouseOffset.setTarget({ x: Math.max(-5.5, Math.min(5.5, vel.dx * 0.0045)), y: Math.max(-4.5, Math.min(4.5, velDownY * 0.0045)) });
    this.mouseOffset.step(dt, 120, 16);
    this.mousePressLeft.step(dt, 400, 24);
    this.mousePressRight.step(dt, 400, 24);
    this.mousePressMiddle.step(dt, 400, 24);
    const mo = this.mouseOffset.point;
    const liveMouse = { x: MOUSE_BASE.x + mo.x, y: MOUSE_BASE.y + mo.y };

    if (dizzy > 0.35) {
      this.leftPaw.setTarget(LEFT_PAW_REST); this.leftPawTyping = false; this.leftPawOnMouse = false;
    } else if (leftKey != null) {
      this.leftPaw.setTarget(canvasPoint(leftKey)); this.leftPawTyping = true; this.leftPawOnMouse = false;
    } else if (mouseRecent && this.sleepiness < 0.3) {
      this.leftPaw.setTarget({ x: liveMouse.x + 2, y: liveMouse.y - 3 }); this.leftPawTyping = false; this.leftPawOnMouse = true;
    } else {
      this.leftPaw.setTarget(LEFT_PAW_REST); this.leftPawTyping = false; this.leftPawOnMouse = false;
    }
    if (dizzy > 0.35) { this.rightPaw.setTarget(RIGHT_PAW_REST); this.rightPawTyping = false; }
    else if (rightKey != null) { this.rightPaw.setTarget(canvasPoint(rightKey)); this.rightPawTyping = true; }
    else { this.rightPaw.setTarget(RIGHT_PAW_REST); this.rightPawTyping = false; }

    if (footKey != null) { this.hindFoot.setTarget(canvasPoint(footKey)); this.hindFootActive.target = 1; }
    else { this.hindFoot.setTarget(HIND_FOOT_REST); this.hindFootActive.target = 0; }

    const tailActive = activeKeys.size >= 4;
    this.tailTyping.target = tailActive ? 1 : 0;
    this.tailTyping.step(dt, 180, 24);
    const tailKey = orderedKeys.find((k) => k !== leftKey && k !== rightKey && k !== footKey);
    const tip = this.tailTyping.target > 0 && tailKey ? { ...canvasPoint(tailKey) } : { x: 275, y: 196 };
    tip.y -= this.tailTyping.target * (1 + Math.sin(this.time * 18)) * 3;
    this.tailTip.setTarget(tip);
    this.tailTip.step(dt, 280, 26);

    this.tailFlickHold = Math.max(0, this.tailFlickHold - dt);
    this.tailFlickCooldown = Math.max(0, this.tailFlickCooldown - dt);
    if (this.tailFlickHold <= 0) { this.tailFlick.setTarget({ x: 0, y: 0 }); this.tailCurl.target = 0; this.tailAgility.target = 0; }
    this.tailFlick.step(dt, 150, 12);
    this.tailCurl.step(dt, 135, 10.5);
    this.tailAgility.step(dt, 40, 10);

    // Roost: Claude Code wave / cheer lifts free paws (typing still wins).
    this.lastNow = now;
    this.stepAgent(dt, now);
    if (dizzy <= 0.35) {
      const sx = SEAT.x + this.bodyShiftX.value;
      const cheer = clamp01(this.agentCheer.value);
      const wave = clamp01(this.agentWave.value) * (1 - cheer);
      const bounce = now < this.agentCheerUntil ? Math.sin(this.time * 13) * 5 : 0;
      if (rightKey == null && (cheer > 0.01 || wave > 0.01)) {
        const swing = now < this.agentWaveUntil ? Math.sin(this.time * 10) * 13 : 0;
        const up = { x: sx + 74 + swing * wave, y: 124 + bounce * cheer };
        const b = { x: this.rightPaw.x.target, y: this.rightPaw.y.target }, w = Math.max(cheer, wave);
        this.rightPaw.setTarget({ x: b.x + (up.x - b.x) * w, y: b.y + (up.y - b.y) * w });
        this.rightPawTyping = true;
      }
      if (leftKey == null && cheer > 0.01) {
        const up = { x: sx - 70, y: 124 - bounce * cheer };
        const b = { x: this.leftPaw.x.target, y: this.leftPaw.y.target };
        this.leftPaw.setTarget({ x: b.x + (up.x - b.x) * cheer, y: b.y + (up.y - b.y) * cheer });
        this.leftPawTyping = true; this.leftPawOnMouse = false;
      }
    }
    this.leftPaw.step(dt, 360, 24);
    this.rightPaw.step(dt, 360, 24);
    this.hindFoot.step(dt, 320, 22);
    this.hindFootActive.step(dt, 260, 22);

    // 4. Body lean, squash, head and ears
    let shift = 0, tilt = 0;
    if (this.leftPawOnMouse && !this.rightPawTyping) { shift = -10; tilt = -0.075; }
    else if (this.leftPawOnMouse && this.rightPawTyping) { shift = -3; tilt = (this.rightPaw.point.x - 196) * 0.0008; }
    else if (this.leftPawTyping || this.rightPawTyping) {
      const avg = ((this.leftPawTyping ? this.leftPaw.point.x : 184) + (this.rightPawTyping ? this.rightPaw.point.x : 184)) * 0.5;
      shift = (avg - 184) * 0.14; tilt = (avg - 184) * 0.0011;
    }
    this.bodyShiftX.target = Math.max(-16, Math.min(16, shift));
    this.bodyTilt.target = Math.max(-0.12, Math.min(0.12, tilt));
    this.bodySquash.target = 1 - hunt * 0.11;
    const classic = this.skinId === 'builtin:0' ? lie * lie * (3 - 2 * lie) : 0;
    this.classicSleepBlend = classic;
    this.headOffsetY.target = (this.leftPawTyping || this.rightPawTyping) ? 3.5 : (this.sleepiness * 5 * (1 - classic) + hunt * 10.5);
    this.earFold.target = Math.max(this.petHeadIntensity * 0.7, this.petBodyIntensity * 0.45) + this.sleepiness * 0.25 * (1 - classic)
      - hunt * 0.18 + anger * 0.45 + dizzy * 0.35;
    this.earTwitch.target = 0;
    this.bodyShiftX.step(dt, 140, 18);
    this.bodyTilt.step(dt, 140, 18);
    this.bodySquash.step(dt, 280, 18);
    this.headOffsetY.step(dt, 180, 19);
    this.earFold.step(dt, 120, 16);
    this.earTwitch.step(dt, 320, 16);

    // 5. Head turn and gaze toward the pointer (screen coordinates, y up, like AppKit)
    const typingRecently = activeKeys.size > 0 || now - lastKey < 0.65;
    const movedRecently = now - lastMove < 1.2;
    const eye = { x: SEAT.x + this.bodyShiftX.value, y: 124 + this.headOffsetY.value };
    const scale = Math.max(0.2, frame.width / CANVAS.width);
    const hx = frame.x + eye.x * scale, hy = frame.y + frame.height - eye.y * scale;
    const curDx = (inp.mouseScreenPos.x - hx) / 290;
    const curDy = -(inp.mouseScreenPos.y - hy) / 260;
    const mag = Math.hypot(curDx, curDy), cl = Math.min(1, mag);
    const cnx = mag > 0.001 ? (curDx / mag) * cl : 0, cny = mag > 0.001 ? (curDy / mag) * cl : 0;
    let lx, ly;
    const kp = this.lastTypedPoint;
    if (typingRecently && !movedRecently && kp) {
      lx = Math.max(-0.85, Math.min(0.85, (kp.x - eye.x) / 95));
      ly = Math.max(-0.3, Math.min(0.92, (kp.y - eye.y) / 125));
    } else if (typingRecently && movedRecently && kp) {
      lx = cnx * 0.72 + Math.max(-0.85, Math.min(0.85, (kp.x - eye.x) / 95)) * 0.28;
      ly = cny * 0.72 + 0.25;
    } else { lx = cnx; ly = cny; }
    if (this.sleepiness > 0.45) { this.headYaw.target = 0; this.headPitch.target = 0.45 * this.sleepiness * (1 - classic); }
    else { this.headYaw.target = Math.max(-1, Math.min(1, lx)); this.headPitch.target = Math.max(-1, Math.min(1, ly)); }
    const hs = 88 + hunt * 75, hd = 14.5 + hunt * 4.5;
    this.headYaw.step(dt, hs, hd);
    this.headPitch.step(dt, hs, hd);
    if (now - this.lastPetTime > 0.28) {
      this.headTilt.target = (this.bodyTilt.target * 0.45 + this.headYaw.value * (0.11 + hunt * 0.05)
        - this.headYaw.value * this.headPitch.value * 0.04 + lie * 0.12) * (1 - classic);
    }
    this.headTilt.step(dt, 130, 16);
    this.eyeGaze.setTarget({ x: lx * 0.88, y: ly * 0.85 });
    this.eyeGaze.step(dt, 210 + hunt * 80, 21);
    if (this.hindFootActive.value > 0.3) this.pupilScale.target = 1.24;
    else if (now - lastKey > 0.45 && now - lastClick > 0.45) this.pupilScale.target = 1;
    this.pupilScale.step(dt, 150, 18);

    // 6. Blink
    if (this.isBlinking) {
      this.blinkTimer += dt;
      if (this.blinkTimer >= 0.14) { this.isBlinking = false; this.blinkProgress = 0; this.nextBlinkTime = this.time + rand(2.6, 5.6); }
      else this.blinkProgress = Math.sin((this.blinkTimer / 0.14) * Math.PI);
    } else if (this.time >= this.nextBlinkTime && this.sleepiness < 0.5 && this.petHeadIntensity < 0.3 && hunt < 0.35) {
      this.isBlinking = true; this.blinkTimer = 0;
    }

    // 7. Tail wag speed
    const tailSpeed = 1.85 + Math.min(2.4, kpm / 160) + Math.max(this.petHeadIntensity, this.petBodyIntensity) * 1.4
      + hunt * 2.8 + clamp01(this.tailAgility.value) * 3.2 + anger * 3.5 - this.sleepiness * 1.1;
    this.tailPhase += dt * tailSpeed;

    // 8. Key glow
    if (activeKeys.size || this.keyGlow.size) {
      const va = new Set([...activeKeys].map(visualKey));
      for (const [k, v] of this.keyGlow) {
        if (va.has(k)) this.keyGlow.set(k, 1);
        else { const n = v - dt * 4.5; if (n <= 0.01) this.keyGlow.delete(k); else this.keyGlow.set(k, n); }
      }
      for (const k of va) this.keyGlow.set(k, 1);
    }

    // 10. Sparkles
    for (let i = this.sparkles.length - 1; i >= 0; i--) {
      const s = this.sparkles[i];
      s.age += dt; s.position.x += s.velocity.x * dt; s.position.y += s.velocity.y * dt;
      if (s.age >= s.lifetime) this.sparkles.splice(i, 1);
    }
  }
}
