import AppKit
import CoreAudio
import Combine
import SwiftUI

/// Hẹn giờ tắt nhạc: tới giờ (hoặc hết bài đang nghe) thì âm lượng loa nhỏ dần rồi dừng nhạc,
/// sau đó trả âm lượng như cũ. Chỉ có timer một lần tới lúc bắt đầu nhỏ dần; timer ngắn chỉ chạy
/// trong lúc nhỏ dần. Chạm âm lượng lúc đang nhỏ dần là bỏ hẹn giờ (người nghe còn thức).
@MainActor
final class SleepTimer: ObservableObject {
    static let shared = SleepTimer()

    /// Mốc dừng nhạc (chế độ hết bài: tính lại theo vị trí bài mỗi khi trình phát báo).
    @Published private(set) var endsAt: Date?
    /// Dừng khi hết bài đang nghe.
    @Published private(set) var endOfTrack = false
    /// Đang nhỏ dần.
    @Published private(set) var fading = false
    var active: Bool { endsAt != nil || endOfTrack }

    private static let fadeLength: TimeInterval = 30
    private static let trackFadeLength: TimeInterval = 6
    private static let fadeStep: TimeInterval = 0.25

    private weak var media: NowPlaying?
    private var trackSink: AnyCancellable?
    private var observers: [Any] = []
    /// Timer một lần tới lúc bắt đầu nhỏ dần.
    private var timer: Timer?
    private var fadeTimer: Timer?
    private var fadeFrom: (volume: Float, device: AudioDeviceID, start: Date, end: Date)?
    private var lastSet: Float?
    /// Bài lúc chọn "hết bài này".
    private var armedTrack: Track?

