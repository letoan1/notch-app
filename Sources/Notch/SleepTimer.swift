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
    private var armedTitle: String?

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
        armedTitle = track.title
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
        armedTitle = nil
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
        guard let track else { return }
        // Sang bài khác: bài hẹn đã hết (hoặc người nghe tự chuyển) thì dừng ngay.
        if track.title != armedTitle {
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
            armedTitle = nil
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
        armedTitle = nil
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

/// Menu của nút mặt trăng (NSMenu: notch giữ mở trong lúc menu hiện).
@MainActor
final class SleepTimerMenu: NSObject {
    static let shared = SleepTimerMenu()

    func pop() {
        let timer = SleepTimer.shared
        let menu = NSMenu()
        menu.autoenablesItems = false
        let status = NSMenuItem(title: timer.statusText, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        if timer.active {
            if !timer.endOfTrack { menu.addItem(item(L("Thêm 15 phút", "Add 15 minutes"), #selector(add15))) }
            menu.addItem(item(L("Huỷ hẹn giờ", "Cancel timer"), #selector(cancel)))
        }
        menu.addItem(.separator())
        for m in [15, 30, 45, 60, 90] {
            let title = m < 60 ? L("\(m) phút", "\(m) minutes") : m == 60 ? L("1 giờ", "1 hour") : L("1 giờ 30 phút", "1.5 hours")
            let it = item(title, #selector(setFor(_:)))
            it.tag = m
            menu.addItem(it)
        }
        let song = item(L("Khi hết bài này", "After this song"), #selector(endOfTrack))
        song.state = timer.endOfTrack ? .on : .off
        menu.addItem(song)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: "")
        it.target = self
        return it
    }

    @objc private func add15() { SleepTimer.shared.extend(minutes: 15) }
    @objc private func cancel() { SleepTimer.shared.cancel() }
    @objc private func setFor(_ sender: NSMenuItem) { SleepTimer.shared.set(minutes: sender.tag) }
    @objc private func endOfTrack() { SleepTimer.shared.setEndOfTrack() }
}

// MARK: - Nút

/// Nút mặt trăng trên trình phát. Đang hẹn: trăng sáng màu kèm số phút còn lại.
struct SleepTimerButton: View {
    @ObservedObject var timer = SleepTimer.shared
    /// Phím vuông nhỏ cho cột phím của Cassette.
    var key = false
    private var hover = State(initialValue: false)

    init(key: Bool = false) { self.key = key }

    var body: some View {
        Button { SleepTimerMenu.shared.pop() } label: { face.contentShape(Rectangle()) }
            .buttonStyle(.plain)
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
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                if timer.endsAt != nil, !timer.endOfTrack {
                    TimelineView(.periodic(from: timer.minuteAnchor, by: 60)) { ctx in
                        Text(timer.remainingText(now: ctx.date) ?? "")
                            .font(.ui(10, weight: .semibold).monospacedDigit())
                    }
                }
            }
            .foregroundStyle(timer.active ? KeepAwakeButton.activeColor
                             : KeepAwakeButton.idleColor.opacity(hover.wrappedValue ? 1 : 0.8))
            .frame(minWidth: 22, minHeight: 22)
        }
    }
}
