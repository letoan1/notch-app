import AppKit
import QuartzCore

/// Roost supplies physical input and owns the window. The engine owns pose and rendering.
/// Upstream: chanke17/KuroCat at 202bcc396da0ec8145b4658adb415671a2fb25a5 (MIT).
@MainActor
public final class RoostCatScene {
    public nonisolated static let size = CatPhysics.canvasSize
    public static let idleYawnDelay = CatPhysics.idleYawnDelay
    public static let idleAnimationEnd = CatPhysics.idleSleepDelay + 5
    public static let seatAnchor = CatPhysics.seatAnchor

    let physics = CatPhysics()
    private var input: ScriptedFrameInput
    private var lastFrame: CFTimeInterval
    private var previousPetPoint: CGPoint?

    public init(pointer: CGPoint, now: CFTimeInterval = CACurrentMediaTime()) {
        CatSettings.shared.roostSkin = .builtIn(.classicBlack)
        lastFrame = now
        input = ScriptedFrameInput(now: now, activeKeys: [], orderedKeys: [], mouseScreenPos: pointer,
                                   mouseVelocity: .zero, leftMouseDown: false, rightMouseDown: false,
                                   lastMouseMoveTime: now, lastMouseClickTime: 0, lastKeyActivityTime: 0,
                                   sleepTransitionDuration: 1.5, repeatsSleepParticles: false)
    }

    public var hasHeldInput: Bool {
        !input.activeKeys.isEmpty || input.leftMouseDown || input.rightMouseDown || input.otherMouseDown
    }

    public var hasTransientAnimation: Bool {
        physics.isBlinking || physics.dizzyIntensity.value > 0.02 || !physics.sparkles.isEmpty
            || !physics.floatingKeycaps.isEmpty || !physics.keyGlow.isEmpty
            || physics.scruffDrag.value > 0.01 || physics.musicIntensity > 0.01
    }

    public func canGrab(at point: CGPoint) -> Bool {
        CatRenderer.hitTest(point: point, physics: physics, showPermissionPill: false) == .head
    }

    public func setCarried(_ carried: Bool, delta: CGVector = .zero) {
        previousPetPoint = nil
        physics.setDragging(carried, dragDx: delta.dx, dragDy: delta.dy)
    }

    public func setMusicPlaying(_ playing: Bool) {
        physics.isMusicPlaying = playing
        physics.lastMusicChange = CACurrentMediaTime()
    }

    public func setMusicPulse(_ pulse: CGFloat) {
        physics.liveMusicPulse = pulse
    }

    public func setQuietMusicRendering(_ enabled: Bool) {
        physics.reuseQuietGeometry = enabled
    }

    public var musicArtworkIsChanging: Bool {
        physics.isBlinking || !physics.sparkles.isEmpty || physics.musicIntensity < 0.96
    }

    public var musicPose: CGPoint {
        let head = CatRenderer.headPosition(physics, skin: CatSettings.shared.activeSkin)
        return CGPoint(x: head.x + physics.headTilt.value * 40,
                       y: head.y + physics.headPitch.value * 12)
    }

    public var canSplitLayers: Bool {
        CatRenderer.canSplitLayers(physics: physics, skin: CatSettings.shared.activeSkin)
    }

    public var hasStationaryDesk: Bool {
        !CatSettings.shared.showsKeyboardMarquee && !physics.isTabletActive && !physics.isTrackpadActive
            && physics.keyGlow.isEmpty
            && physics.dizzyIntensity.value < 0.01 && physics.huntIntensity.value < 0.01
            && max(physics.mousePressLeft.value, physics.mousePressRight.value, physics.mousePressMiddle.value) < 0.01
            && hypot(physics.mouseOffset.point.x, physics.mouseOffset.point.y) < 0.15
    }

    public func resumeFrames(at now: CFTimeInterval) {
        lastFrame = now
        input.mouseVelocity = .zero
    }