    func bind(_ media: NowPlaying) {
        guard self.media !== media else { return }
        self.media = media
        trackSink = media.$track.receive(on: RunLoop.main).sink { [weak self] track in
            MainActor.assumeIsolated { self?.trackChanged(track) }
        }
        let ws = NSWorkspace.shared.notificationCenter
        // Timer không chạy lúc máy ngủ: thức dậy thì tính lại (quá giờ thì dừng ngay).
        observers.append(ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.schedule() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.restoreVolume() }
        })
    }

    // MARK: - Đặt / huỷ

    func set(minutes: Int) {
        cancel()
        endsAt = Date().addingTimeInterval(TimeInterval(minutes * 60))
        schedule()
    }

    func setEndOfTrack() {
        guard let track = media?.track else { return }
        cancel()
        endOfTrack = true
        armedTrack = track
        trackChanged(track)
    }

    func extend(minutes: Int) {
        guard let end = endsAt, !endOfTrack else { set(minutes: minutes); return }
        stopFade(restore: true)
        endsAt = max(end, Date()).addingTimeInterval(TimeInterval(minutes * 60))
        schedule()
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        stopFade(restore: true)
        endsAt = nil
        endOfTrack = false
        armedTrack = nil
    }

    // MARK: - Lịch

    private var fadeLength: TimeInterval { endOfTrack ? Self.trackFadeLength : Self.fadeLength }

    private func schedule() {
        timer?.invalidate()
        timer = nil
        guard let end = endsAt else { return }
        let fadeStart = end.addingTimeInterval(-fadeLength)
        if fadeStart <= Date() {
            beginFade(until: end)
            return
        }
        let t = Timer(fire: fadeStart, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.beginFade(until: end) }
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func trackChanged(_ track: Track?) {
        guard endOfTrack else { return }
        guard let track, let armedTrack else { return }
        // Sang bài khác: bài hẹn đã hết (hoặc người nghe tự chuyển) thì dừng ngay.
        if !track.isSameRecording(as: armedTrack) {
            finish()
            return
        }
        // Tính mốc hết bài theo vị trí mới nhất; đang tạm dừng hoặc livestream thì chờ đổi bài.
        guard track.isPlaying, track.duration > 0 else {
            timer?.invalidate()
            timer = nil
            if fading { stopFade(restore: true) }
            endsAt = nil
            return
        }
        // Đang nhỏ dần thì giữ nguyên mốc, tránh âm lượng nhảy khi trình phát báo lại vị trí.
        if fading { return }
        let end = track.fetchedAt.addingTimeInterval(max(track.duration - track.position - 0.4, 0))
        if let old = endsAt, abs(old.timeIntervalSince(end)) < 1, timer != nil { return }
        endsAt = end
        schedule()
    }

    // MARK: - Nhỏ dần

    private func beginFade(until end: Date) {
        timer = nil
        let sound = SoundCenter.shared
        let device = sound.outputID
        // Loa không chỉnh được âm lượng (HDMI…) hoặc đang tắt tiếng: tới giờ thì dừng luôn.
        guard media?.isPlaying == true, device != 0, !sound.outputMuted,
              let volume = CA.volume(device, output: true), volume > 0.01 else {
            let wait = end.timeIntervalSinceNow
            if wait <= 0 { finish(); return }
            let t = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.finish() }
            }
            RunLoop.main.add(t, forMode: .common)
            timer = t
            return
        }
        fading = true
        fadeFrom = (volume, device, Date(), max(end, Date().addingTimeInterval(1)))
        lastSet = volume
        let t = Timer(timeInterval: Self.fadeStep, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.fadeTick() }
        }
        t.tolerance = 0.05
        RunLoop.main.add(t, forMode: .common)
        fadeTimer = t
    }

    private func fadeTick() {
        guard let f = fadeFrom else { return }
        // Loa đổi, hoặc người dùng tự chỉnh âm lượng: còn thức, bỏ hẹn giờ và giữ mức họ vừa chọn.
        let touched = CA.volume(f.device, output: true).map { now in lastSet.map { abs(now - $0) > 0.03 } ?? false } ?? false
        if SoundCenter.shared.outputID != f.device || touched {
            fadeTimer?.invalidate()
            fadeTimer = nil
            fadeFrom = nil
            fading = false
            timer?.invalidate()
            timer = nil
            endsAt = nil
            endOfTrack = false
            armedTrack = nil
            return
        }
        let total = f.end.timeIntervalSince(f.start)
        let p = min(max(Date().timeIntervalSince(f.start) / total, 0), 1)
        // Cong theo bình phương: tai nghe thấy giảm đều hơn giảm thẳng.
        let v = f.volume * Float((1 - p) * (1 - p))
        CA.setVolume(f.device, output: true, v)
        lastSet = CA.volume(f.device, output: true) ?? v
        if p >= 1 { finish() }
    }

    private func finish() {
        timer?.invalidate()
        timer = nil
        if let media, media.isPlaying { media.playPause() }
        endsAt = nil
        endOfTrack = false
        armedTrack = nil
        // Trả âm lượng sau khi trình phát đã dừng hẳn, để không bật to lại đoạn cuối.
        let had = fadeFrom != nil
        fadeTimer?.invalidate()
        fadeTimer = nil
        fading = false
        if had {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                MainActor.assumeIsolated { self?.restoreVolume() }
            }
        } else {
            fadeFrom = nil
        }
    }

    private func stopFade(restore: Bool) {
        fadeTimer?.invalidate()
        fadeTimer = nil
        fading = false
        if restore { restoreVolume() } else { fadeFrom = nil }
    }

    private func restoreVolume() {
        guard let f = fadeFrom else { return }
        fadeFrom = nil
        lastSet = nil
        if SoundCenter.shared.outputID == f.device { CA.setVolume(f.device, output: true, f.volume) }
    }

    // MARK: - Chữ

    /// "23p" / "1g05": số phút còn lại, làm tròn lên.
    func remainingText(now: Date) -> String? {
        guard let end = endsAt, !endOfTrack else { return nil }
        let m = max(Int((end.timeIntervalSince(now) / 60).rounded(.up)), 1)
        if m < 60 { return L("\(m)p", "\(m)m") }
        return L("\(m / 60)g\(String(format: "%02d", m % 60))", "\(m / 60)h\(String(format: "%02d", m % 60))")
    }

    var statusText: String {
        if endOfTrack { return L("Tắt nhạc khi hết bài này", "Stops after this song") }
        guard let end = endsAt else { return L("Hẹn giờ tắt nhạc", "Sleep timer") }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return L("Tắt nhạc lúc \(f.string(from: end))", "Music stops at \(f.string(from: end))")
    }

    /// Mốc để TimelineView đổi chữ đúng lúc sang phút mới (tính lùi từ mốc dừng).
    var minuteAnchor: Date {
        guard let end = endsAt else { return Date() }
        let left = max(end.timeIntervalSinceNow, 0)
        return end.addingTimeInterval(-60 * (left / 60).rounded(.up))
    }
}

// MARK: - Menu

