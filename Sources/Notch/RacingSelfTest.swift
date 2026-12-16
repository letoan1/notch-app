#if DEBUG
import Foundation

/// Chạy bản debug với --racing-selftest trước khi mở app.
@MainActor
enum RacingSelfTest {
    private static func playbackCircuit() {
        let start = Date()
        let selection = RacingCircuitSelection()
        var video = Track(bundleID: "com.google.Chrome", appName: "Chrome", title: "Video",
                          artist: "Levi", album: "", artworkURL: "", duration: 3765,
                          position: 743, isPlaying: false, fetchedAt: start)
        selection.observe(video)
        let circuit = selection.current?.id
        let paused = SecondTicks(track: video).entries(from: start, mode: .normal)
        precondition(paused.next() == start && paused.next() == nil)
        precondition(RacingCountdownFace.timeLabel(video.duration) == "1:02:45")
        video.isPlaying = true
        let finish = start.addingTimeInterval(video.duration - video.position - 1)
        let playing = SecondTicks(track: video).entries(from: finish, mode: .normal)
        precondition(playing.next() == finish && playing.next() != nil && playing.next() == nil)
        selection.observe(video)
        video.position += 5
        video.isPlaying = false
        selection.observe(video)
        precondition(circuit == selection.current?.id)
        video.duration = 0
        selection.observe(video)
    }

    static func run() {
        playbackCircuit()
        pitWall()
        strategyBoundaries()
        strategyPauseRestoreAndCancel()
        restoreAcrossMultipleDeadlines()
        restorePitAndFinish()
        flagsAndResets()
        resetLabels()
        lapRecords()
        fuelAndRadio()
        weekendAndWeather()
        print("F1 checks passed")
    }

