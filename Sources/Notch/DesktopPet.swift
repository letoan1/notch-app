import AppKit
import Carbon.HIToolbox
import Combine
import CoreGraphics
import KuroCatEngine
import SwiftUI

@MainActor
final class DesktopPet: ObservableObject {
    static let shared = DesktopPet()

    enum Skin: String, CaseIterable, Identifiable {
        case classicBlack = "Classic Black"
        case caPheSua = "Ca-Phe-Sua"
        case bacXiu = "Bac-Xiu"
        case matcha = "Matcha"
        case khoaiMon = "Khoai-Mon"
        case traSua = "Tra-Sua"
        case meDen = "Me-Den"
        case tamThe = "Tam-The"

        var id: String { rawValue }

        /// Bundled `.kurocat` file; Classic Black is built into the engine.
        var resource: String? {
            self == .classicBlack ? nil : rawValue
        }

        var skinID: String { rawValue.lowercased().replacingOccurrences(of: " ", with: "-") }

        var data: Data? {
            guard let resource, let url = Bundle.main.url(forResource: resource, withExtension: "kurocat") else { return nil }
            return try? Data(contentsOf: url)
        }

        var title: String {
            switch self {
            case .classicBlack: "Classic Black"
            case .caPheSua: "Cà phê sữa"
            case .bacXiu: "Bạc xỉu"
            case .matcha: "Matcha"
            case .khoaiMon: "Khoai môn"
            case .traSua: "Trà sữa"
            case .meDen: "Mè đen"
            case .tamThe: "Tam thể"
            }
        }

        var blurb: String {
            switch self {
            case .classicBlack: L("Mèo mun mắt xanh chanh, kiểu gốc của KuroCat", "The original jet black cat with lime eyes")
            case .caPheSua: L("Nâu cà phê, yếm sữa, mắt xanh lá", "Coffee brown with a milky bib and green eyes")
            case .bacXiu: L("Trắng sữa, mặt và đuôi nhuốm nâu cà phê", "Milk white, a coffee tint on face and tail")
            case .matcha: L("Xanh trà xám, sọc trên trán, mắt vàng mật", "Grey green tea with forehead stripes and honey eyes")
            case .khoaiMon: L("Tím khoai môn, má bầu, mắt vàng chanh", "Taro purple, round cheeks and lemon eyes")
            case .traSua: L("Màu trà sữa, lưng lấm tấm trân châu", "Milk tea fur with a few tapioca pearls")
            case .meDen: L("Xám than rắc mè, ngồi gõ phím rất nghiêm túc", "Charcoal sprinkled with sesame, very serious about typing")
            case .tamThe: L("Tam thể kem, cam, đen, mắt xanh ngọc", "Calico in cream, orange and black with teal eyes")
            }
        }

        /// Coats that shipped before 1.7.1, mapped to the closest current one.
        static func migrated(_ saved: String) -> Skin {
            switch saved {
            case "Ginger Tabby", "Little Fox", "Golden Shaded": .caPheSua
            case "Mochi Calico": .tamThe
            case "Peach Cream": .traSua
            case "Blue Smoke": .khoaiMon
            case "Tuxedo", "Tortie": .meDen
            default: Skin(rawValue: saved) ?? .classicBlack
            }
        }
    }

    enum Size: Int, CaseIterable {
        case tiny = 50
        case mini = 60
        case small = 75
        case standard = 100
        case large = 125
        case extraLarge = 150

        var scale: CGFloat { CGFloat(rawValue) / 100 }
    }

    @Published private(set) var enabled = false
    @Published private(set) var inputActive = false
    @Published private(set) var skin: Skin = .classicBlack
    @Published private(set) var size: Size = .standard

    private let defaults = UserDefaults.standard
    private var panel: NSPanel?
    private var view: DesktopPetView?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var observers: [NSObjectProtocol] = []
    private var wakeObservers: [NSObjectProtocol] = []
    private var paused = false
    private var sharingChange: AnyCancellable?
    private var musicChange: AnyCancellable?
    private var clockChange: AnyCancellable?
    private var agentChange: AnyCancellable?
    private var agentFinished: AnyCancellable?
    private var musicSource: String?
    private var lastPosition: CGPoint?
    private var pointerMonitors: [Any] = []

