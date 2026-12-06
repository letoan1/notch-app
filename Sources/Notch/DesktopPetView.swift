import AppKit
import Carbon.HIToolbox
import KuroCatEngine
import QuartzCore

@MainActor
final class DesktopPetView: NSView {
    nonisolated static let size = RoostCatScene.size
    private static let settleTime: CFTimeInterval = 2.8
    var onDrop: ((CGPoint) -> Void)?

    private struct Carry {
        let pointer: CGPoint
        let origin: CGPoint
        var destination: CGPoint?
    }

    private let scene = RoostCatScene(pointer: NSEvent.mouseLocation)
    private var displayLink: CADisplayLink?
    private var idleTimer: Timer?
    private var latestActivity = CACurrentMediaTime()
    private var lastDirectInput: CFTimeInterval = 0
    private var frameRate: Float = 0
    private var lowResMotion = false
    private var goingToSleep = false
    private var lastPointer: (position: CGPoint, time: CFTimeInterval)?
    private var pendingPointer: (position: CGPoint, time: CFTimeInterval, canPet: Bool)?
    private var secureInput = false
    private var carry: Carry?
    private var musicSource: String?
    private let deskLayer = DesktopPetDrawingLayer()
    private let petLayer = DesktopPetDrawingLayer()
    private var splitLayers = false
    private var deskWasMoving = true
    private var artworkPose: CGPoint?
    private var holdingMusicArtwork = false
    private var quietRendering = false
    private let focusClock = DesktopPetClock(frame: .zero)
    private var clockTimer: Timer?

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopFrames()
            idleTimer?.invalidate()
            idleTimer = nil
            lastPointer = nil
            pendingPointer = nil
            clockTimer?.invalidate()
            clockTimer = nil
            carry = nil
            artworkPose = nil
            scene.invalidateDrawnPose()
            deskLayer.removeFromSuperlayer()
            petLayer.removeFromSuperlayer()
            scene.setCarried(false)
        } else {
            wantsLayer = true
            layerContentsRedrawPolicy = .onSetNeedsDisplay
            deskLayer.isHidden = !splitLayers
            deskLayer.paint = { [weak self] context in self?.scene.drawDesk(in: context) }
            petLayer.paint = { [weak self] context in
                guard let self else { return }
                if self.splitLayers {
                    self.scene.drawPet(in: context)
                } else {
                    self.scene.draw(in: context)
                }
            }
            layer?.insertSublayer(petLayer, at: 0)
            layer?.insertSublayer(deskLayer, at: 0)
            layoutArtwork()
            if focusClock.superview == nil {
                focusClock.wantsLayer = true
                focusClock.layerContentsRedrawPolicy = .onSetNeedsDisplay
                addSubview(focusClock)
            }
            focusClock.refreshTime()
            scheduleClock()
            wake()
        }
    }

    override func layout() {
        super.layout()
        layoutArtwork()
        let scaleX = bounds.width / Self.size.width
        let scaleY = bounds.height / Self.size.height
        focusClock.frame = CGRect(x: 305 * scaleX, y: 244 * scaleY,
                                  width: 45 * scaleX, height: 32 * scaleY)
    }

    func movePointer(to position: CGPoint, allowPetting: Bool) {
        guard carry == nil else { return }
        guard (pendingPointer?.position ?? lastPointer?.position) != position else { return }
        updateHitTarget(canvasPoint(at: position))
        let now = CACurrentMediaTime()
        pendingPointer = (position, now, allowPetting)
        wake(at: now)
    }

    private func applyPointerMovement() -> CGPoint? {
        guard let pending = pendingPointer else { return nil }
        pendingPointer = nil
        guard carry == nil else { return nil }
        let previous = lastPointer
        lastPointer = (pending.position, pending.time)
        let speed = previous.map {
            hypot(pending.position.x - $0.position.x, pending.position.y - $0.position.y)
                / max(0.001, pending.time - $0.time)
        } ?? 0
        scene.pointerMoved(to: canvasPoint(at: pending.position), speed: speed,
                           canPet: pending.canPet, now: pending.time)
        return pending.position
    }

    private func canvasPoint(at position: CGPoint) -> CGPoint? {
        guard let window, window.frame.contains(position), bounds.width > 0, bounds.height > 0 else { return nil }
        let point = convert(window.convertPoint(fromScreen: position), from: nil)
        return CGPoint(x: point.x * Self.size.width / bounds.width,
                       y: point.y * Self.size.height / bounds.height)
    }

    private func updateHitTarget(_ point: CGPoint?) {
        guard carry == nil, let window else { return }
        let ignoresPointer = point.map { !scene.canGrab(at: $0) } ?? true
        if window.ignoresMouseEvents != ignoresPointer {
            window.ignoresMouseEvents = ignoresPointer
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let pointer = window.convertPoint(toScreen: event.locationInWindow)
        guard let point = canvasPoint(at: pointer), scene.canGrab(at: point) else { return }
        carry = Carry(pointer: pointer, origin: window.frame.origin)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, var carry else { return }
        let pointer = window.convertPoint(toScreen: event.locationInWindow)
        let dx = pointer.x - carry.pointer.x
        let dy = pointer.y - carry.pointer.y
        guard carry.destination != nil || hypot(dx, dy) >= 3 else { return }
        carry.destination = CGPoint(x: carry.origin.x + dx, y: carry.origin.y + dy)
        self.carry = carry
        lastDirectInput = CACurrentMediaTime()
        wake(at: lastDirectInput)
    }

    private func moveCarriedWindow(_ window: NSWindow, to origin: CGPoint) {
        let previous = window.frame.origin
        guard origin != previous else { return }
        let scale = bounds.width / Self.size.width
        scene.setCarried(true, delta: CGVector(dx: (origin.x - previous.x) / scale,
                                              dy: (previous.y - origin.y) / scale))
        window.setFrameOrigin(origin)
    }

    override func mouseUp(with event: NSEvent) {
        guard let carry, let window else { return }
        self.carry = nil
        let pointer = NSEvent.mouseLocation
        if let destination = carry.destination {
            moveCarriedWindow(window, to: destination)
            scene.setCarried(false)
            onDrop?(window.frame.origin)
            let now = CACurrentMediaTime()
            lastPointer = (pointer, now)
            wake(at: now)
        }
        updateHitTarget(canvasPoint(at: pointer))
    }

    func setMusicSource(_ source: String?) {
        guard musicSource != source else { return }
        musicSource = source
        scene.setMusicPlaying(source != nil)
        scene.setMusicPulse(0)
        artworkPose = nil
        scene.invalidateDrawnPose()
        wake()
    }

    /// Claude Code: kính khi đang nghĩ, vẫy tay khi cần bạn.
    func setAgentMood(_ mood: ClaudeMood.Mood) {
        switch mood {
        case .idle: scene.setAgentMood(.idle)
        case .thinking: scene.setAgentMood(.thinking)
        case .needsYou: scene.setAgentMood(.needsYou)
        }
        artworkPose = nil
        wake()
    }

    /// Một lượt Claude Code vừa xong: giơ hai tay, pháo giấy, dấu tích.
    func celebrateAgent() {
        scene.setAgentMood(.idle, celebrate: true)
        artworkPose = nil
        wake()
    }

    func setFocusSession(_ session: FocusTimer.Session?) {
        focusClock.session = session
        scheduleClock()
    }

    private func scheduleClock() {
        clockTimer?.invalidate()
        clockTimer = nil
        guard window != nil, case .running? = focusClock.session else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.focusClock.refreshTime() }
        }
        timer.tolerance = 0.1
        clockTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func key(_ code: CGKeyCode, pressed: Bool) {
        scene.key(code, pressed: pressed)
        artworkPose = nil
        lastDirectInput = CACurrentMediaTime()
        wake(at: lastDirectInput)
    }

    func mouse(_ button: Int, pressed: Bool) {
        scene.mouse(button, pressed: pressed)
        artworkPose = nil
        lastDirectInput = CACurrentMediaTime()
        wake(at: lastDirectInput)
    }

    func reset() {
        let secure = IsSecureEventInputEnabled()
        let needsAnimation = secureInput != secure || scene.hasHeldInput
        secureInput = secure
        scene.resetInput(secure: secure)
        if needsAnimation { wake() }
    }

    func show(_ skin: DesktopPet.Skin) {
        do {
            let data = skin.data
            if skin.resource != nil && data == nil { throw CocoaError(.fileNoSuchFile) }
            try scene.showSkin(data, id: skin.skinID)
        } catch {
            NSLog("Could not load the bundled %@ skin: %@", skin.rawValue, error.localizedDescription)
            scene.showClassicBlack()
        }
        artworkPose = nil
        scene.invalidateDrawnPose()
        wake()
    }

    func wake(at now: CFTimeInterval = CACurrentMediaTime()) {
        latestActivity = now
        idleTimer?.invalidate()
        idleTimer = nil
        if goingToSleep || displayLink == nil {
            goingToSleep = false
            startFrames(at: 30)
        }
    }

    private func startFrames(at rate: Float) {
        guard window != nil else { return }
        let range = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        if let displayLink {
            guard frameRate != rate else { return }
            displayLink.preferredFrameRateRange = range
        } else {
            scene.resumeFrames(at: CACurrentMediaTime())
            let link = displayLink(target: self, selector: #selector(tick))
            link.preferredFrameRateRange = range
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
        frameRate = rate
    }

    private func stopFrames() {
        displayLink?.invalidate()
        displayLink = nil
        frameRate = 0
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        layoutArtwork()
    }

    private func layoutArtwork() {
        guard let window, bounds.width > 0, bounds.height > 0 else { return }
        // Keep Retina raster work bounded as the pet is enlarged.
        let fullScale = max(1, min(window.backingScaleFactor * 0.75, 1.5 * Self.size.width / bounds.width))
        // While the pet moves, rasterize a bit coarser; it redraws sharp once it settles.
        let scale = lowResMotion ? max(1, fullScale * 0.84) : fullScale
        let anchor = CGPoint(x: RoostCatScene.seatAnchor.x / Self.size.width,
                             y: RoostCatScene.seatAnchor.y / Self.size.height)
        // Draw in the display's color space so Core Animation does not convert every frame.
        let space = window.screen?.colorSpace?.cgColorSpace ?? DesktopPetDrawingLayer.sRGB
        guard petLayer.bounds.size != bounds.size || petLayer.contentsScale != scale
                || petLayer.colorSpace != space else { return }
        deskLayer.colorSpace = space
        petLayer.colorSpace = space
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        deskLayer.frame = bounds
        deskLayer.contentsScale = scale
        petLayer.bounds = CGRect(origin: .zero, size: bounds.size)
        petLayer.anchorPoint = anchor
        petLayer.position = CGPoint(x: bounds.minX + bounds.width * anchor.x,
                                    y: bounds.minY + bounds.height * anchor.y)
        petLayer.contentsScale = scale
        petLayer.setAffineTransform(.identity)
        CATransaction.commit()
        artworkPose = nil
        scene.invalidateDrawnPose()
        deskLayer.setNeedsDisplay()
        petLayer.setNeedsDisplay()
    }

    private func scheduleSleep() {
        // Let the final frame stay on screen until the yawn is due.
        let delay = max(0.01, latestActivity + RoostCatScene.idleYawnDelay - CACurrentMediaTime())
        let idleTimer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.idleTimer = nil
                self.goingToSleep = true
                self.startFrames(at: 15)
            }
        }
        self.idleTimer = idleTimer
        RunLoop.main.add(idleTimer, forMode: .common)
    }

    @objc private func tick() {
        guard let window, window.isVisible, !bounds.isEmpty else {
            stopFrames()
            return
        }
        if scene.hasHeldInput || secureInput {
            let secure = IsSecureEventInputEnabled()
            if secure != secureInput {
                secureInput = secure
                scene.resetInput(secure: secure)
            }
        }
        let now = CACurrentMediaTime()
        if let destination = carry?.destination { moveCarriedWindow(window, to: destination) }
        let frame = window.convertToScreen(convert(bounds, to: nil))
        let pointer = applyPointerMovement() ?? NSEvent.mouseLocation
        let musicPlaying = musicSource != nil
        let bass = musicSource.flatMap { AudioSpectrum.shared.currentBass(for: $0) }
        scene.setMusicPulse(CGFloat(bass ?? 0))
        scene.step(pointer: pointer, frame: frame, now: now)
        updateHitTarget(canvasPoint(at: pointer))
        let quietFor = now - latestActivity
        renderFrame(quietMusic: musicPlaying && quietFor >= Self.settleTime && carry == nil && !scene.hasHeldInput)
        if !goingToSleep {
            // Upstream cadence: 60 fps only for direct input, a nearby pointer or self-driven motion.
            let pointerNear = now - latestActivity < 0.12 && frame.insetBy(dx: -24, dy: -24).contains(pointer)
            let active = now - lastDirectInput < 0.8 || scene.hasHeldInput || pointerNear || scene.hasMotion
            // Carrying stays at 60 so the window follows the hand; typing and petting run at 30.
            let rate: Float = carry != nil ? 60 : active ? 30
                : scene.isAsleep ? 15 : scene.hasMusicNotes ? 30 : 20
            startFrames(at: rate)
            let moving = carry != nil || now - latestActivity < 0.3 || scene.hasHeldInput
            if moving != lowResMotion {
                lowResMotion = moving
                layoutArtwork()
            }
        }
        if goingToSleep {
            if quietFor >= RoostCatScene.idleAnimationEnd, !scene.hasTransientAnimation {
                stopFrames()
            }
        } else if quietFor >= Self.settleTime, !musicPlaying, carry?.destination == nil,
                  !scene.hasHeldInput, !scene.hasTransientAnimation {
            stopFrames()
            scheduleSleep()
        }
    }

    private func renderFrame(quietMusic: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let split = scene.canSplitLayers
        let stationaryDesk = split && scene.hasStationaryDesk
        let quiet = quietMusic && stationaryDesk
        // Keep the full live pose during interaction. Only steady music reuses the artwork.
        let holdMusicArtwork = quiet && !scene.musicArtworkIsChanging

        if let artworkPose, holdMusicArtwork, holdingMusicArtwork {
            let pose = scene.musicPose
            let height = max(1, RoostCatScene.seatAnchor.y - artworkPose.y)
            let aspect = (bounds.width / Self.size.width) / (bounds.height / Self.size.height)
            petLayer.setAffineTransform(CGAffineTransform(
                a: 1, b: 0, c: (artworkPose.x - pose.x) * aspect / height,
                d: 1 + (artworkPose.y - pose.y) / height, tx: 0, ty: 0))
            return
        }

        // Skip frames whose pose moved less than a fraction of a point on screen.
        let layoutChanged = split != splitLayers || holdMusicArtwork != holdingMusicArtwork
            || quiet != quietRendering || petLayer.affineTransform() != .identity
            || (!quiet && scene.hasMusicNotes)
        let dirty = scene.dirtyLayers(size: bounds.size)
        guard layoutChanged || dirty.any else { return }
        let repaintPet = layoutChanged || !split || dirty.foreground

        if split && (split != splitLayers || deskWasMoving || !stationaryDesk) {
            deskLayer.setNeedsDisplay()
        }
        if split != splitLayers { deskLayer.isHidden = !split }
        splitLayers = split
        deskWasMoving = !stationaryDesk

        artworkPose = holdMusicArtwork ? scene.musicPose : nil
        holdingMusicArtwork = holdMusicArtwork
        quietRendering = quiet
        scene.setQuietMusicRendering(quiet)
        petLayer.setAffineTransform(.identity)
        if repaintPet { petLayer.setNeedsDisplay() }
        scene.markDrawn(size: bounds.size, foreground: repaintPet)
    }
}

