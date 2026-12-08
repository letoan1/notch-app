import AppKit
import Combine
import FaceUnlockKit
import SwiftUI

// MARK: - Nhạc trên màn hình khoá

/// Widget nhạc trên màn hình khoá: ảnh bìa, tên bài, tiến độ, nút ⏮ ⏯ ⏭.
/// Đưa lên màn hình khoá bằng SkyLight (cùng cách với mở khoá bằng khuôn mặt), chỉ tồn tại khi máy đang khoá.
@MainActor
final class LockScreenMusic: ObservableObject {
    static let shared = LockScreenMusic()

    enum Mode: String, CaseIterable, Identifiable {
        case playing, always, off
        var id: String { rawValue }
        var title: String {
            switch self {
            case .playing: return L("Chỉ khi đang phát nhạc", "Only while music plays")
            case .always: return L("Hiện mọi lúc", "Always")
            case .off: return L("Tắt", "Off")
            }
        }
    }

    /// Kiểu hiển thị: tắt, widget gọn, hoặc trình phát đầy đủ kèm lời.
    enum Style: String, CaseIterable, Identifiable {
        case off, compact, full
        var id: String { rawValue }
        var title: String {
            switch self {
            case .off: return L("Tắt", "Off")
            case .compact: return L("Ảnh bìa", "Artwork")
            case .full: return L("Trình phát đầy đủ", "Full player")
            }
        }
    }

    @Published var mode: Mode { didSet { UserDefaults.standard.set(mode.rawValue, forKey: "lockMusic.mode"); refresh() } }
    @Published var style: Style { didSet { UserDefaults.standard.set(style.rawValue, forKey: "lockMusic.style"); refresh() } }

    private var media: NowPlaying?
    private var calendar: CalendarStore?
    private var window: LockMusicWindow?
    /// Dòng thông tin dưới đồng hồ (LockScreenInfo).
    private var infoWindow: LockInfoWindow?
    private var locked = false
    private var observers: [NSObjectProtocol] = []
    private var cancellables = Set<AnyCancellable>()

    private var asleep = false

    private init() {
        let d = UserDefaults.standard
        let savedMode = Mode(rawValue: d.string(forKey: "lockMusic.mode") ?? "") ?? .playing
        // Bản cũ gộp "Tắt" vào chế độ: chuyển sang kiểu hiển thị.
        style = Style(rawValue: d.string(forKey: "lockMusic.style") ?? "") ?? (savedMode == .off ? .off : .compact)
        mode = savedMode == .off ? .playing : savedMode
    }

