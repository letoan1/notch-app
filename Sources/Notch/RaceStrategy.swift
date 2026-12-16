import SwiftUI

struct RaceFuel {
    struct Sample {
        let time: Date
        let percent: Double
    }
    let deadline: Date
    var samples: [Sample] = []
    var warned = false

    mutating func append(_ percent: Double, at time: Date) {
        if let last = samples.last {
            guard time > last.time else { return }
            if percent < last.percent { samples.removeAll() }
            else if percent == last.percent && time.timeIntervalSince(last.time) < 60 { return }
        }
        samples.append(Sample(time: time, percent: percent))
        samples = Array(samples.filter { time.timeIntervalSince($0.time) <= 10800 }.suffix(60))
    }

    func projectedLimit(now: Date) -> Date? {
        guard samples.count >= 3, let first = samples.first, let last = samples.last,
              last.percent < 100, last.percent-first.percent >= 2,
              last.time.timeIntervalSince(first.time) >= 120, now.timeIntervalSince(last.time) < 1800 else { return nil }
        let seconds = last.time.timeIntervalSince(first.time) * (100-last.percent)/(last.percent-first.percent)
        let date = last.time.addingTimeInterval(seconds)
        return date > now && deadline > now ? date : nil
    }

    func exhaustion(now: Date) -> Date? {
        projectedLimit(now: now).flatMap { $0 < deadline ? $0 : nil }
    }

    func remainingAtReset(now: Date) -> Int? {
        guard let last = samples.last, let end = projectedLimit(now: now) else { return nil }
        let fraction = end.timeIntervalSince(deadline) / end.timeIntervalSince(last.time)
        return max(0, Int(((100-last.percent) * fraction).rounded()))
    }
}

/// Chỉ lấy mẫu khi chính nguồn mức dùng có cập nhật, không gọi thêm API.
@MainActor
final class RaceStrategy: ObservableObject {
    static let shared = RaceStrategy()
    @Published private(set) var fuel: [String:RaceFuel] = [:]
    private var resets: [String:Timer] = [:]

    func clear(_ name: String) {
        for suffix in [" 5H"," 7D"] {
            let key = name + suffix
            fuel[key] = nil
            resets.removeValue(forKey:key)?.invalidate()
        }
    }

    func observe(_ name: String, five: ClaudeUsage.Limit?, week: ClaudeUsage.Limit?, at time: Date) {
        guard Theme.isF1, RaceOptions.active.strategy else { return }
        for (label, limit) in [(name+" 5H",five),(name+" 7D",week)] {
            guard let limit, limit.resetsAt > Date() else { continue }
            let changed = fuel[label]?.deadline != limit.resetsAt
            var series = changed ? RaceFuel(deadline:limit.resetsAt) : fuel[label]!
            series.append(limit.usedPercent,at:time)
            if !series.warned && (limit.usedPercent >= 90 || series.exhaustion(now:.now) != nil) {
                series.warned = true
                RaceEngineer.shared.send(.quota(label,percent:Int(limit.usedPercent)),title:"FUEL TARGET",id:label,expires:min(limit.resetsAt, Date().addingTimeInterval(60)))
            }
            fuel[label] = series
            if name == "Codex", limit.usedPercent > 0, changed || resets[label] == nil {
                resets[label]?.invalidate()
                let timer = Timer(fire:limit.resetsAt,interval:0,repeats:false) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self, self.fuel[label]?.deadline == limit.resetsAt else { return }
                        self.resets[label] = nil
                        if RaceOptions.active.strategy && Date().timeIntervalSince(limit.resetsAt) < 180 {
                            RaceEngineer.shared.send(.quota(label,percent:nil),title:"GREEN FLAG",id:label)
                        }
                    }
                }
                timer.tolerance = 2
                resets[label] = timer
                RunLoop.main.add(timer,forMode:.common)
            }
        }
    }

    static func standings(_ quotas: [RacingQuota], now: Date) -> [(String, Double)] {
        quotas.compactMap { q -> (String, Double)? in
            guard let short = q.short, short.resetsAt > now else { return nil }
            let week = q.week.flatMap { $0.resetsAt > now ? $0.usedPercent : nil } ?? 0
            return (q.name, max(0,100-max(week,short.usedPercent)))
        }.sorted { $0.1 > $1.1 }
    }

    static func advice(_ quotas: [RacingQuota], now: Date) -> String {
        let available = standings(quotas, now: now)
        guard let first = available.first else { return "" }
        if first.1 <= 0 { return L("Đã chạm hạn mức", "Limit reached") }
        if available.count == 2 && first.1 == available.last?.1 { return L("Dư địa ngang nhau","Equal headroom") }
        if available.count > 1 {
            return L("Dùng \(first.0) · còn \(Int(first.1))%", "Use \(first.0) · \(Int(first.1))% left")
        }
        return L("\(first.0) còn \(Int(first.1))%", "\(first.0) \(Int(first.1))% left")
    }
}

