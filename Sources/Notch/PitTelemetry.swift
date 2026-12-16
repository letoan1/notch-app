import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

struct PitTelemetry: View {
    let stats: SystemStats.Snapshot
    var demo = false
    @ObservedObject private var wall = PitWall.shared
    @ObservedObject private var coach = PitCoach.shared
    var body:some View {
        let cpu = min(1,max(0,stats.cpu ?? 0))
        let traffic = (stats.down ?? 0)+(stats.up ?? 0)
        let speed = SystemStats.rate(traffic)
        let heat = stats.thermal == .critical || stats.thermal == .serious
        let thermal = heat ? "HOT" : stats.thermal == .fair ? "WARM" : "OK"
        VStack(spacing:6) {
            HStack {
                Text("LIVE TELEMETRY").font(.system(size:11,weight:.black).italic()).foregroundStyle(Racing.accent)
                Spacer()
                Text("CPU  " + (stats.cpu == nil ? "–" : "\(Int(cpu*100))%"))
                Text("RAM  \(Int(100*Double(stats.memUsed)/max(1,Double(stats.memTotal))))%")
            }.font(.system(size:10,weight:.bold,design:.monospaced))
            HStack(spacing:2) {
                ForEach(0..<24,id:\.self) { i in
                    let tint:Color = i < 12 ? .green : i < 19 ? .red : .purple
                    RoundedRectangle(cornerRadius:1.5).fill(tint.opacity(Double(i)<cpu*24 ? 1 : 0.2))
                }
            }.frame(height:10)
            HStack {
                gauge("RAM", stats.memUsed == 0 ? "–" : SystemStats.gb(stats.memUsed), Racing.accent)
                gauge("NET",stats.down == nil ? "–" : speed.value + speed.unit,.white)
                gauge("ERS",stats.batteryPercent.map { "\($0)%" } ?? "–",.mint)
                gauge("TEMP",thermal,heat ? .red : .green)
            }
            if !demo && wall.coach {
                Button { coach.request(stats) } label: {
                    HStack(spacing:6) {
                        Image(systemName:coach.generated ? "sparkles" : "headphones").foregroundStyle(Racing.accent)
                        Text(coach.busy ? L("Đang nghe radio…","Listening…") :
                                coach.line ?? L("Hỏi kỹ sư đường đua","Ask race engineer"))
                            .font(.ui(10,weight:.semibold)).lineLimit(2).minimumScaleFactor(0.85)
                        Spacer()
                        Image(systemName:"waveform").foregroundStyle(Racing.silver)
                    }.padding(6).background(Racing.graphite,in:RoundedRectangle(cornerRadius:5))
                }.buttonStyle(.plain).disabled(coach.busy)
            }
        }.foregroundStyle(.white).monospacedDigit()
        .help(L("RAM tính bằng GB. NET là tổng tải lên và tải xuống. TEMP là trạng thái nhiệt của macOS.","RAM in GB. NET combines upload and download. TEMP reflects macOS thermal state."))
    }

    private func gauge(_ label:String,_ value:String,_ tint:Color) -> some View {
        VStack(spacing:1) {
            Text(label).font(.system(size:9,weight:.bold)).foregroundStyle(Racing.silver)
            Text(value).font(.system(size:14,weight:.heavy,design:.monospaced)).foregroundStyle(tint)
                .lineLimit(1).minimumScaleFactor(0.6)
        }.frame(maxWidth:.infinity)
    }
}

/// No commands, prompt history or calendar entries leave the app.
@MainActor
final class PitCoach: ObservableObject {
    static let shared = PitCoach()
    @Published private(set) var busy = false
    @Published private(set) var line:String?
    @Published private(set) var generated = false
    private var expiry:Task<Void,Never>?

    static func advice(_ s:SystemStats.Snapshot, quota:(String,Int)?, work:Int) -> RaceCall {
        if s.thermal == .critical || s.thermal == .serious { return .heat }
        if !s.batteryOnAC && (s.batteryPercent ?? 100) <= 20 { return .low }
        if let (label,usage) = quota, usage >= 80 { return .quota(label,percent:usage) }
        if (s.cpu ?? 0) >= 0.85 { return .init(line:L("CPU đang tải cao. Giữ nhịp, đợi máy rảnh rồi chạy lượt mới.","High CPU load. Hold pace before the next run."),flag:.caution) }
        if work >= 90 { return .init(line:L("Đã tập trung \(work) phút hôm nay. Vào pit nghỉ một chút.","\(work) minutes in focus today. Box for a short break.")) }
        return .init(line:L("Máy ổn định. Giữ nhịp, tập trung vào vòng này.","Systems stable. Hold pace and focus on this lap."))
    }

    func request(_ stats:SystemStats.Snapshot) {
        guard !busy, PitWall.shared.coach else { return }
        let quota = RaceStrategy.shared.fuel.compactMap { name,series -> (String,Int)? in
            guard series.deadline > Date(), let sample = series.samples.last,
                  sample.time.timeIntervalSinceNow > -1800, sample.percent.isFinite else { return nil }
            return (name,Int(min(100,max(0,sample.percent))))
        }.max { $0.1 < $1.1 }
        let minutes = FocusTimer.shared.stints(on:.now).reduce(0) { $0+$1.compound.minutes }
        let base = Self.advice(stats,quota:quota,work:minutes)
        busy = true
        generated = false
        expiry?.cancel()
        Task {
            defer { busy = false }
            var call = base
            var title = "PIT WALL"
            #if canImport(FoundationModels)
            if #available(macOS 26.0,*), SystemLanguageModel.default.isAvailable,
               !SystemMonitor.shared.lowPower, stats.thermal != .critical && stats.thermal != .serious {
                let language = Lang.isVietnamese ? "Vietnamese" : "English"
                let session = LanguageModelSession(instructions:"You are a race engineer. Write one short radio message in \(language) under 85 characters. Preserve the supplied advice. Do not invent any data or numbers. No emoji.")
                let fuel = quota.map { "\($0.0) \($0.1)%" } ?? "unknown"
                let prompt = "CPU \(stats.cpu.map { String(Int($0*100)) } ?? "unknown")%, quota used \(fuel), focus \(minutes) minutes. Advice: \(base.line)"
                if let response = try? await session.respond(to:prompt) {
                    let value = response.content.trimmingCharacters(in:.whitespacesAndNewlines)
                    if !value.isEmpty, value.count <= 95, !value.contains("\n") {
                        call = RaceCall(line:value,flag:base.flag)
                        generated = true
                        title = "RACE ENGINEER AI"
                    }
                }
            }
            #endif
            guard Theme.isF1, PitWall.shared.coach else { return }
            line = call.line
            if RaceEngineer.on {
                RaceEngineer.shared.play(NotchAlert(kind:.push,title:title,subtitle:"",icon:.symbol("radio.fill"),tone:.green,
                                                     priority:0,duration:4,action:.none,radio:call))
            }
            expiry = Task {
                try? await Task.sleep(for:.seconds(25))
                if !Task.isCancelled { line = nil; generated = false }
            }
        }
    }
}