    private static func pitWall() {
        let id = "pit-wall-" + UUID().uuidString
        let d = UserDefaults(suiteName:id)!
        defer { d.removePersistentDomain(forName:id) }
        let game = Career(d)
        game.record { $0.minutes += 30; $0.purple += 1 }
        game.record { $0.builds += 1; $0.tasks += 1 }
        precondition(game.total == 20 && game.rounds.count == 1)
        precondition(Career(d).today.points == 20)
        precondition(FocusSectors.index(1) == 0 && FocusSectors.index(0.6) == 1 && FocusSectors.index(0) == 2)
        precondition(FocusSectors.records([1,1,1],previous:[]).isEmpty)
        precondition(FocusSectors.records([2,0,2],previous:[[1,0,3],[1,-1,0]]) == [0])
        let focus = FocusTimer(defaults:d)
        focus.begin(.medium)
        focus.sectorEvent(1)
        focus.pause()
        focus.sectorEvent(1)
        precondition(focus.sectors.marks == [0,0,0])
        focus.resume()
        focus.sectorEvent(1)
        precondition(FocusTimer(defaults:d).sectors.marks == [1,0,0])
        focus.cancel()
        precondition(PitCoach.advice(.init(thermal:.serious),quota:nil,work:0).line == RaceCall.heat.line)
        precondition(PitCoach.advice(.init(),quota:("Claude 7D",92),work:0).line.contains("92"))
        let json = #"""
        {"MRData":{"RaceTable":{"Races":[{"raceName":"GP","Circuit":{"circuitId":"shanghai"},
        "date":"2026-03-15","time":"07:00:00Z","Sprint":{"date":"2026-03-14","time":"03:00:00Z"},
        "Qualifying":{"date":"2026-03-14","time":"07:00:00Z"},"FirstPractice":{"date":"2026-03-13","time":"03:30:00Z"}}]}}}
        """#
        let gp = try! GrandPrix.decode(Data(json.utf8))
        precondition(gp.count == 1 && gp[0].sessions.map(\.name) == ["FP1","Sprint","Qualifying","Race"])
        precondition((try? GrandPrix.decode(Data("{}".utf8))) == nil)
    }

    private static func lapRecords() {
        let suite = "ghost-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let now = Date()
        func lap() -> RaceLap { RaceLap(title:"Build",app:"Test",start:now,defaults:defaults) }
        var first = lap()
        precondition(first.previous == nil)
        first.mark(0.33,now:now.addingTimeInterval(10))
        first.mark(0.30,now:now.addingTimeInterval(15))
        first.mark(0.67,now:now.addingTimeInterval(20))
        first.finish(seconds:30,defaults:defaults)
        first.finish(seconds:5,defaults:defaults)
        precondition(first.result?.sector(0) == 10 && first.result?.sector(1) == 10 && first.result?.sector(2) == 10)
        precondition(first.result?.position(at:10) == 0.33 && !first.fastest)
        var faster = lap()
        faster.mark(0.5,now:now.addingTimeInterval(8))
        faster.finish(seconds:25,defaults:defaults)
        precondition(faster.fastest && faster.previous?.laps == 1)
        precondition(faster.result?.sector(0) == nil && faster.result?.sector(2) == nil)
        precondition(lap().previous?.best.total == 25 && lap().previous?.laps == 2)
        precondition(RaceLap(title:"Other",app:"Test",start:now,defaults:defaults).previous == nil)
        precondition(RaceLap.Run(total:5,marks:[]).position(at:1) == nil)
    }

    private static func fuelAndRadio() {
        let now = Date()
        let ticks = RaceCountdownTicks(end: now.addingTimeInterval(1.5)).entries(from: now, mode: .normal)
        precondition(ticks.next() == now && ticks.next() != nil && ticks.next() != nil && ticks.next() == nil)
        var fuel = RaceFuel(deadline:now.addingTimeInterval(3600))
        fuel.append(50,at:now.addingTimeInterval(-240))
        fuel.append(60,at:now.addingTimeInterval(-120))
        precondition(fuel.exhaustion(now:now) == nil)
        fuel.append(70,at:now)
        precondition(fuel.exhaustion(now:now) == now.addingTimeInterval(360))
        precondition(fuel.remainingAtReset(now: now) == 0)
        let safe = RaceFuel(deadline: now.addingTimeInterval(120), samples: fuel.samples)
        precondition(safe.remainingAtReset(now: now) == 20 && safe.exhaustion(now: now) == nil)
        precondition(safe.remainingAtReset(now: safe.deadline) == nil)
        fuel.append(2,at:now.addingTimeInterval(1))
        precondition(fuel.samples.count == 1)
        let a = RacingQuota(brand:.claude, short:.init(usedPercent:30,resetsAt:fuel.deadline),
                            week:.init(usedPercent:97,resetsAt:fuel.deadline))
        let b = RacingQuota(brand:.codex, short:.init(usedPercent:55,resetsAt:fuel.deadline),week:nil)
        precondition(RaceStrategy.standings([a,b], now: now).map { $0.1 } == [45, 3])
        precondition(RaceStrategy.advice([a,b],now:now).contains("Codex"))
        precondition(RaceStrategy.advice([a,b],now:fuel.deadline).isEmpty)
        precondition(RaceCall.quota("Claude 5H",percent:90).line.contains("Claude 5H"))
        precondition(RaceCall.quota("Codex 7D",percent:nil).line.contains("Codex 7D"))
        precondition(RaceCall.failed.flag == .stopped)
    }

    private static func weekendAndWeather() {
        var day = WeekendScore(minutes: 75, count: 3, stops: 0, streak: 0, best: 0, goal: 90)
        precondition(!day.reachedGoal(adding: 15))
        day.minutes = 90
        precondition(day.reachedGoal(adding: 15))
        day.minutes = 105
        precondition(!day.reachedGoal(adding: 15))
        let cal = Calendar.current
        let now = cal.startOfDay(for:Date()).addingTimeInterval(43200)
        var days = (0..<7).map { FocusTimer.Stint(compound:.medium,end:cal.date(byAdding:.day,value:(-$0),to:now)!) }
        let score = WeekendScore.calculate(days,goal:30,now:now)
        precondition(score.streak == 7 && score.badge == "WORLD CHAMPION")
        days.remove(at:2)
        days.append(.init(compound:.soft,end:now,pit:true))
        let record = WeekendScore.calculate(days,goal:30,now:now)
        precondition(record.record && record.minutes == 45 && record.stops == 1 && record.streak == 2)
        precondition(RaceSky.observed(code:95,day:true) == .storm)
        precondition(RaceSky.observed(code:61,day:true) == .rain)
        precondition(RaceSky.observed(code:0,day:false) == .night)
        precondition(RaceSky.daylight(hour:18) == .sunset)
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