private final class DesktopPetDrawingLayer: CALayer {
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    var paint: ((CGContext) -> Void)?
    var colorSpace: CGColorSpace = DesktopPetDrawingLayer.sRGB
    private var bitmap: CGContext?

    override func display() {
        guard let paint, !bounds.isEmpty else { return }
        let width = Int(ceil(bounds.width * contentsScale))
        let height = Int(ceil(bounds.height * contentsScale))
        if bitmap?.width != width || bitmap?.height != height || bitmap?.colorSpace != colorSpace {
            bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                               bytesPerRow: 0, space: colorSpace,
                               bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                                   | CGBitmapInfo.byteOrder32Little.rawValue)
        }
        guard let bitmap else { return }
        let canvasSize = DesktopPetView.size
        bitmap.clear(CGRect(x: 0, y: 0, width: width, height: height))
        bitmap.saveGState()
        bitmap.translateBy(x: 0, y: CGFloat(height))
        bitmap.scaleBy(x: CGFloat(width) / canvasSize.width, y: -CGFloat(height) / canvasSize.height)
        paint(bitmap)
        bitmap.restoreGState()
        contents = bitmap.makeImage()
    }
}

@MainActor
private final class DesktopPetClock: NSView {
    var session: FocusTimer.Session? {
        didSet {
            isHidden = session == nil
            refreshTime()
            needsDisplay = true
        }
    }
    private var displayedSeconds = 0

