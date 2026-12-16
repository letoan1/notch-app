#if DEBUG
import Foundation

/// Chạy bản debug với --racing-selftest trước khi mở app.
@MainActor
enum RacingSelfTest {
    static func run() {
        strategyBoundaries()
        strategyPauseRestoreAndCancel()
        restoreAcrossMultipleDeadlines()
        restorePitAndFinish()
        flagsAndResets()
        resetLabels()
        print("F1 checks passed")
    }

    private static func strategyBoundaries() {
        var plan = FocusTimer.Strategy(stints: [.soft, .hard, .medium])
        precondition(plan.duration == 115)
        precondition(plan.advance(after: .focus)?.1 == 5)
        precondition(plan.index == 0)
        precondition(plan.advance(after: .rest)?.1 == 60)
        precondition(plan.index == 1)
        precondition(plan.advance(after: .focus)?.0 == .rest)
        precondition(plan.advance(after: .rest)?.1 == 30)
        precondition(plan.advance(after: .focus) == nil)
        precondition(!FocusTimer.Strategy(stints: []).valid)
        precondition(!FocusTimer.Strategy(stints: Array(repeating: .hard, count: 7)).valid)
    }

    private static func strategyPauseRestoreAndCancel() {
        let suite = "roost-test-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let timer = FocusTimer(defaults: defaults)
        timer.beginStrategy([.medium, .soft])
        timer.pause()
        let copy = FocusTimer(defaults: defaults)
        precondition(copy.session?.isPaused == true)
        precondition(copy.compound == .medium)
        precondition(copy.strategy?.stints == [.medium, .soft])
        copy.resume()
        precondition(copy.session?.phase == .focus)
        copy.cancel()
        precondition(copy.strategy == nil)
        precondition(copy.stints(on: Date()).isEmpty)
        precondition(FocusTimer(defaults: defaults).session == nil)
    }

    private static func restoreAcrossMultipleDeadlines() {
        let suite = "roost-test-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        struct Saved: Encodable {
            let session: FocusTimer.Session
            let compound = FocusTimer.Compound.soft
            let strategy = FocusTimer.Strategy(stints: [.soft, .medium])
        }
        let end = Date().addingTimeInterval(-360)
        let data = try! JSONEncoder().encode(Saved(session: .running(.focus, until: end)))
        defaults.set(data, forKey: "focus.session.v1")
        let timer = FocusTimer(defaults: defaults)
        timer.restoreAlarm()
        precondition(timer.session == .running(.focus, until: end.addingTimeInterval(35 * 60)))
        precondition(timer.compound == .medium)
        precondition(timer.strategy?.index == 1)
        precondition(timer.stints(on: end).map(\.compound) == [.soft])
        timer.cancel()
        precondition(FocusTimer(defaults: defaults).stints(on: end).count == 1)
    }

    private static func restorePitAndFinish() {
        let suite = "roost-test-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        struct Saved: Encodable {
            let session: FocusTimer.Session
            let compound = FocusTimer.Compound.medium
            let strategy = FocusTimer.Strategy(stints: [.medium, .soft])
        }
        let end = Date().addingTimeInterval(-30)
        defaults.set(try! JSONEncoder().encode(Saved(session: .running(.focus, until: end))), forKey: "focus.session.v1")
        let timer = FocusTimer(defaults: defaults)
        timer.restoreAlarm()
        precondition(timer.compound == nil)
        precondition(timer.session == .running(.rest, until: end.addingTimeInterval(300)))
        timer.pause()
        let restored = FocusTimer(defaults: defaults)
        precondition(restored.session?.phase == .rest && restored.session?.isPaused == true)
        precondition(restored.strategy?.stints == [.medium, .soft])
        restored.cancel()
        let earlier = end.addingTimeInterval(-1800)
        defaults.set(try! JSONEncoder().encode(Saved(session: .running(.focus, until: earlier))), forKey: "focus.session.v1")
        let finished = FocusTimer(defaults: defaults)
        finished.restoreAlarm()
        precondition(finished.session == nil && finished.strategy == nil)
        precondition(finished.stints(on: earlier.addingTimeInterval(1200)).last?.compound == .soft)
        let old = FocusTimer.Session.paused(.focus, remaining: 41)
        defaults.set(try! JSONEncoder().encode(old), forKey: "focus.session.v1")
        precondition(FocusTimer(defaults: defaults).session == old)
    }

    private static func resetLabels() {
        let now = Date()
        func limit(_ seconds: Double) -> ClaudeUsage.Limit {
            .init(usedPercent: 11, resetsAt: now.addingTimeInterval(seconds))
        }
        let claude = RacingQuota(brand: .claude, short: limit(10), week: limit(30))
        let codex = RacingQuota(brand: .codex, short: limit(40), week: limit(20))
        let clock = RacingResetClock(quotas: [claude, codex])
        var cursor = now
        for expected in ["Claude 5H", "Codex 7D", "Claude 7D", "Codex 5H"] {
            guard let next = clock.nextReset(after: cursor) else { preconditionFailure(expected) }
            precondition(clock.quotas.compactMap { $0.label(at: next) } == [expected])
            cursor = next
        }
        precondition(clock.nextReset(after: cursor) == nil)
        let same = RacingQuota(brand: .claude, short: limit(20), week: limit(20))
        let tie = RacingResetClock(quotas: [same, codex])
        let first = tie.nextReset(after: now)!
        precondition(tie.quotas.compactMap { $0.label(at: first) } == ["Claude 5H/7D", "Codex 7D"])
        let empty = RacingQuota(brand: .claude, short: nil, week: nil)
        precondition(RacingResetClock(quotas: [empty]).nextReset(after: now) == nil)
    }

    private static func flagsAndResets() {
        var alert = NotchAlert(kind: .push, title: "Build", subtitle: "", icon: .symbol("hammer"),
                               tone: .green, priority: 1, duration: 3, action: .none, liveEnded: true)
        precondition(RaceControlFlag.forAlert(alert) == .finish)
        alert.progress = 1
        alert.tone = .red
        precondition(RaceControlFlag.forAlert(alert) == .stopped)
        alert.tone = .yellow
        precondition(RaceControlFlag.forAlert(alert) == .caution)
        let now = Date()
        precondition(RacingResetClock.clock(now.addingTimeInterval(360001), now: now) == "100:00:01")
        precondition(RacingResetClock.clock(now.addingTimeInterval(-1), now: now) == "00:00:00")
        precondition(RacingResetClock.clock(nil, now: now) == "--:--:--")
    }
}
#endif