    func start(media: NowPlaying, calendar: CalendarStore) {
        guard self.media == nil else { return }
        self.media = media
        self.calendar = calendar
        LockScreenInfo.shared.onChange = { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.refresh() } }
        }
        let center = DistributedNotificationCenter.default()
        // Thông báo khoá / mở khoá giả mạo được → chỉ là tín hiệu, luôn xác nhận lại bằng CGSession.
        observers.append(center.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                MainActor.assumeIsolated { self?.syncLock() }
            }
        })
        observers.append(center.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.syncLock() }
            // Lúc thông báo tới, CGSession có khi vẫn báo đang khoá: xét lại vài lần để khung nhạc không kẹt trên desktop.
            for delay in [0.6, 2.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { MainActor.assumeIsolated { self?.syncLock() } }
            }
        })
        // Màn hình tắt (ngủ) thì cất hẳn để dừng animation; sáng lại thì hiện lại nếu vẫn đang khoá.
        let ws = NSWorkspace.shared.notificationCenter
        observers.append(ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.asleep = true; self?.refresh() }
        })
        observers.append(ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.asleep = false; self?.syncLock() }
        })
        // Đang khoá mà nhạc bắt đầu / dừng: hiện hoặc cất theo chế độ.
        media.$track.removeDuplicates { $0?.isPlaying == $1?.isPlaying && $0?.bundleID == $1?.bundleID }
            .sink { [weak self] _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.refresh() } }
            }
            .store(in: &cancellables)
        syncLock()
    }

    private func syncLock() {
        locked = FaceUnlockService.isScreenActuallyLocked
        refresh()
    }

    private var shouldShow: Bool {
        guard locked, !asleep, style != .off, let media else { return false }
        // Chỉ nhạc từ Spotify / Apple Music / YouTube Music; YouTube, video… không hiện trình phát màn hình khoá.
        if let track = media.track, !LyricsStore.isMusicSource(track) { return false }
        switch mode {
        case .off: return false
        case .always: return true
        // Đã hiện rồi thì giữ tới khi mở khoá, để tạm dừng xong vẫn bấm phát lại được.
        case .playing: return media.isPlaying || (window?.isVisible == true && media.hasTrack)
        }
    }

    private func refresh() {
        if shouldShow { show() } else { hide() }
        if locked, !asleep, LockScreenInfo.shared.hasContent { showInfo() } else { hideInfo() }
    }

    private func showInfo() {
        // Kiểu Ảnh bìa tự vẽ đồng hồ và dòng thông tin ngay dưới nó: không cần cửa sổ riêng.
        if style == .compact, window?.isVisible == true { hideInfo(); return }
        guard let calendar else { return }
        let w = infoWindow ?? LockInfoWindow(calendar: calendar)
        infoWindow = w
        guard !w.isVisible else { return }
        w.place()
        w.orderFrontRegardless()
        if !FaceUnlockService.moveToLockScreen(w) { w.orderOut(nil) }
    }

    private func hideInfo() {
        guard let w = infoWindow else { return }
        if w.isVisible {
            FaceUnlockService.restoreFromLockScreen(w)
            w.orderOut(nil)
        }
        // Huỷ hẳn view như cửa sổ nhạc: ẩn mà còn sống thì vẫn theo dõi lịch, pin.
        w.contentView = nil
        infoWindow = nil
    }

    private func show() {
        guard let media, let calendar else { return }
        // Đổi kiểu hiển thị thì dựng lại cửa sổ (nội dung khác nhau).
        if let old = window, old.style != style { hide(); window = nil }
        let w = window ?? LockMusicWindow(media: media, calendar: calendar, style: style)
        window = w
        guard !w.isVisible else { return }
        w.place()
        w.orderFrontRegardless()
        // Chỉ chuyển lên được khi máy thật sự đang khoá; không được thì cất (không để lại trên desktop).
        if !FaceUnlockService.moveToLockScreen(w) { w.orderOut(nil) }
    }

    private func hide() {
        guard let window else { return }
        if window.isVisible {
            FaceUnlockService.restoreFromLockScreen(window)
            window.orderOut(nil)
        }
        // Huỷ hẳn: cửa sổ ẩn mà còn giữ view thì vẫn theo dõi nhạc, lời, đồng hồ → SwiftUI layout liên tục.
        window.contentView = nil
        self.window = nil
    }
}

/// Cửa sổ không lấy focus (không chen vào ô mật khẩu), đặt dưới đồng hồ màn hình khoá.
final class LockMusicWindow: NSPanel {
    let style: LockScreenMusic.Style