/// Menu của nút mặt trăng (menu Roost: notch giữ mở trong lúc menu hiện).
@MainActor
enum SleepTimerMenu {
    static func items() -> [RoostMenuItem] {
        let timer = SleepTimer.shared
        var items: [RoostMenuItem] = [.header(timer.statusText, symbol: "moon.zzz.fill")]
        if timer.active {
            if !timer.endOfTrack {
                items.append(.item(L("Thêm 15 phút", "Add 15 minutes"), symbol: "plus") { timer.extend(minutes: 15) })
            }
            items.append(.item(L("Huỷ hẹn giờ", "Cancel timer"), symbol: "xmark", destructive: true) { timer.cancel() })
        }
        items.append(.separator)
        items.append(.chips([15, 30, 45, 60, 90].map { m in
            let title = m < 60 ? L("\(m) phút", "\(m) min") : m == 60 ? L("1 giờ", "1 hour") : L("1 giờ 30", "1.5 hours")
            return RoostMenuItem.Chip(title: title) { timer.set(minutes: m) }
        }))
        items.append(.item(L("Khi hết bài này", "After this song"), symbol: "music.note", checked: timer.endOfTrack) {
            timer.setEndOfTrack()
        })
        return items
    }
}

// MARK: - Nút

/// Nút mặt trăng trên trình phát. Đang hẹn: trăng sáng màu kèm số phút còn lại.
struct SleepTimerButton: View {
    @ObservedObject var timer = SleepTimer.shared
    /// Phím vuông nhỏ cho cột phím của Cassette.
    var key = false
    /// Nền chip giống nút lời bài hát, để hai nút đứng cạnh nhau cùng kiểu (trình phát Mặc định / Pixel).
    var chip = false
    private var hover = State(initialValue: false)

    init(key: Bool = false, chip: Bool = false) {
        self.key = key
        self.chip = chip
    }

    var body: some View {
        RoostMenuButton(key: "sleep", items: SleepTimerMenu.items) { face.contentShape(Rectangle()) }
            .onHover { hover.wrappedValue = $0 }
            .help(timer.statusText)
            .accessibilityLabel(timer.statusText)
    }

    private var symbol: String { timer.active ? "moon.zzz.fill" : "moon.zzz" }

    @ViewBuilder private var face: some View {
        if key && Theme.isCassette {
            Group {
                if timer.endsAt != nil, !timer.endOfTrack {
                    TimelineView(.periodic(from: timer.minuteAnchor, by: 60)) { ctx in
                        Text(timer.remainingText(now: ctx.date) ?? "")
                            .font(.ui(8, weight: .bold).monospacedDigit())
                            .minimumScaleFactor(0.7)
                    }
                } else {
                    Image(systemName: symbol).font(.system(size: 10.5, weight: .bold))
                }
            }
            .foregroundStyle(timer.active ? CassettePalette.marker : CassettePalette.ink.opacity(0.75))
            .frame(width: 22, height: 22)
            .background(RoundedRectangle(cornerRadius: 4).fill(timer.active ? CassettePalette.keyDown : CassettePalette.key))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(red: 0.48, green: 0.42, blue: 0.32)))
        } else {
            HStack(spacing: 3) {
                if Theme.isBeret {
                    BeretIcon(symbol: symbol)
                        .background(timer.active ? Beret.sage : .clear, in: Circle())
                } else {
                    RacingSymbol(symbol: symbol, side: 15).font(.system(size: 11, weight: .semibold))
                }
                if timer.endsAt != nil, !timer.endOfTrack {
                    TimelineView(.periodic(from: timer.minuteAnchor, by: 60)) { ctx in
                        Text(timer.remainingText(now: ctx.date) ?? "")
                            .font(.ui(10, weight: .semibold).monospacedDigit())
                    }
                }
            }
            .foregroundStyle(Theme.isBeret ? Beret.accent : timer.active ? KeepAwakeButton.activeColor
                             : KeepAwakeButton.idleColor.opacity(hover.wrappedValue ? 1 : 0.8))
            .frame(minWidth: chip ? 24 : 22, minHeight: 22)
            .padding(.horizontal, chip && timer.endsAt != nil && !timer.endOfTrack ? 6 : 0)
            .background {
                if chip && Theme.isPixel {
                    Rectangle().strokeBorder(PixelPalette.dim, lineWidth: 2)
                } else if chip {
                    Capsule().fill(.white.opacity(hover.wrappedValue ? 0.14 : 0.08))
                }
            }
        }
    }
}