    func start(media: NowPlaying) {
        enabled = defaults.bool(forKey: "desktopPet.enabled")
        if let saved = defaults.string(forKey: "desktopPet.skin") {
            skin = Skin.migrated(saved)
        }
        size = Size(rawValue: defaults.integer(forKey: "desktopPet.size")) ?? .standard
        if let x = defaults.object(forKey: "desktopPet.x") as? Double,
           let y = defaults.object(forKey: "desktopPet.y") as? Double, x.isFinite, y.isFinite {
            lastPosition = CGPoint(x: x, y: y)
        }
        musicChange = media.$track.map { $0?.isPlaying == true ? $0?.bundleID : nil }.removeDuplicates().sink { [weak self] source in
            self?.musicSource = source
            self?.view?.setMusicSource(source)
        }
        clockChange = FocusTimer.shared.$session.sink { [weak self] session in
            self?.view?.setFocusSession(session)
        }
        agentChange = ClaudeMood.shared.$mood.removeDuplicates().sink { [weak self] mood in
            self?.view?.setAgentMood(mood)
        }
        agentFinished = ClaudeMood.shared.finished.sink { [weak self] in
            self?.view?.celebrateAgent()
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.placePanel() } })
        let workspace = NSWorkspace.shared.notificationCenter
        wakeObservers.append(workspace.addObserver(
            forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.setPaused(true) } })
        wakeObservers.append(workspace.addObserver(
            forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.setPaused(false) } })
        sharingChange = SettingsStore.shared.$hideInScreenShare.sink { [weak self] hidden in
            self?.panel?.sharingType = hidden ? .none : .readOnly
        }
        refresh()
    }

    func setEnabled(_ enabled: Bool) {
        self.enabled = enabled
        defaults.set(enabled, forKey: "desktopPet.enabled")
        refresh()
    }

    func selectSkin(_ skin: Skin) {
        self.skin = skin
        defaults.set(skin.rawValue, forKey: "desktopPet.skin")
        view?.show(skin)
    }

    func selectSize(_ size: Size) {
        self.size = size
        defaults.set(size.rawValue, forKey: "desktopPet.size")
        placePanel()
    }

    func requestInput() {
        defaults.set(true, forKey: "desktopPet.inputRequested")
        if CGPreflightListenEventAccess() || CGRequestListenEventAccess() {
            startInput()
        } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    func disableInput() {
        defaults.set(false, forKey: "desktopPet.inputRequested")
        stopInput()
    }

    private func setPaused(_ paused: Bool) {
        self.paused = paused
        refresh()
    }

    private func refresh() {
        guard enabled, !paused else {
            stopInput()
            stopPointerTracking()
            panel?.orderOut(nil)
            panel?.contentView = nil
            view = nil
            panel = nil
            return
        }
        if panel == nil {
            let rect = NSRect(origin: .zero, size: DesktopPetView.size)
            let view = DesktopPetView(frame: rect)
            view.autoresizingMask = [.width, .height]
            view.show(skin)
            view.setMusicSource(musicSource)
            view.setFocusSession(FocusTimer.shared.session)
            view.setAgentMood(ClaudeMood.shared.mood)
            view.onDrop = { [weak self] point in
                guard let self else { return }
                self.lastPosition = point
                self.placePanel()
                guard let origin = self.panel?.frame.origin else { return }
                self.lastPosition = origin
                self.defaults.set(Double(origin.x), forKey: "desktopPet.x")
                self.defaults.set(Double(origin.y), forKey: "desktopPet.y")
            }
            let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.acceptsMouseMovedEvents = true
            panel.hidesOnDeactivate = false
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            panel.contentView = view
            self.view = view
            self.panel = panel
        }
        placePanel()
        startPointerTracking()
        if defaults.bool(forKey: "desktopPet.inputRequested") && CGPreflightListenEventAccess() {
            startInput()
        }
    }

    private func placePanel() {
        let canvas = DesktopPetView.size
        let savedFrame = lastPosition.map {
            CGRect(origin: $0, size: CGSize(width: canvas.width * size.scale, height: canvas.height * size.scale))
        }
        let savedScreen = savedFrame.flatMap { frame in
            NSScreen.screens
                .map { ($0, $0.frame.intersection(frame)) }
                .filter { !$0.1.isEmpty }
                .max { $0.1.width * $0.1.height < $1.1.width * $1.1.height }?.0
        }
        guard let panel, let screen = savedScreen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let scale = min(size.scale, max(1, visible.width - 24) / canvas.width,
                        max(1, visible.height - 18) / canvas.height)
        let width = canvas.width * scale
        let height = canvas.height * scale
        panel.sharingType = SettingsStore.shared.hideInScreenShare ? .none : .readOnly
        let origin = savedScreen == nil ? nil : lastPosition
        let x = max(visible.minX, min(origin?.x ?? visible.maxX - width - 24, visible.maxX - width))
        let y = max(visible.minY, min(origin?.y ?? visible.minY + 18, visible.maxY - height))
        panel.setFrame(CGRect(x: x, y: y,
                              width: width, height: height), display: true)
        panel.orderFrontRegardless()
        view?.needsLayout = true  // may have moved to a display with another color space
        view?.wake()
    }

    private func startPointerTracking() {
        guard pointerMonitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            let shouldPet = event.type == .mouseMoved
            MainActor.assumeIsolated { self?.updatePointer(allowPetting: shouldPet) }
        }) { pointerMonitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            let shouldPet = event.type == .mouseMoved
            MainActor.assumeIsolated { self?.updatePointer(allowPetting: shouldPet) }
            return event
        }) { pointerMonitors.append(monitor) }
    }

    private func stopPointerTracking() {
        pointerMonitors.forEach(NSEvent.removeMonitor)
        pointerMonitors.removeAll()
    }

    private func updatePointer(allowPetting: Bool) {
        view?.movePointer(to: NSEvent.mouseLocation, allowPetting: allowPetting)
    }

    private func startInput() {
        guard view != nil, tap == nil, CGPreflightListenEventAccess() else { return }
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .leftMouseDown, .leftMouseUp,
                                    .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
                                          options: .listenOnly, eventsOfInterest: mask,
                                          callback: { _, type, event, pointer in
            if let pointer {
                let pet = Unmanaged<DesktopPet>.fromOpaque(pointer).takeUnretainedValue()
                MainActor.assumeIsolated { pet.receive(type, event: event) }
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: pointer),
              let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return }
        self.tap = tap
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        inputActive = true
    }

    private func stopInput() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
        inputActive = false
        view?.reset()
    }

    private func receive(_ type: CGEventType, event: CGEvent) {
        guard let view else { return }
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            view.reset()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        // Chỉ dùng mã vị trí của phím để vẽ, bỏ qua khi macOS bật Secure Input.
        guard !IsSecureEventInputEnabled() else {
            view.reset()
            return
        }
        switch type {
        case .keyDown, .keyUp, .flagsChanged:
            let code = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
            let pressed = type == .keyDown ||
                (type == .flagsChanged && CGEventSource.keyState(.combinedSessionState, key: code))
            view.key(code, pressed: pressed)
        case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp:
            let button = Int(event.getIntegerValueField(.mouseEventButtonNumber))
            let pressed = type == .leftMouseDown || type == .rightMouseDown || type == .otherMouseDown
            view.mouse(button, pressed: pressed)
        default:
            break
        }
    }
}