    override var isFlipped: Bool { true }

    override func hitTest(_ point: CGPoint) -> NSView? { nil }

    func refreshTime() {
        isHidden = session == nil
        guard let session else { return }
        let seconds = max(0, Int(ceil(session.remaining(at: Date()))))
        guard seconds != displayedSeconds else { return }
        displayedSeconds = seconds
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let session, let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        context.scaleBy(x: bounds.width / 45, y: bounds.height / 32)
        let face = CGRect(x: 1, y: 1, width: 43, height: 30)
        let path = CGPath(roundedRect: face, cornerWidth: 9, cornerHeight: 9, transform: nil)
        let accent = session.phase == .focus
            ? NSColor(srgbRed: 0.76, green: 0.30, blue: 0.25, alpha: 1)
            : NSColor(srgbRed: 0.23, green: 0.49, blue: 0.36, alpha: 1)
        context.addPath(path)
        context.setFillColor(NSColor(srgbRed: 1, green: 0.96, blue: 0.88, alpha: 1).cgColor)
        context.setStrokeColor(accent.cgColor)
        context.setLineWidth(2)
        context.drawPath(using: .fillStroke)
        let text = String(format: "%d:%02d", displayedSeconds / 60, displayedSeconds % 60) as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: accent,
        ]
        let size = text.size(withAttributes: attributes)
        text.draw(at: CGPoint(x: face.midX - size.width / 2, y: face.midY - size.height / 2), withAttributes: attributes)
    }
}