    @MainActor
    init(media: NowPlaying, calendar: CalendarStore, style: LockScreenMusic.Style) {
        self.style = style
        super.init(contentRect: NSRect(x: 0, y: 0, width: 640, height: 400),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        animationBehavior = .none
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        // Ảnh bìa: phủ kín màn hình (nền mờ, đồng hồ, bìa lớn, trình phát kính).
        // Đầy đủ: bảng giữa màn hình kèm cột lời (bài không có lời thì như LockHeroView).
        contentView = style == .full ? NSHostingView(rootView: AnyView(LockFullPlayerView(media: media)))
                                     : NSHostingView(rootView: AnyView(LockArtScreen(media: media, calendar: calendar)))
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// Giữa màn hình, trong dải giữa đồng hồ và ô mật khẩu.
    @MainActor
    func place() {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main ?? NSScreen.screens.first
        else { return }
        setFrame(style == .compact ? screen.frame : Self.fullFrame(in: screen.frame), display: true)
    }

    /// Dải giữa đồng hồ (kết thúc ~32% từ trên) và ảnh đại diện (bắt đầu ~80%): rộng ~55% màn hình.
    static func fullFrame(in f: NSRect) -> NSRect {
        let width = min(max(f.width * 0.55, 640), 1000)
        let top = f.maxY - f.height * 0.34
        let height = min(max(f.height * 0.40, 300), 440)
        return NSRect(x: f.midX - width / 2, y: top - height, width: width, height: height)
    }
}

/// Màu nhấn theo giao diện (nhẹ thôi: màn hình khoá đã có hình nền riêng).
private enum LockTint {
    @MainActor static func accent(_ media: NowPlaying) -> Color {
        if Theme.isVanGogh { return VG.yellow }
        if Theme.isPixel { return PixelPalette.pink }
        if Theme.isCassette { return Color(red: 0.98, green: 0.55, blue: 0.35) }
        return media.accent
    }
}

// MARK: - Ảnh bìa phủ kín

/// Kiểu "Ảnh bìa": ảnh bìa phóng to làm mờ phủ kín màn hình, ngày và giờ lớn ngả màu ảnh bìa, bìa lớn ở giữa,
/// trình phát kính nhỏ bên dưới. Cửa sổ ở tầng thông báo màn hình khoá nên che đồng hồ macOS: tự vẽ đồng hồ.
/// Phủ kín cả màn hình (che luôn ô mật khẩu macOS; gõ mật khẩu hay Touch ID vẫn mở khoá bình thường).
/// Không timer nào ngoài đồng hồ mỗi phút và thanh tiến độ mỗi giây (chỉ sống khi máy khoá).
struct LockArtScreen: View {
    @ObservedObject var media: NowPlaying
    @ObservedObject var calendar: CalendarStore
    @ObservedObject var info = LockScreenInfo.shared

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height, w = geo.size.width
            let art = max(min(h * 0.4, w * 0.32), 160)
            let tint = Self.clockTint(media)
            let deep = Self.clockDeep(media)
            ZStack {
                // Phủ kín cả mép dưới: ảnh đại diện và ô mật khẩu của macOS bị che, gõ mật khẩu / Touch ID vẫn mở được.
                LockArtBackdrop(image: media.artwork, accent: LockTint.accent(media))
                VStack(spacing: 0) {
                    LockClock(tint: tint, deep: deep, size: min(h * 0.135, 150))
                        .padding(.top, h * 0.08)
                    if info.hasContent {
                        LockInfoView(calendar: calendar)
                            .frame(height: 30)
                            .padding(.top, 2)
                    }
                    artCard(art)
                        .padding(.top, h * 0.025)
                    LockGlassPlayer(media: media)
                        .frame(width: max(art * 0.72, 260))
                        .padding(.top, h * 0.03)
                    Spacer(minLength: 0)
                    // Chừa chỗ ảnh đại diện và ô mật khẩu của macOS.
                    Color.clear.frame(height: h * 0.12)
                }
                .frame(width: w, height: h)
            }
            .frame(width: w, height: h)
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .environment(\.locale, SettingsStore.shared.locale)
    }

    private func artCard(_ side: CGFloat) -> some View {
        let corner: CGFloat = Theme.isPixel ? 4 : 14
        return Artwork(image: media.artwork, corner: corner)
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay {
                if Theme.isVanGogh {
                    RoundedRectangle(cornerRadius: corner, style: .continuous).stroke(VG.yellow.opacity(0.6), lineWidth: 1.5)
                } else if Theme.isPixel {
                    Rectangle().stroke(.white.opacity(0.5), lineWidth: 2)
                } else {
                    RoundedRectangle(cornerRadius: corner, style: .continuous).stroke(.white.opacity(0.12), lineWidth: 1)
                }
            }
            .shadow(color: .black.opacity(0.45), radius: 34, y: 16)
    }

    /// Màu đồng hồ: màu ảnh bìa pha trắng cho sáng, đọc rõ trên nền tối.
    @MainActor static func clockTint(_ media: NowPlaying) -> Color {
        if Theme.isVanGogh || Theme.isPixel || Theme.isCassette { return LockTint.accent(media) }
        let base = NSColor(media.accent).usingColorSpace(.sRGB) ?? .white
        // Lệch sắc độ về phía hồng và pha trắng ít: chữ có màu rõ như mẫu, không trắng nhạt.
        var hue: CGFloat = 0, sat: CGFloat = 0, bri: CGFloat = 0, a: CGFloat = 0
        base.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &a)
        if sat < 0.1 { return Color(white: 0.95) }
        let rose = NSColor(hue: (hue - 0.06 + 1).truncatingRemainder(dividingBy: 1), saturation: min(sat, 0.55) * 0.75,
                           brightness: 0.95, alpha: 1)
        return Color(nsColor: rose)
    }