    public func showClassicBlack() {
        CatSettings.shared.roostSkin = .builtIn(.classicBlack)
    }

    public func showGingerTabby(from data: Data) throws {
        var skin = try SkinSpec.parse(data)
        skin.id = "roost:ginger-tabby"
        skin.roundEyes = true
        CatSettings.shared.roostSkin = skin
    }

    public func showGoldenShaded(from data: Data) throws {
        var skin = try SkinSpec.parse(data)
        skin.id = "roost:golden-shaded"
        skin.roundEyes = true
        CatSettings.shared.roostSkin = skin
    }

    public func key(_ code: UInt16, pressed: Bool, now: CFTimeInterval = CACurrentMediaTime()) {
        guard let key = PhysicalKey.fromCGKeyCode(code) else { return }
        if pressed {
            guard input.activeKeys.insert(key).inserted else { return }
            input.orderedKeys.append(key)
            input.lastKeyActivityTime = now
            physics.triggerKeyDown(key, at: now)
        } else if input.activeKeys.remove(key) != nil {
            input.orderedKeys.removeAll { $0 == key }
            input.lastKeyActivityTime = now
        }
    }

    public func mouse(_ button: Int, pressed: Bool, now: CFTimeInterval = CACurrentMediaTime()) {
        switch button {
        case 0: input.leftMouseDown = pressed
        case 1: input.rightMouseDown = pressed
        case 2: input.otherMouseDown = pressed
        default: return
        }
        input.lastMouseClickTime = now
        physics.triggerMouseClick(button: button, isDown: pressed)
    }

    public func resetInput(secure: Bool = false) {
        physics.passwordFieldFocused = secure
        input.activeKeys.removeAll()
        input.orderedKeys.removeAll()
        physics.keyGlow.removeAll()
        for (button, down) in [input.leftMouseDown, input.rightMouseDown, input.otherMouseDown].enumerated() where down {
            mouse(button, pressed: false)
        }
    }

    public func pointerMoved(to point: CGPoint?, speed: CGFloat, canPet: Bool,
                             now: CFTimeInterval = CACurrentMediaTime()) {
        guard canPet, speed < 1500, let point,
              CatRenderer.hitTest(point: point, physics: physics, showPermissionPill: false) == .head else {
            previousPetPoint = nil
            return
        }
        if let previousPetPoint {
            let distance = hypot(point.x - previousPetPoint.x, point.y - previousPetPoint.y)
            guard distance > 1.2 else { return }
            if distance < 80 {
                physics.registerPetStroke(canvasPoint: point, delta: distance, isHead: true, at: now)
            }
        }
        previousPetPoint = point
    }

    public func step(pointer: CGPoint, frame: CGRect, now: CFTimeInterval = CACurrentMediaTime()) {
        let dt = max(0.001, now - lastFrame)
        lastFrame = now
        input.now = now
        let dx = pointer.x - input.mouseScreenPos.x
        let dy = pointer.y - input.mouseScreenPos.y
        input.mouseScreenPos = pointer
        if hypot(dx, dy) > 0.4 {
            input.lastMouseMoveTime = now
            input.mouseVelocity = CGVector(dx: dx / dt, dy: dy / dt)
        } else {
            let decay = pow(0.82, max(1, dt * 60))
            input.mouseVelocity.dx *= decay
            input.mouseVelocity.dy *= decay
        }
        physics.step(dt: dt, windowFrameInScreen: frame, scripted: input)
    }

    public func draw(in context: CGContext) {
        CatRenderer.draw(in: context, physics: physics, showPermissionPill: false, isPreview: true)
    }

    public func drawDesk(in context: CGContext) {
        CatRenderer.drawBackdrop(in: context, physics: physics, isPreview: true)
    }

    public func drawPet(in context: CGContext) {
        CatRenderer.drawForeground(in: context, physics: physics, isPreview: true)
    }
}
