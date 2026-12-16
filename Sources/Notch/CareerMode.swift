import SwiftUI

/// Equal active-time thirds. Pauses move the deadline, never the sector boundaries.
struct FocusSectors: Codable, Equatable {
    var marks = [0,0,0]
    static func index(_ life:Double) -> Int { min(2,max(0,Int((1-life)*3 + 0.000001))) }
    static func records(_ marks:[Int], previous:[[Int]]) -> [Int] {
        (0..<3).filter { i in
            guard marks.indices.contains(i), let best = previous.filter({ $0.count == 3 }).map({ $0[i] }).max() else { return false }
            return marks[i] > best
        }
    }
}

@MainActor
final class Career: ObservableObject {
    struct Round: Codable,Equatable {
        var date:Date
        var tasks = 0, builds = 0, minutes = 0, purple = 0
        var points:Int { tasks*2 + builds*5 + minutes/3 + purple*3 }
    }
    static let shared = Career()
    private let defaults: UserDefaults
    private let key = "f1.career.rounds"
    @Published private(set) var rounds: [Round]
    init(_ defaults:UserDefaults = .standard) {
        self.defaults = defaults
        rounds = defaults.data(forKey:key).flatMap { try? JSONDecoder().decode([Round].self,from:$0) } ?? []
    }
    func record(on date:Date = .now,_ update:(inout Round)->Void) {
        let cal = Calendar.current
        let day = cal.startOfDay(for:date)
        var saved = rounds
        if let i = saved.firstIndex(where:{cal.isDate($0.date,inSameDayAs:day)}) { update(&saved[i]) }
        else { var result = Round(date:day); update(&result); saved.append(result) }
        rounds = Array(saved.sorted { $0.date > $1.date }.prefix(365))
        defaults.set(try? JSONEncoder().encode(rounds),forKey:key)
    }
    var total:Int { rounds.reduce(0){$0+$1.points} }
    var today:Round { rounds.first(where:{Calendar.current.isDateInToday($0.date)}) ?? Round(date:.now) }
}

struct CareerPanel: View {
    @ObservedObject private var career = Career.shared
    var demo = false
    var body:some View {
        let day = demo ? Career.Round(date:.now,tasks:4,builds:2,minutes:60,purple:1) : career.today
        let total = demo ? 184 : career.total
        VStack(alignment:.leading,spacing:7) {
            HStack {
                Image(systemName:"trophy.fill").foregroundStyle(.yellow)
                Text("LV \(1+total/100)   /   \(total) PTS").font(.ui(14,weight:.heavy))
                Spacer()
                Text(L("Hôm nay +\(day.points)","Today +\(day.points)")).font(.ui(12,weight:.bold))
            }
            ProgressView(value:Double(total%100)/100).tint(Racing.accent)
            HStack {
                Text("Focus  \(day.minutes)m")
                Spacer()
                Text(L("Tác vụ  \(day.tasks)","Tasks  \(day.tasks)"))
                Spacer()
                Text("Build  \(day.builds)")
                Spacer()
                Text("S  \(day.purple)").foregroundStyle(.purple)
            }.font(.ui(11,weight:.semibold)).monospacedDigit()
            if !demo {
                ForEach(career.rounds.prefix(7),id:\.date) { round in
                    HStack {
                        Text(round.date,style:.date)
                        Spacer()
                        Text("\(round.points) PTS").monospacedDigit()
                    }.font(.caption)
                }
            }
        }
    }
}

struct FocusSplitBar: View {
    let life:Double
    let records:[Int]
    var body:some View {
        HStack(spacing:3) {
            ForEach(0..<3,id:\.self) { i in
                let done = (1-life)*3 >= Double(i+1)-0.000001
                let best = done && records.contains(i)
                let active = FocusSectors.index(life) == i
                Text("S\(i+1)").font(.system(size:9,weight:.heavy,design:.monospaced))
                    .foregroundStyle(best || done || active ? .white : Racing.silver)
                    .frame(width:24,height:14)
                    .background(best ? Color.purple : done ? .green.opacity(0.54) : active ? Racing.accent.opacity(0.55) : Racing.graphite,
                                in:RoundedRectangle(cornerRadius:3))
                    .shadow(color:best ? .purple : .clear,radius:4)
            }
        }
    }
}

struct CareerSettings:View {
    @ObservedObject private var wall = PitWall.shared
    var body:some View {
        if wall.career {
            SSection("Career Mode",note:L("Mỗi ngày là một chặng. Mỗi 3 phút Focus hoàn tất được 1 điểm, tác vụ +2, lệnh thành công +5, sector kỷ lục +3. Lên cấp mỗi 100 điểm.",
                                          "Each day is a race. Earn 1 point per 3 completed Focus minutes, 2 per task, 5 per successful command and 3 per record sector. Level up every 100 points.")) {
                SBlock {
                    VStack(alignment:.leading,spacing:10) {
                        CareerPanel()
                        Text(L("Purple Sector so sánh từng phần ba của phiên cùng loại lốp. Mỗi tác vụ thành công cộng một, mỗi lần tạm dừng trừ một.",
                               "Purple Sector compares equal thirds on the same tyre. Each success adds one, each pause subtracts one.")).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