    /// Màu đáy của chữ giờ (chuyển từ sáng xuống đậm như mẫu).
    @MainActor static func clockDeep(_ media: NowPlaying) -> Color {
        if Theme.isVanGogh || Theme.isPixel || Theme.isCassette { return LockTint.accent(media) }
        let base = NSColor(media.accent).usingColorSpace(.sRGB) ?? .white
        var hue: CGFloat = 0, sat: CGFloat = 0, bri: CGFloat = 0, a: CGFloat = 0
        base.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &a)
        if sat < 0.1 { return Color(white: 0.78) }
        let gold = NSColor(hue: (hue + 0.03).truncatingRemainder(dividingBy: 1), saturation: min(sat, 0.7) * 0.8,
                           brightness: 0.88, alpha: 1)
        return Color(nsColor: gold)
    }
}

/// Ngày nhỏ phía trên, giờ rất lớn, cùng màu ảnh bìa. Font theo giao diện như dòng thông tin.
private struct LockClock: View {
    let tint: Color
    let deep: Color
    let size: CGFloat

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            VStack(spacing: -size * 0.12) {
                Text(Self.day.string(from: ctx.date).capitalizedFirst)
                    .font(font(size * 0.19, weight: .semibold))
                    .opacity(0.92)
                Text(Self.time.string(from: ctx.date).trimmingCharacters(in: .whitespaces))
                    .font(font(size, weight: .heavy).monospacedDigit())
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(LinearGradient(colors: [tint, deep], startPoint: .leading, endPoint: .trailing))
            }
            .lineLimit(1)
            .foregroundStyle(tint)
            .shadow(color: .black.opacity(0.35), radius: 10, y: 2)
        }
    }

    private func font(_ s: CGFloat, weight: Font.Weight) -> Font {
        if Theme.isPixel { return .custom("VT323", size: s * 1.35) }
        if Theme.isCassette { return .system(size: s, weight: weight, design: .monospaced) }
        return .system(size: s, weight: weight, design: .serif)
    }

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Lang.locale
        f.setLocalizedDateFormatFromTemplate(Lang.isVietnamese ? "EEEEdMMMM" : "EEEMMMd")
        return f
    }()

    /// 24 giờ hay 12 giờ theo máy, bỏ chữ SA/CH như đồng hồ màn hình khoá.
    private static let time: DateFormatter = {
        let f = DateFormatter()
        f.locale = Lang.locale
        f.setLocalizedDateFormatFromTemplate("jmm")
        f.amSymbol = ""
        f.pmSymbol = ""
        return f
    }()
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// Trình phát kính nhỏ dưới ảnh bìa: tên bài, nghệ sĩ ở giữa, tiến độ hai đầu giờ, ⏮ ⏯ ⏭.
private struct LockGlassPlayer: View {
    @ObservedObject var media: NowPlaying

