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
            || physics.agentIsAnimating
    }

    /// Upstream `hasMotion`: something on screen animates on its own, so keep the full frame rate.
    public var hasMotion: Bool {
        let p = physics
        let asleep = p.sleepiness >= 0.95
        return p.sparkles.contains { !$0.isSleepZ } || !p.floatingKeycaps.isEmpty || p.isSkinSwapping
            || !p.keyGlow.isEmpty || !p.tabletTrail.isEmpty || p.kbSparkTimer > 0.005
            || p.petHeadIntensity > 0.02 || p.petBodyIntensity > 0.02
            || p.huntIntensity.value > 0.02 || p.scruffDrag.value > 0.02 || p.isChangingLie
            || abs(p.scruffSwing.value) > 0.01 || abs(p.scruffSwingY.value) > 0.01
            || abs(p.scruffTailSwing.value) > 0.01
            || abs(p.kbImpactY.value) > 0.01 || abs(p.kbImpactTilt.value) > 0.01
            || p.angerIntensity.value > 0.02 || p.dizzyIntensity.value > 0.02
            || p.scruffDizzyIntensity.value > 0.02 || p.mousePressMiddle.value > 0.02
            // Unlike upstream, music alone stays at the 30 fps idle cadence (notes still draw every frame).
            || p.isYawning || (!asleep && p.isBlinking) || p.agentIsAnimating
    }

    public var isAsleep: Bool { physics.sleepiness >= 0.95 }

    /// Music notes drift by musicPhase, which the pose diff does not see: they need every frame.
    public var hasMusicNotes: Bool { physics.musicIntensity > 0.01 && !physics.reuseQuietGeometry }

    private var drawnPose: RenderedPose?
    private var drawnForeground: RenderedPose?

    private func pose(size: CGSize) -> RenderedPose {
        let settings = CatSettings.shared
        return RenderedPose(physics: physics, settings: settings, skin: settings.activeSkin, size: size,
                            showPermissionPill: false, permissionPillText: "")
    }

    /// Which layers need repainting since the last frame drawn, at this on-screen size.
    public func dirtyLayers(size: CGSize) -> (any: Bool, foreground: Bool) {
        let current = pose(size: size)
        let any = drawnPose.map { current.visiblyDiffers(from: $0) } ?? true
        let foreground = drawnForeground.map { current.foregroundDiffers(from: $0) } ?? true
        return (any, foreground)
    }

    public func markDrawn(size: CGSize, foreground: Bool) {
        let current = pose(size: size)
        drawnPose = current
        if foreground { drawnForeground = current }
    }

    public func invalidateDrawnPose() {
        drawnPose = nil
        drawnForeground = nil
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

    /// Claude Code mood: glasses while thinking, a wave while it waits on you, `celebrate` throws a short party.
    public func setAgentMood(_ mood: AgentMood, celebrate: Bool = false) {
        physics.setAgentMood(mood, celebrate: celebrate)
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

    /// Wears a bundled `.kurocat` skin; `nil` data means Classic Black.
    public func showSkin(_ data: Data?, id: String) throws {
        CatSettings.shared.roostSkin = try Self.skin(data, id: id)
    }

    private static func skin(_ data: Data?, id: String) throws -> SkinSpec {
        guard let data else { return .builtIn(.classicBlack) }
        var skin = try SkinSpec.parse(data)
        skin.id = "roost:" + id
        skin.roundEyes = true
        return skin
    }

    /// Renders a settled sitting pose for the skin picker, without touching the live pet's state.
    public static func previewImage(_ data: Data?, id: String, pixelWidth: Int) -> CGImage? {
        guard let skin = try? skin(data, id: id) else { return nil }
        let saved = CatSettings.shared.roostSkin
        CatSettings.shared.roostSkin = skin
        defer { CatSettings.shared.roostSkin = saved }

        let physics = CatPhysics()
        let frame = CGRect(origin: .zero, size: size)
        let input = ScriptedFrameInput(now: 0, activeKeys: [], orderedKeys: [],
                                       mouseScreenPos: CGPoint(x: frame.midX + 30, y: frame.midY - 40),
                                       mouseVelocity: .zero, leftMouseDown: false, rightMouseDown: false,
                                       lastMouseMoveTime: 0, lastMouseClickTime: 0, lastKeyActivityTime: 0)
        var frameInput = input
        for i in 1...45 {
            frameInput.now = Double(i) / 60
            physics.step(dt: 1.0 / 60, windowFrameInScreen: frame, scripted: frameInput)
        }

        let width = max(1, pixelWidth)
        let height = max(1, Int((CGFloat(width) * size.height / size.width).rounded()))
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                                      | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: CGFloat(width) / size.width, y: -CGFloat(height) / size.height)
        CatRenderer.draw(in: ctx, physics: physics, showPermissionPill: false, isPreview: true)
        return ctx.makeImage()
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