struct RaceStrategyStrip: View {
    @ObservedObject private var strategy = RaceStrategy.shared
    let quotas: [RacingQuota]
    let now: Date
    var body: some View {
        let windows = quotas.reduce(into: [String: Date]()) { windows, q in
            windows[q.name+" 5H"] = q.short?.resetsAt
            windows[q.name+" 7D"] = q.week?.resetsAt
        }
        let active = strategy.fuel.filter { windows[$0.key] == $0.value.deadline && $0.value.deadline > now }
        let risk = active.compactMap { name,series in series.exhaustion(now:now).map { (name,$0) } }.min { $0.1 < $1.1 }
        let forecast = active.compactMap { name, series in
            series.remainingAtReset(now: now).map { (name, $0) }
        }.min { $0.1 < $1.1 }
        let leader = risk?.0 ?? forecast?.0 ?? active.max { $0.value.samples.count < $1.value.samples.count }?.key
        HStack(spacing:6) {
            Text(RaceStrategy.advice(quotas,now:now)).foregroundStyle(.mint)
            if let leader, let fuel = active[leader], fuel.samples.count > 1 {
                if risk == nil { Text(leader).foregroundStyle(Racing.silver) }
                Canvas { context,size in
                    var path = Path()
                    for (i,s) in fuel.samples.enumerated() {
                        let point = CGPoint(x:Double(i)*size.width/Double(fuel.samples.count-1),
                                            y:size.height*(1-s.percent/100))
                        if i == 0 { path.move(to:point) } else { path.addLine(to:point) }
                    }
                    context.stroke(path,with:.color(risk == nil ? Racing.accent : .yellow),lineWidth:1.5)
                }.frame(width:46,height:11)
                if risk == nil, let remaining = fuel.remainingAtReset(now: now) {
                    Text(L("~\(remaining)% khi reset", "~\(remaining)% at reset")).foregroundStyle(Racing.silver)
                }
            }
            if let risk {
                Text(risk.0 + " · " + L("ước hết", "est. limit") + " " + risk.1.formatted(date:.omitted,time:.shortened)).foregroundStyle(.yellow)
            }
        }.help(L("So sánh phần trăm còn lại thấp nhất giữa 5H và 7D. Ước tính từ ít nhất 3 lần đo.", "Compares the lower remaining percentage of 5H and 7D. Estimates use at least 3 samples."))
    }
}

struct WeekendScore {
    var minutes: Int
    var count: Int
    var stops: Int
    var streak: Int
    var best: Int
    var goal: Int
    func reachedGoal(adding minutesAdded: Int) -> Bool {
        minutes >= goal && minutes - minutesAdded < goal
    }
    var badge: String {
        if streak >= 7 && minutes >= goal { return "WORLD CHAMPION" }
        if minutes >= goal { return "RACE WINNER" }
        if count >= 3 { return "QUALIFYING" }
        return count > 0 ? "FREE PRACTICE" : "FORMATION LAP"
    }
    var record: Bool { best > 0 && minutes > best }
    static func calculate(_ stints: [FocusTimer.Stint], goal: Int, now: Date, calendar: Calendar = .current) -> Self {
        let today = calendar.startOfDay(for:now)
        let groups = Dictionary(grouping:stints) { calendar.startOfDay(for:$0.end) }
        let totals = groups.mapValues { group in group.reduce(0) { $0+$1.compound.minutes } }
        let minutes = totals[today] ?? 0
        var streak = 0
        var date = today
        if minutes < goal, let previous = calendar.date(byAdding:.day,value:-1,to:today) { date = previous }
        while (totals[date] ?? 0) >= max(1,goal) {
            streak += 1
            guard let prior = calendar.date(byAdding:.day,value:-1,to:date) else { break }
            date = prior
        }
        let current = groups[today] ?? []
        return Self(minutes: minutes,count:current.count,stops:current.filter { $0.pit == true }.count,
                    streak:streak,best:totals.filter { $0.key < today }.values.max() ?? 0,goal:goal)
    }
}

struct RaceResults: View {
    let score: WeekendScore
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                if score.minutes >= score.goal {
                    Image(systemName:"trophy.fill").foregroundStyle(.yellow)
                } else { RaceControlGlyph(flag:.finish,side:18) }
                Text(score.badge).font(.system(size:14,weight:.black).italic())
                Spacer()
                Text("#\(Racing.driver.id)  " + Racing.driver.team.uppercased()).foregroundStyle(Racing.accent)
            }
            RacingMeter(value:min(1,Double(score.minutes)/Double(max(1,score.goal))),count:25,tint:Racing.accent).frame(height:5)
            HStack {
                cell("FOCUS (MIN)","\(score.minutes)/\(score.goal)")
                cell("STINTS","\(score.count)")
                cell("PIT","\(score.stops)")
                cell(L("CHUỖI","STREAK"),"\(score.streak)d")
            }
            if score.best > 0 {
                Text(score.record ? "FASTEST LAP  +\(score.minutes-score.best) min" :
                    L("Kỷ lục trước hôm nay  \(score.best) phút","Previous best  \(score.best) min"))
                    .foregroundStyle(score.record ? .purple : Racing.silver)
            }
        }.font(.ui(10,weight:.bold)).foregroundStyle(.white).padding(12)
            .background(Racing.graphite,in:RoundedRectangle(cornerRadius:9))
    }
    private func cell(_ name:String,_ value:String) -> some View {
        VStack(alignment:.leading,spacing:2) {
            Text(name).font(.ui(9,weight:.bold)).foregroundStyle(Racing.silver)
            Text(value).font(.system(size:13,weight:.bold,design:.monospaced)).lineLimit(1).minimumScaleFactor(0.75)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