    var body: some View {
        let corner: CGFloat = Theme.isPixel ? 6 : 20
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        VStack(spacing: 6) {
            ZStack {
                VStack(spacing: 1) {
                    Text(media.track?.title ?? L("Chưa phát gì", "Nothing playing"))
                        .font(.ui(12, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(media.track?.artist ?? "")
                        .font(.ui(10.5))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .lineLimit(1)
                .padding(.horizontal, 26)
                if let track = media.track {
                    LockSourceIcon(bundleID: track.bundleID, size: 16)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            if let track = media.track, track.duration > 0 {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let pos = min(max(track.position(at: ctx.date), 0), track.duration)
                    HStack(spacing: 6) {
                        Text(ProgressRow.format(pos))
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.22))
                                Capsule().fill(.white.opacity(0.85)).frame(width: geo.size.width * pos / track.duration)
                            }
                        }
                        .frame(height: 3)
                        Text("-" + ProgressRow.format(track.duration - pos))
                    }
                    .font(.ui(8.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.6))
                }
            } else if media.track != nil {
                LiveBadge()
            }
            HStack(spacing: media.modes == nil ? 14 : 6) {
                if let modes = media.modes {
                    ModeButton(kind: .shuffle, modes: modes, plain: true, side: 20, action: media.toggleShuffle)
                }
                LockHeroView.button("backward.fill", 12) { media.previous() }
                LockHeroView.button(media.isPlaying ? "pause.fill" : "play.fill", 17) { media.playPause() }
                LockHeroView.button("forward.fill", 12) { media.next() }
                if let modes = media.modes {
                    ModeButton(kind: .repeatMode, modes: modes, plain: true, side: 20, action: media.cycleRepeat)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background {
            if #available(macOS 26.0, *), !Theme.isPixel {
                Color.clear.glassEffect(.regular.tint(.white.opacity(0.05)), in: shape)
            } else {
                shape.fill(.white.opacity(0.14))
            }
        }
        .overlay(shape.stroke(Theme.isVanGogh ? VG.yellow.opacity(0.5) : .white.opacity(0.18), lineWidth: Theme.isPixel ? 2 : 1))
    }
}

/// Nền: ảnh bìa phủ kín, mờ mạnh, đậm màu, tối nhẹ để chữ trắng đọc rõ. Ảnh tĩnh: vẽ một lần, đổi bài thì mờ dần.
private struct LockArtBackdrop: View {
    let image: NSImage?
    let accent: Color

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let image {
                    ZStack {
                        // Ảnh bìa nhỏ (thường vài trăm px) phóng ra cả màn hình sẽ lộ ô vuông và vết nén:
                        // mờ theo đúng độ phóng (mỗi px ảnh thành bao nhiêu điểm) để mịn mà vẫn nét nhất có thể.
                        layer(image, geo.size, blur: Self.smoothing(image, geo.size))
                        // Mép trên và dưới mờ đậm, chuyển dần vào giữa vẫn nét.
                        layer(image, geo.size, blur: 22)
                            .mask(LinearGradient(stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: 0.08),
                                .init(color: .clear, location: 0.3),
                                .init(color: .clear, location: 0.7),
                                .init(color: .black, location: 0.92),
                                .init(color: .black, location: 1),
                            ], startPoint: .top, endPoint: .bottom))
                    }
                    .id(ObjectIdentifier(image))
                    .transition(.opacity)
                } else {
                    accent.opacity(0.35)
                }
                // Phủ một lớp màu ảnh bìa cho cả nền cùng một tông (ảnh chụp nhiều chi tiết đỡ rối),
                // tối dần ra bốn góc để mắt dồn vào giữa.
                accent.opacity(0.2).blendMode(.multiply)
                // Như mẫu: nền trầm xuống để bìa và đồng hồ nổi lên.
                Color.black.opacity(0.28)
                RadialGradient(colors: [.clear, .black.opacity(0.35)], center: .center,
                               startRadius: min(geo.size.width, geo.size.height) * 0.25,
                               endRadius: max(geo.size.width, geo.size.height) * 0.75)
            }
            .animation(.easeInOut(duration: 0.8), value: image.map(ObjectIdentifier.init))
        }
    }

    static func smoothing(_ image: NSImage, _ size: CGSize) -> CGFloat {
        let px = image.representations.map(\.pixelsWide).max() ?? 0
        let width = CGFloat(px > 0 ? px : Int(image.size.width))
        guard width > 0 else { return 4 }
        // aspectFill ảnh vuông: cạnh ảnh bằng cạnh dài màn hình.
        let pointsPerPixel = max(size.width, size.height) / width
        return min(max(pointsPerPixel * 1.6, 1.5), 12)
    }

    private func layer(_ image: NSImage, _ size: CGSize, blur: CGFloat) -> some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fill)
            .frame(width: size.width, height: size.height)
            .blur(radius: blur, opaque: true)
            .saturation(0.9)
            .frame(width: size.width, height: size.height)
            .clipped()
    }
}

/// Trình phát đầy đủ khi bài không có lời: ảnh bìa lớn nổi giữa màn hình như trình phát toàn màn hình
/// của Apple Music, tên bài và nút điều khiển nhỏ bên dưới. Không có tấm nền: hình nền màn hình khoá lộ ra xung quanh.
struct LockHeroView: View {
    @ObservedObject var media: NowPlaying

