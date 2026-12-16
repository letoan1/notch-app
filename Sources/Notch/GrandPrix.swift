import SwiftUI

struct GrandPrix: Codable, Equatable {
    let id: String
    let name: String
    let venue: String
    let sessions: [Session]
    struct Session: Codable, Equatable {
        let name: String
        let start: Date
    }
    var circuit: RacingCircuit? {
        let names = ["albert_park":"Albert Park","shanghai":"Shanghai","suzuka":"Suzuka","miami":"Miami",
                     "villeneuve":"Gilles-Villeneuve","monaco":"Monaco","catalunya":"Barcelona-Catalunya",
                     "red_bull_ring":"Red Bull Ring","silverstone":"Silverstone","spa":"Spa-Francorchamps",
                     "hungaroring":"Hungaroring","zandvoort":"Zandvoort","monza":"Monza","madring":"Madring",
                     "baku":"Baku","sepang":"Sepang","marina_bay":"Marina Bay","americas":"Circuit of the Americas",
                     "rodriguez":"Hermanos Rodríguez","interlagos":"Interlagos","vegas":"Las Vegas Strip",
                     "losail":"Lusail","yas_marina":"Yas Marina"]
        return RacingCircuit.season.first { $0.name == names[venue] }
    }

    static func decode(_ data:Data) throws -> [GrandPrix] {
        typealias Object = [String:Any]
        guard let json = try JSONSerialization.jsonObject(with:data) as? Object,
              let root = json["MRData"] as? Object, let table = root["RaceTable"] as? Object,
              let races = table["Races"] as? [Object] else { throw URLError(.cannotParseResponse) }
        let iso = ISO8601DateFormatter()
        return races.compactMap { item in
            guard let circuit = item["Circuit"] as? Object, let code = circuit["circuitId"] as? String,
                  let title = item["raceName"] as? String, let day = item["date"] as? String else { return nil }
            let stages = [("FirstPractice","FP1"),("SecondPractice","FP2"),("ThirdPractice","FP3"),
                          ("SprintQualifying","Sprint Qualifying"),("Sprint","Sprint"),("Qualifying","Qualifying"),("","Race")]
            let sessions = stages.compactMap { field,label -> Session? in
                let object = field.isEmpty ? item : item[field] as? Object
                guard let date = object?["date"] as? String, let time = object?["time"] as? String,
                      let start = iso.date(from:date+"T"+time) else { return nil }
                return Session(name:label,start:start)
            }.sorted { $0.start < $1.start }
            guard !sessions.isEmpty else { return nil }
            return GrandPrix(id:code+day,name:title,venue:code,sessions:sessions)
        }.sorted { $0.id.suffix(10) < $1.id.suffix(10) }
    }

    static func preview(now:Date) -> Self {
        let sessions = ["FP1","Sprint Qualifying","Sprint","Qualifying","Race"].enumerated().map {
            Session(name:$0.element,start:now.addingTimeInterval(3600+Double($0.offset)*39600))
        }
        return GrandPrix(id:"demo",name:"Chinese Grand Prix",venue:"shanghai",sessions:sessions)
    }
}

@MainActor
final class GrandPrixFeed: ObservableObject {
    static let shared = GrandPrixFeed()
    private let defaults = UserDefaults.standard
    @Published private(set) var weekends = [GrandPrix]()
    @Published private(set) var failed = false
    @Published private(set) var loading = false
    private var lastAttempt = Date.distantPast
    private init() {
        if let data = defaults.data(forKey:"f1.gp.cache") {
            weekends = (try? JSONDecoder().decode([GrandPrix].self,from:data)) ?? []
        }
    }

