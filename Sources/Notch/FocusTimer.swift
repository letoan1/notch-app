import AppKit
import SwiftUI

@MainActor
final class FocusTimer: ObservableObject {
    static let shared = FocusTimer()

    enum Phase: String, Codable {
        case focus, rest

        var title: String {
            switch self {
            case .focus: return L("Tập trung", "Focus")
            case .rest: return L("Nghỉ giải lao", "Break")
            }
        }

        var symbol: String { self == .focus ? "timer" : "leaf.fill" }
    }

    enum Session: Codable, Equatable {
        case running(Phase, until: Date)
        case paused(Phase, remaining: TimeInterval)

        var phase: Phase {
            switch self {
            case let .running(phase, _), let .paused(phase, _): return phase
            }
        }

        var isPaused: Bool {
            if case .paused = self { return true }
            return false
        }

        var symbol: String { isPaused ? "pause.circle.fill" : phase.symbol }

        func remaining(at now: Date) -> TimeInterval {
            switch self {
            case let .running(_, until): return max(0, until.timeIntervalSince(now))
            case let .paused(_, seconds): return seconds
            }
        }

        var statusText: String {
            let seconds = Int(ceil(remaining(at: Date())))
            let time = String(format: "%d:%02d", seconds / 60, seconds % 60)
            if isPaused { return L("\(phase.title) đã tạm dừng (\(time))", "\(phase.title) paused (\(time))") }
            return L("\(phase.title) còn \(time)", "\(phase.title) (\(time) left)")
        }
    }

    private static let storageKey = "focus.session.v1"
    private var alarm: Timer?

    @Published private(set) var session: Session? {
        didSet {
            if let session, let data = try? JSONEncoder().encode(session) {
                UserDefaults.standard.set(data, forKey: Self.storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.storageKey)
            }
        }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey) {
            session = try? JSONDecoder().decode(Session.self, from: data)
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleAlarm() }
        }
    }

    // Gọi sau khi notch đã nối với hàng đợi thông báo để nhận phiên kết thúc lúc Roost đóng.
    func restoreAlarm() { scheduleAlarm() }

    func begin(_ phase: Phase, minutes: Int) {
        guard session == nil else { return }
        session = .running(phase, until: Date().addingTimeInterval(TimeInterval(minutes * 60)))
        scheduleAlarm()
    }

    func pause() {
        guard case let .running(phase, until)? = session else { return }
        let remaining = until.timeIntervalSinceNow
        guard remaining > 0 else { finish(phase); return }
        session = .paused(phase, remaining: remaining)
        scheduleAlarm()
    }

    func resume() {
        guard case let .paused(phase, remaining)? = session else { return }
        session = .running(phase, until: Date().addingTimeInterval(remaining))
        scheduleAlarm()
    }

    func cancel() {
        session = nil
        scheduleAlarm()
    }

    private func scheduleAlarm() {
        alarm?.invalidate()
        alarm = nil
        guard case let .running(phase, until)? = session else { return }
        guard until > Date() else { finish(phase); return }
        let timer = Timer(fire: until, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleAlarm() }
        }
        RunLoop.main.add(timer, forMode: .common)
        alarm = timer
    }

    private func finish(_ phase: Phase) {
        cancel()
        AlertCenter.shared.post(NotchAlert(
            kind: .focusEnded,
            title: phase == .focus ? L("Hết giờ tập trung", "Focus session complete") : L("Hết giờ nghỉ", "Break complete"),
            highlight: nil,
            subtitle: phase == .focus ? L("Đến lúc nghỉ một chút.", "Time for a short break.") : L("Sẵn sàng tập trung tiếp?", "Ready to get back to it?"),
            icon: .symbol(phase.symbol), tone: .green, priority: 2, duration: 6, action: .none,
            button: phase == .focus ? L("Nghỉ 5 phút", "Take a 5-minute break") : nil,
            buttonAction: phase == .focus ? .startFocusBreak : .none))
    }
}

@MainActor
enum FocusTimerMenu {
    static func pop() { RoostMenu.shared.show(items(), key: "focusTimer") }

    static func items() -> [RoostMenuItem] {
        let timer = FocusTimer.shared
        if let session = timer.session {
            let toggle: RoostMenuItem = session.isPaused
                ? .item(L("Tiếp tục", "Resume"), symbol: "play.fill") { timer.resume() }
                : .item(L("Tạm dừng", "Pause"), symbol: "pause.fill") { timer.pause() }
            return [
                .header(session.statusText, symbol: session.symbol),
                toggle,
                .item(L("Huỷ phiên", "Cancel session"), symbol: "xmark", destructive: true) { timer.cancel() },
            ]
        }
        return [
            .header(FocusTimer.Phase.focus.title, symbol: FocusTimer.Phase.focus.symbol),
            .chips([15, 25, 50].map { minutes in
                RoostMenuItem.Chip(title: L("\(minutes) phút", "\(minutes) min")) { timer.begin(.focus, minutes: minutes) }
            }),
            .separator,
            .item(L("Nghỉ 5 phút", "Take a 5-minute break"), symbol: FocusTimer.Phase.rest.symbol) {
                timer.begin(.rest, minutes: 5)
            },
        ]
    }
}

struct FocusTimerGlyph: View {
    @ObservedObject private var focus = FocusTimer.shared
    let size: CGFloat

    var body: some View {
        ThemedIcon(symbol: focus.session?.symbol ?? NotchAction.focusTimer.symbol)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(focus.session.map(Self.color) ?? HeaderPalette.current.text)
            .accessibilityLabel(focus.session?.statusText ?? NotchAction.focusTimer.title)
    }

    static func color(_ session: FocusTimer.Session) -> Color {
        if session.isPaused { return HeaderPalette.current.secondary }
        if Theme.isVanGogh { return VG.yellow }
        if Theme.isCassette { return CassettePalette.ink }
        return session.phase == .focus ? AlertCard.color(.blue) : AlertCard.color(.green)
    }
}

struct FocusTimerWing: View {
    let session: FocusTimer.Session

    var body: some View {
        switch session {
        case let .running(_, until):
            // Khớp với mốc đổi số phút còn lại, kể cả sau khi tiếp tục phiên đã tạm dừng.
            TimelineView(.periodic(from: until.addingTimeInterval(-3600), by: 60)) { context in
                countdown(now: max(context.date, Date()))
            }
        case .paused:
            countdown(now: Date())
        }
    }

    private func countdown(now: Date) -> some View {
        let minutes = Int(ceil(session.remaining(at: now) / 60))
        return HStack(spacing: 4) {
            Image(systemName: session.symbol).font(.system(size: 10, weight: .semibold))
            Text(L("\(minutes)p", "\(minutes)m"))
                .font(.ui(11, weight: .semibold).monospacedDigit())
                .lineLimit(1)
        }
        .foregroundStyle(Theme.isCassette ? CassettePalette.label : FocusTimerGlyph.color(session))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(session.statusText)
    }
}