    var body: some View {
        GeometryReader { geo in
            let art = max(min(geo.size.height - 112, geo.size.width * 0.6), 120)
            let accent = LockTint.accent(media)
            VStack(spacing: 0) {
                Artwork(image: media.artwork, corner: Theme.isPixel ? 3 : 14)
                    .frame(width: art, height: art)
                    .overlay {
                        if Theme.isVanGogh {
                            RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(VG.yellow.opacity(0.6), lineWidth: 1.5)
                        } else if Theme.isPixel {
                            Rectangle().stroke(.white.opacity(0.5), lineWidth: 2)
                        }
                    }
                    .shadow(color: .black.opacity(0.5), radius: 30, y: 14)
                    .overlay(alignment: .bottomTrailing) {
                        if let track = media.track { LockSourceIcon(bundleID: track.bundleID, size: 30).offset(x: 8, y: 8) }
                    }
                VStack(spacing: 2) {
                    Text(media.track?.title ?? L("Chưa phát gì", "Nothing playing"))
                        .font(.ui(19, weight: .bold))
                        .foregroundStyle(.white)
                    Text(media.track?.artist ?? "")
                        .font(.ui(14))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .lineLimit(1)
                .frame(maxWidth: art * 1.6)
                .shadow(color: .black.opacity(0.55), radius: 6, y: 1)
                .padding(.top, 16)
                HStack(spacing: media.modes == nil ? 22 : 12) {
                    if let modes = media.modes {
                        ModeButton(kind: .shuffle, modes: modes, plain: true, side: 24, action: media.toggleShuffle)
                    }
                    Self.button("backward.fill", 15) { media.previous() }
                    Self.button(media.isPlaying ? "pause.fill" : "play.fill", 21) { media.playPause() }
                    Self.button("forward.fill", 15) { media.next() }
                    if let modes = media.modes {
                        ModeButton(kind: .repeatMode, modes: modes, plain: true, side: 24, action: media.cycleRepeat)
                    }
                }
                .shadow(color: .black.opacity(0.5), radius: 5, y: 1)
                .padding(.top, 8)
                if let track = media.track, track.duration > 0 {
                    LockProgress(track: track, accent: accent)
                        .frame(width: min(art, 260))
                        .padding(.top, 4)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .environment(\.colorScheme, .dark)
    }

    static func button(_ symbol: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size * 2, height: size * 1.6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Thanh tiến độ đơn giản, cập nhật mỗi giây (chỉ chạy khi màn hình đang khoá).
private struct LockProgress: View {
    let track: Track
    let accent: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let ratio = min(max(track.position(at: ctx.date) / track.duration, 0), 1)
            HStack(spacing: 7) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.2))
                        Capsule().fill(accent).frame(width: geo.size.width * ratio)
                    }
                }
                .frame(height: 4)
                Text(ProgressRow.format(track.position(at: ctx.date)))
                    .font(.ui(10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
    }
}

/// Cài đặt › Tab: kiểu hiển thị nhạc trên màn hình khoá và khi nào hiện.
struct LockMusicPicker: View {
    @ObservedObject var lock = LockScreenMusic.shared
    @ObservedObject var settings = SettingsStore.shared   // dựng lại khi đổi ngôn ngữ

    var body: some View {
        Picker(L("Trên màn hình khoá", "On the lock screen"), selection: $lock.style) {
            ForEach(LockScreenMusic.Style.allCases) { Text($0.title).tag($0) }
        }
        if lock.style != .off {
            Picker(L("Hiện khi", "Show"), selection: $lock.mode) {
                ForEach([LockScreenMusic.Mode.playing, .always]) { Text($0.title).tag($0) }
            }
        }
    }
}

// MARK: - Trình phát đầy đủ

/// Bảng lớn giữa đồng hồ và ô mật khẩu: nền màu ảnh bìa chuyển động, ảnh bìa, điều khiển, lời chạy theo nhạc.
/// Lời chỉ cho Spotify, Apple Music và YouTube Music (cùng quy tắc với notch).
struct LockFullPlayerView: View {
    @ObservedObject var media: NowPlaying
    @ObservedObject var store = LyricsStore.shared

    /// Bài có lời (hoặc đang tải). LRCLIB không có lời thì hiện như Gọn, không để trống một cột.
    private var showLyrics: Bool {
        guard let track = media.track, LyricsStore.supports(track), store.status != .missing else { return false }
        return store.enabled || track.bundleID == "com.apple.Music"
    }

    var body: some View {
        Group {
            if showLyrics { player } else { LockHeroView(media: media) }
        }
        .environment(\.locale, SettingsStore.shared.locale)
        .onAppear { store.bind(media); store.attach() }
        .onDisappear { store.detach() }
    }

    private var player: some View {
        GeometryReader { geo in
            let corner: CGFloat = Theme.isPixel ? 6 : 30
            let art = min(geo.size.height - (showLyrics ? 190 : 80), showLyrics ? 210 : 250)
            ZStack {
                // Liquid Glass (macOS 26+): kính trong nhìn xuyên hình nền màn hình khoá, ngả nhẹ màu ảnh bìa.
                // Máy cũ hơn: nền màu ảnh bìa trôi chậm như trước.
                if #available(macOS 26.0, *), !Theme.isPixel {
                    Color.clear
                        .glassEffect(.regular.tint(LockTint.accent(media).opacity(0.18)),
                                     in: RoundedRectangle(cornerRadius: corner, style: .continuous))
                } else {
                    DriftingArtwork(image: media.artwork)
                    Color.black.opacity(0.38)
                }
                if showLyrics {
                    HStack(alignment: .center, spacing: 36) {
                        info(art: art, stacked: true)
                        LyricsLinesView(store: store, size: min(max(geo.size.width / 34, 20), 30), spacing: 14, fullscreen: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .padding(.horizontal, 34)
                    .padding(.vertical, 22)
                } else {
                    info(art: art, stacked: false)
                        .padding(.horizontal, 40)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous)
                .stroke(Theme.isVanGogh ? VG.yellow.opacity(0.6) : .white.opacity(0.16), lineWidth: Theme.isPixel ? 2 : 1))
        }
        .environment(\.colorScheme, .dark)
    }

    /// stacked: ảnh bìa trên, chữ và nút dưới (có cột lời). Không có lời: ảnh bìa trái, chữ và nút phải.
    @ViewBuilder
    private func info(art: CGFloat, stacked: Bool) -> some View {
        let accent = LockTint.accent(media)
        let artwork = Artwork(image: media.artwork, corner: Theme.isPixel ? 3 : 16)
            .frame(width: art, height: art)
            .shadow(color: .black.opacity(0.45), radius: 22, y: 10)
            .overlay(alignment: .bottomTrailing) {
                if let track = media.track { LockSourceIcon(bundleID: track.bundleID, size: 34).offset(x: 8, y: 8) }
            }
        let details = VStack(alignment: .leading, spacing: stacked ? 8 : 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(media.track?.title ?? L("Chưa phát gì", "Nothing playing"))
                    .font(.ui(stacked ? 17 : 26, weight: .bold))
                    .foregroundStyle(.white)
                Text(media.track?.artist ?? "")
                    .font(.ui(stacked ? 13 : 17))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .lineLimit(1)
            if let track = media.track, track.duration > 0 {
                LockProgress(track: track, accent: accent)
            } else if media.track != nil {
                LiveBadge()
            }
            HStack(spacing: media.modes == nil ? (stacked ? 26 : 34) : (stacked ? 8 : 18)) {
                if let modes = media.modes {
                    ModeButton(kind: .shuffle, modes: modes, plain: true, side: stacked ? 24 : 30, action: media.toggleShuffle)
                }
                control("backward.fill", stacked ? 17 : 22) { media.previous() }
                control(media.isPlaying ? "pause.fill" : "play.fill", stacked ? 24 : 30) { media.playPause() }
                control("forward.fill", stacked ? 17 : 22) { media.next() }
                if let modes = media.modes {
                    ModeButton(kind: .repeatMode, modes: modes, plain: true, side: stacked ? 24 : 30, action: media.cycleRepeat)
                }
            }
            .frame(maxWidth: .infinity, alignment: stacked ? .center : .leading)
        }
        if stacked {
            VStack(alignment: .leading, spacing: 14) { artwork; details }
                .frame(width: art)
        } else {
            HStack(spacing: 32) {
                artwork
                details.frame(maxWidth: 420, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func control(_ symbol: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size * 1.9, height: size * 1.6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Icon app đang phát trên màn hình khoá: không bấm được (bấm sẽ mở app sau ô mật khẩu), chỉ để nhận ra nguồn.
private struct LockSourceIcon: View {
    let bundleID: String
    let size: CGFloat
    var body: some View {
        if SourceAppIcon.enabled, let icon = SourceAppIcon.icon(for: bundleID) {
            Image(nsImage: icon).resizable()
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
        }
    }
}