    func refresh(force:Bool = false) async {
        guard !loading, Theme.isF1, PitWall.shared.schedule else { return }
        let updated = defaults.object(forKey:"f1.gp.updated") as? Date ?? .distantPast
        guard force || (-updated.timeIntervalSinceNow > 86400 && -lastAttempt.timeIntervalSinceNow > 600) else { return }
        loading = true
        lastAttempt = Date()
        defer { loading = false }
        let year = Calendar(identifier:.gregorian).component(.year,from:Date())
        do {
            var races = [GrandPrix]()
            for y in year...year+1 {
                let url = URL(string:"https://api.jolpi.ca/ergast/f1/\(y).json")!
                let (data,response) = try await URLSession.shared.data(for:URLRequest(url:url,timeoutInterval:12))
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                races += try GrandPrix.decode(data)
                if races.contains(where: { $0.sessions.contains { $0.start > Date() } }) { break }
            }
            guard !Task.isCancelled, PitWall.shared.schedule else { return }
            failed = false
            weekends = races
            defaults.set(try JSONEncoder().encode(races),forKey:"f1.gp.cache")
            defaults.set(Date(),forKey:"f1.gp.updated")
        } catch { if !Task.isCancelled { failed = true } }
    }
}

struct GrandPrixBoard: View {
    @ObservedObject private var feed = GrandPrixFeed.shared
    var preview = false
    private var reference = State(initialValue:Date())
    var body: some View {
        TimelineView(.periodic(from:.now,by:60)) { tick in
            let now = tick.date
            let races = preview ? [GrandPrix.preview(now:reference.wrappedValue)] : feed.weekends
            if let race = races.first(where: { $0.sessions.contains { $0.start > now } }) {
                HStack(spacing:14) {
                    if let track = race.circuit {
                        Canvas { ctx,size in
                            let path = track.route.outline(using:track.route.projection(in:size,inset:6))
                            ctx.stroke(path,with:.color(Racing.accent),lineWidth:3)
                        }.frame(width:98,height:74)
                    }
                    VStack(alignment:.leading,spacing:3) {
                        Text(race.name).font(.ui(13,weight:.heavy)).lineLimit(1).minimumScaleFactor(0.7)
                        ForEach(race.sessions.filter { $0.start > now },id:\.name) { session in
                            HStack {
                                Text(session.name)
                                Spacer()
                                Text(session.start,format:.dateTime.day().month(.twoDigits).hour().minute())
                                let minutes = max(1,Int(ceil(session.start.timeIntervalSince(now)/60)))
                                Text(String(format:"−%dh%02d",minutes/60,minutes%60)).foregroundStyle(Racing.accent)
                            }.font(.system(size:10,weight:.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
                        }
                    }
                }
            } else {
                Text(feed.loading ? L("Đang tải lịch đua…","Loading schedule…") :
                        L("Chưa có giờ xuất phát cho chặng tiếp theo.","No start time available for the next Grand Prix."))
                    .font(.ui(12,weight:.medium))
            }
        }
    }
}

struct GrandPrixSettings: View {
    @ObservedObject private var wall = PitWall.shared
    @ObservedObject private var feed = GrandPrixFeed.shared
    var body:some View {
        SSection("Grand Prix Weekend",note:L("Giờ địa phương. Chỉ gửi năm của mùa giải tới Jolpica.","Local times. Only the season year is requested from Jolpica.")) {
            SToggleRow(icon:"calendar",title:L("Tự cập nhật lịch đua","Automatically update schedule"),isOn:$wall.schedule)
            if wall.schedule {
                SBlock {
                    VStack(alignment:.leading,spacing:8) {
                        GrandPrixBoard()
                        HStack {
                            Link("Jolpica F1",destination:URL(string:"https://api.jolpi.ca/docs/")!)
                            if feed.failed { Text(L("Lỗi cập nhật, dùng lịch đã lưu.","Offline, using saved schedule.")) }
                            Spacer()
                            Button(L("Cập nhật","Refresh")) { Task { await feed.refresh(force:true) } }.disabled(feed.loading)
                        }.font(.caption)
                    }
                }.task { await feed.refresh() }
            }
        }
    }
}
