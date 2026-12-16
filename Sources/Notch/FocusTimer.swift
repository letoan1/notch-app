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

    enum Compound: String, Codable, CaseIterable {
        case soft = "Soft", medium = "Medium", hard = "Hard"

        var minutes: Int {
            switch self {
            case .soft: return 15
            case .medium: return 30
            case .hard: return 60
            }
        }

        func life(remaining: TimeInterval) -> Double {
            min(1, max(0, remaining / Double(minutes * 60)))
        }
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

        func countdown(at now: Date) -> String {
            let seconds = Int(ceil(remaining(at: now)))
            return String(format: "%d:%02d", seconds / 60, seconds % 60)
        }

        var statusText: String {
            let time = countdown(at: Date())
            if isPaused { return L("\(phase.title) đã tạm dừng (\(time))", "\(phase.title) paused (\(time))") }
            return L("\(phase.title) còn \(time)", "\(phase.title) (\(time) left)")
        }
    }

    struct Strategy: Codable, Equatable {
        static let capacity = 6
        let stints: [Compound]
        var index = 0

        var duration: Int {
            stints.reduce(0) { $0 + $1.minutes } + max(0, stints.count - 1) * FocusTimer.breakMinutes
        }

        var valid: Bool { stints.count <= Self.capacity && stints.indices.contains(index) }

        mutating func advance(after phase: Phase) -> (Phase, Int)? {
            guard valid else { return nil }
            if phase == .focus {
                guard index + 1 < stints.count else { return nil }
                return (.rest, FocusTimer.breakMinutes)
            }
            guard index + 1 < stints.count else { return nil }
            index += 1
            return (.focus, stints[index].minutes)
        }
    }

    struct Stint: Codable {
        let compound: Compound
        let end: Date
        var pit: Bool? = nil
        var sectors: FocusSectors? = nil
    }

    private struct TyreSession: Codable {
        let session: Session
        let compound: Compound?
        var strategy: Strategy?
        var sectors: FocusSectors? = nil
    }

    private static let historyKey = "f1.focus.history"
    private static let storageKey = "focus.session.v1"
    nonisolated static let breakMinutes = 5
    private let defaults: UserDefaults
    private var alarm: Timer?
    private(set) var compound: Compound?
    private(set) var strategy: Strategy?
    private(set) var startedAt: Date?
    private var history: [Stint] = []
    private(set) var sectors = FocusSectors()
    var purple: [Int] {
        guard let compound else { return [] }
        return FocusSectors.records(sectors.marks,previous:history.filter { $0.compound == compound }.compactMap { $0.sectors?.marks })
    }
    func sectorEvent(_ value:Int) {
        guard let compound, let session, !session.isPaused, session.phase == .focus else { return }
        let life = compound.life(remaining:session.remaining(at:.now))
        guard life > 0 else { return }
        sectors.marks[FocusSectors.index(life)] += value
        self.session = session
    }

    func score(goal: Int, now: Date = .now) -> WeekendScore {
        WeekendScore.calculate(history, goal:goal, now:now)
    }

    func stints(on date: Date) -> [Stint] {
        history.filter { Calendar.current.isDate($0.end, inSameDayAs: date) }
    }

    @Published private(set) var session: Session? {
        didSet {
            guard let session else {
                defaults.removeObject(forKey: Self.storageKey)
                return
            }
            let encoder = JSONEncoder()
            let data = if compound != nil || strategy != nil {
                try? encoder.encode(TyreSession(session: session, compound: compound, strategy: strategy,sectors:sectors))
            } else {
                try? encoder.encode(session)
            }
            if let data { defaults.set(data, forKey: Self.storageKey) }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.historyKey) {
            history = (try? JSONDecoder().decode([Stint].self, from: data)) ?? []
        }
        if let data = defaults.data(forKey: Self.storageKey) {
            let decoder = JSONDecoder()
            if let stored = try? decoder.decode(TyreSession.self, from: data) {
                if let plan = stored.strategy, plan.valid { strategy = plan }
                sectors = stored.sectors ?? FocusSectors()
                compound = stored.compound
                session = stored.session
            } else {
                session = try? decoder.decode(Session.self, from: data)
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleAlarm() }
        }
    }

    // Gọi sau khi notch đã nối với hàng đợi thông báo để nhận phiên kết thúc lúc Roost đóng.
    func restoreAlarm() { scheduleAlarm() }

    func begin(_ phase: Phase, minutes: Int) {
        begin(phase, minutes: minutes, compound: nil)
    }

    func begin(_ compound: Compound) {
        begin(.focus, minutes: compound.minutes, compound: compound)
    }

    func beginStrategy(_ stints: [Compound]) {
        let plan = Strategy(stints: stints)
        guard session == nil, plan.valid, let first = stints.first else { return }
        strategy = plan
        begin(first)
    }

    func beginBreak() { begin(.rest, minutes: Self.breakMinutes) }

    private func begin(_ phase: Phase, minutes: Int, compound: Compound?) {
        guard session == nil else { return }
        startedAt = Date()
        sectors = FocusSectors()
        self.compound = compound
        session = .running(phase, until: Date().addingTimeInterval(TimeInterval(minutes * 60)))
        scheduleAlarm()
    }

    func pause() {
        guard case let .running(phase, until)? = session else { return }
        let remaining = until.timeIntervalSinceNow
        guard remaining > 0 else { finish(phase); return }
        sectorEvent(-1)
        session = .paused(phase, remaining: remaining)
        scheduleAlarm()
    }

    func resume() {
        guard case let .paused(phase, remaining)? = session else { return }
        session = .running(phase, until: Date().addingTimeInterval(remaining))
        scheduleAlarm()
    }

    func cancel() {
        compound = nil
        strategy = nil
        startedAt = nil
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
        guard case let .running(_, until) = session else { return }
        let records = purple
        var podium = false
        let podiumTitle = L("Đạt mục tiêu tập trung hôm nay", "Daily focus goal reached")
        if let compound, phase == .focus {
            let keep = Calendar.current.date(byAdding:.day,value:-89,to:Calendar.current.startOfDay(for:until)) ?? until
            history.removeAll { $0.end < keep }
            let pit = strategy.map { $0.index + 1 < $0.stints.count } ?? false
            history.append(Stint(compound: compound, end: until, pit: pit,sectors:sectors))
            if Theme.isF1 && RaceOptions.active.weekend && Calendar.current.isDateInToday(until) {
                let goal = RaceOptions.active.goal
                podium = score(goal: goal, now: until).reachedGoal(adding: compound.minutes)
            }
            if defaults === UserDefaults.standard && Theme.isF1 && PitWall.shared.career {
                Career.shared.record(on:until) { $0.minutes += compound.minutes; $0.purple += records.count }
            }
            sectors = FocusSectors()
            defaults.set(try? JSONEncoder().encode(history), forKey: Self.historyKey)
        }
        if var plan = strategy {
            if let (next, minutes) = plan.advance(after: phase) {
                strategy = plan
                compound = next == .focus ? plan.stints[plan.index] : nil
                startedAt = until
                let deadline = until.addingTimeInterval(Double(minutes * 60))
                session = .running(next, until: deadline)
                if deadline > Date() {
                    let pit = next == .rest
                    let title = pit ? L("Nghỉ 5 phút", "5-minute break") : L("Đang tập trung", "Focusing")
                    let tyre = plan.stints[plan.index + (pit ? 1 : 0)]
                    AlertCenter.shared.post(NotchAlert(
                        kind: .focusEnded, title: podium ? podiumTitle : title, highlight: nil,
                        subtitle: L("\(tyre.rawValue), \(tyre.minutes) phút", "\(tyre.rawValue), \(tyre.minutes) min"),
                        icon: .symbol(pit ? "tray.full" : "timer"), tone: .green, priority: 2, duration: 4,
                        action: .none, pitTyre: pit ? tyre : nil, nextStint: !pit, podium: podium, purple:records))
                }
                // Giữ mốc tuyệt đối, bỏ qua thông báo cũ nếu Mac vừa thức dậy.
                scheduleAlarm()
                return
            }
            cancel()
            let count = plan.stints.count, minutes = plan.duration
            AlertCenter.shared.post(NotchAlert(
                kind: .focusEnded, title: podium ? podiumTitle : L("Đã hoàn thành chiến thuật", "Strategy complete"), highlight: nil,
                subtitle: L("\(count) phiên, \(minutes) phút cả nghỉ", "\(count) stints, \(minutes) min including breaks"),
                icon: .symbol("flag.checkered"), tone: .green, priority: 2, duration: 6, action: .none, podium: podium, strategyComplete: true, purple:records))
            return
        }
        cancel()
        let focusCompleted = phase == .focus
        let pitStop = focusCompleted && Theme.isF1
        AlertCenter.shared.post(NotchAlert(
            kind: .focusEnded,
            title: podium ? podiumTitle : focusCompleted ? L("Hết giờ tập trung", "Focus session complete") : L("Hết giờ nghỉ", "Break complete"),
            highlight: nil,
            subtitle: pitStop ? L("Nghỉ 5 phút", "5-minute break") :
                focusCompleted ? L("Đến lúc nghỉ một chút.", "Time for a short break.") : L("Sẵn sàng tập trung tiếp?", "Ready to get back to it?"),
            icon: .symbol(pitStop ? "tray.full" : phase.symbol), tone: .green, priority: 2, duration: 6, action: .none,
            podium: podium, purple:records,
            button: focusCompleted ? (pitStop ? L("Vào pit", "Box now") : L("Nghỉ 5 phút", "Take a 5-minute break")) : nil,
            buttonAction: focusCompleted ? .startFocusBreak : .none))
    }
}

@MainActor
enum FocusTimerMenu {
    static func pop() {
        if Theme.isF1 {
            RoostMenu.shared.show(key: "focusTimer", anchor: nil) { close, resized in
                RacingFocusPanel(timer: .shared, close: close)
                    .padding(RoostMenuView.margin)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { resized($0) }
            }
        } else {
            RoostMenu.shared.show(items(), key: "focusTimer")
        }
    }

    private static func items() -> [RoostMenuItem] {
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
                timer.beginBreak()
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
        if Theme.isF1 && session.phase == .focus { return Racing.accent }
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
            RacingSymbol(symbol: session.symbol, side: 13).font(.system(size: 10, weight: .semibold))
            Text(L("\(minutes)p", "\(minutes)m"))
                .font(.ui(11, weight: .semibold).monospacedDigit())
                .lineLimit(1)
        }
        .foregroundStyle(Theme.isCassette ? CassettePalette.label : FocusTimerGlyph.color(session))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(session.statusText)
    }
}