struct DesktopPetSettings: View {
    @ObservedObject private var pet = DesktopPet.shared
    var body: some View {
        SSection(L("Thú cưng trên desktop", "Desktop pet"),
                 note: L("Rê chuột qua trán để vuốt ve.", "Rub its forehead with the pointer to pet it.")) {
            SBlock(divider: false) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 10)], spacing: 10) {
                    ForEach(DesktopPet.Skin.allCases) { skin in
                        SChoiceCard(title: skin.title, subtitle: skin.blurb, selected: pet.skin == skin, height: 104,
                                    action: { pet.selectSkin(skin) }) {
                            DesktopPetPreview(skin: skin)
                        }
                    }
                }
            }
            SRow("arrow.up.left.and.arrow.down.right", L("Kích thước", "Size")) {
                SPicker(Binding(get: { pet.size }, set: { pet.selectSize($0) }),
                        DesktopPet.Size.allCases, title: { "\($0.rawValue)%" })
            }
            SToggleRow(icon: "macwindow", title: L("Hiện ở góc màn hình", "Show in screen corner"),
                       divider: true,
                       isOn: Binding(get: { pet.enabled }, set: { pet.setEnabled($0) }))
            if pet.enabled {
                SRow("keyboard", L("Gõ và bấm chuột theo bạn", "Mirror keys and clicks"),
                     detail: L("Cần quyền Giám sát đầu vào. Hoạt ảnh chỉ dùng mã vị trí phím đang nhấn.",
                               "Requires Input Monitoring. The animation only uses the physical positions of pressed keys."),
                     divider: false) {
                    Button(pet.inputActive ? L("Tắt", "Turn off") : L("Bật", "Enable")) {
                        if pet.inputActive { pet.disableInput() } else { pet.requestInput() }
                    }.buttonStyle(SButtonStyle())
                }
            }
        }
    }
}

/// Ảnh mèo ngồi trước bàn phím, render một lần mỗi skin rồi giữ lại.
private struct DesktopPetPreview: View {
    let skin: DesktopPet.Skin

    @MainActor private static var cache: [DesktopPet.Skin: NSImage] = [:]

    @MainActor private static func image(for skin: DesktopPet.Skin) -> NSImage? {
        if let cached = cache[skin] { return cached }
        let canvas = DesktopPetView.size
        guard let cg = RoostCatScene.previewImage(skin.data, id: skin.skinID, pixelWidth: 360) else { return nil }
        let image = NSImage(cgImage: cg, size: canvas)
        cache[skin] = image
        return image
    }

    var body: some View {
        ZStack {
            Color.primary.opacity(0.06)
            if let image = Self.image(for: skin) {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                    .padding(.top, 4)
            }
        }
    }
}

