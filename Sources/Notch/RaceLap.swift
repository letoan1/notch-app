import SwiftUI
import CryptoKit

/// Chỉ giữ thời gian và các mốc tiến độ do tác vụ gửi. Tên và lệnh không nằm trong lịch sử.
struct RaceLap: Equatable {
    struct Mark: Codable, Equatable {
        let progress: Double
        let seconds: Double
    }
    struct Run: Codable, Equatable {
        let total: Double
        let marks: [Mark]
        func sector(_ i: Int) -> Double? {
            func end(_ index: Int) -> Double? {
                if index < 0 { return 0 }
                if index == 2 { return total }
                return marks.first { abs($0.progress-Double(index+1)/3) <= 0.006 }?.seconds
            }
            guard let b = end(i), let a = end(i-1), b > a else { return nil }
            return b-a
        }
        func position(at seconds: Double) -> Double? {
            guard !marks.isEmpty else { return nil }
            let points = [Mark(progress: 0, seconds: 0)] + marks + [Mark(progress: 1, seconds: total)]
            for (a,b) in zip(points, points.dropFirst()) where seconds <= b.seconds && b.seconds > a.seconds {
                return a.progress + (b.progress-a.progress)*max(0,seconds-a.seconds)/(b.seconds-a.seconds)
            }
            return 1
        }
    }
    struct Record: Codable, Equatable {
        var best: Run
        var last: Run
        var sectors: [Double?]
        var laps: Int
        var date: Date
    }
    let key: String
    let start: Date
    var previous: Record?
    var marks: [Mark] = []
    var result: Run?
    var fastest: Bool {
        guard let result, let previous else { return false }
        return result.total < previous.best.total
    }
    static let storage = "f1.ghost.records"
    static func history(_ defaults: UserDefaults) -> [String: Record] {
        guard let data = defaults.data(forKey: storage) else { return [:] }
        return (try? JSONDecoder().decode([String:Record].self, from: data)) ?? [:]
    }
    init(title: String, app: String?, start: Date, defaults: UserDefaults = .standard) {
        self.start = start
        key = Data(SHA256.hash(data:Data(((app ?? "") + "\n" + title).utf8))).base64EncodedString()
        previous = Self.history(defaults)[key]
    }
    mutating func mark(_ value: Double?, now: Date) {
        guard result == nil, let value, value > 0, value < 1, now > start else { return }
        let position = (value*100).rounded()/100
        guard position < 1 && position > (marks.last?.progress ?? 0) else { return }
        marks.append(Mark(progress:position, seconds:now.timeIntervalSince(start)))
    }
    mutating func finish(seconds: Double, defaults: UserDefaults = .standard) {
        guard result == nil, seconds.isFinite, seconds > 0, seconds < 86400 else { return }
        let run = Run(total:seconds, marks:marks.filter { $0.seconds < seconds })
        var history = Self.history(defaults)
        previous = history[key]
        result = run
        var data = previous ?? Record(best:run,last:run,sectors:[nil,nil,nil],laps:0,date:.now)
        data.laps += 1
        data.last = run
        data.date = Date()
        if fastest { data.best = run }
        for i in 0..<3 {
            if let s = run.sector(i), s < (data.sectors[i] ?? .infinity) { data.sectors[i] = s }
        }
        history[key] = data
        if history.count > 40, let old = history.min(by: { $0.value.date < $1.value.date }) { history[old.key] = nil }
        if let encoded = try? JSONEncoder().encode(history) { defaults.set(encoded,forKey:Self.storage) }
    }

    var summary: String? {
        guard let result else { return nil }
        let duration = String(format:"%.2fs", result.total)
        guard let previous else { return "LAP 01  " + duration }
        let delta = result.total - previous.best.total
        return (fastest ? "FASTEST LAP  " : "LAP \(previous.laps+1)  ") + duration + String(format:"  %+.2fs", delta)
    }
    func tint(_ index: Int) -> Color {
        let run = result ?? Run(total:0,marks:marks)
        guard let s = run.sector(index) else { return Racing.silver }
        if let best = previous?.sectors[index], s < best { return .purple }
        if let last = previous?.last.sector(index), s > last { return .yellow }
        return .green
    }
}

struct GhostDisplay: View {
    let lap: RaceLap
    let progress: Double?
    var body: some View {
        TimelineView(.periodic(from:.now,by:1)) { tick in
            let elapsed = lap.result?.total ?? max(0,tick.date.timeIntervalSince(lap.start))
            let best = lap.previous?.best
            VStack(alignment:.leading,spacing:3) {
                if let progress, let ghost = best?.position(at:elapsed) {
                    GeometryReader { proxy in
                        Capsule().fill(.white.opacity(0.15)).frame(height:2).offset(y:5)
                        ForEach(0..<2) { i in
                            LapCar().frame(width:25,height:10).opacity(i == 0 ? 0.42 : 1)
                                .offset(x:max(0,proxy.size.width-25)*(i == 0 ? ghost : progress))
                        }
                    }.frame(height:11)
                }
                HStack(spacing:5) {
                    if let best {
                        Text(String(format:"PB %.2fs", best.total)).foregroundStyle(Racing.silver)
                    }
                    if let summary = lap.summary { Text(summary).foregroundStyle(lap.fastest ? .purple : .white) }
                    else { Text(String(format:"%.1fs",elapsed)).foregroundStyle(.white) }
                    if !lap.marks.isEmpty {
                        ForEach(0..<3) { i in
                            let s = (lap.result ?? RaceLap.Run(total:0, marks:lap.marks)).sector(i)
                            Text(s.map { String(format:"S%d %.1f",i+1,$0) } ?? "S\(i+1) –").foregroundStyle(lap.tint(i))
                        }
                    }
                }.font(.system(size:10,weight:.bold,design:.monospaced)).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }
}
