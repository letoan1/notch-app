import SwiftUI

@MainActor
final class RaceDemo: ObservableObject {
    enum Scene: String, CaseIterable {
        case telemetry = "Live Telemetry", lights = "Lights Out", wear = "Focus"
        case coach = "Race Engineer AI", broadcast = "F1 Broadcast"
        case career = "Career Mode", gp = "Grand Prix Weekend"
        case engine = "Engine On", driver = "Driver Intro"
        case rain = "Rain Race", pit = "Pit Stop", radio = "Team Radio", red = "Red Flag"
        case ghost = "Ghost Lap", strategy = "AI Strategy", shift = "Gear Shift"

        /// Phần thẻ dưới camera, gồm tiêu đề, nội dung và vạch đích.
        var cardHeight: CGFloat {
            switch self {
            case .lights, .coach: return 88
            case .wear: return 124
            case .broadcast: return 106
            case .telemetry, .career: return 117
            case .gp: return 150
            case .radio, .red: return 78
            case .engine, .shift: return 90
            case .driver: return 96
            case .strategy: return 104
            case .ghost: return 118
            case .rain, .pit: return 150
            }
        }
    }
    static let shared = RaceDemo()
    @Published private(set) var scene: Scene?
    private var sequence: Task<Void,Never>?
    private let id = "roost.f1.experience"
    func play(_ selected: Scene? = nil, radio: (String, RaceCall)? = nil) {
        stop()
        sequence = Task {
            for item in selected.map({ [$0] }) ?? Scene.allCases {
                guard Theme.isF1, !Task.isCancelled else { return }
                scene = item
                let seconds = 4.2
                var card = NotchAlert(kind:.push,title:radio?.0 ?? (item == .radio ? "ERS  20%" : item.rawValue),subtitle:"",icon:.symbol("flag.checkered"),
                    tone:.blue,priority:0,duration:seconds,action:.none,pushID:id)
                card.demo = item
                if item == .radio { card.radio = radio?.1 ?? .low }
                AlertCenter.shared.post(card)
                do { try await Task.sleep(for:.seconds(seconds)) } catch { return }
            }
            stop()
        }
    }
    func stop() {
        sequence?.cancel()
        sequence = nil
        scene = nil
        AlertCenter.shared.dismiss(key:"push:" + id)
    }
}

struct RaceExperienceSettings: View {
    @ObservedObject private var options = RaceOptions.shared
    @ObservedObject private var demo = RaceDemo.shared
    @ObservedObject private var weather = CircuitWeather.shared
    @ObservedObject private var focus = FocusTimer.shared
    private var advanced = State(initialValue: false)
    private var previews = State(initialValue: false)
    private var city = State(initialValue: "")
    var body: some View {
        SSection(L("F1 / Trình phát", "F1 / Player")) {
            SToggleRow(icon: "circle.lefthalf.filled", title: L("Hiệu ứng mở rộng", "Extra effects"),
                        detail: L("Tắt để dùng F1 Broadcast Minimal mặc định.",
                                  "Off by default for F1 Broadcast Minimal."), isOn: $options.extraEffects)
            SToggleRow(icon:"antenna.radiowaves.left.and.right",title:"Team Radio",isOn:$options.value.radio)
            SToggleRow(icon:"chart.xyaxis.line",title:L("Dự báo hạn mức Claude và Codex","Claude and Codex quota forecast"),
                       detail:L("Dựa trên mức dùng đã quan sát. Không gọi thêm API.","Uses observed usage without extra API calls."),isOn:$options.value.strategy)
            SBlock {
                DisclosureGroup(L("Xem thử hiệu ứng", "Preview effects"), isExpanded: previews.projectedValue) {
                    if previews.wrappedValue { previewGrid.padding(.top, 8) }
                }
                .onChange(of: previews.wrappedValue) { _, open in if !open { demo.stop() } }
            }
            SBlock {
                DisclosureGroup(L("Nâng cao", "Advanced"), isExpanded: advanced.projectedValue) {
                    if advanced.wrappedValue { details.padding(.top, 10) }
                }
            }
        }.onDisappear { demo.stop() }
    }

    private var previewGrid: some View {
        VStack(spacing:10) {
            HStack {
                Label(demo.scene?.rawValue ?? L("Xem thử hiệu ứng","Preview effects"), systemImage:"flag.checkered")
                    .font(.ui(13,weight:.bold))
                Spacer()
                Button(demo.scene == nil ? L("Phát tất cả","Play all") : L("Dừng","Stop")) {
                    if demo.scene == nil { demo.play() } else { demo.stop() }
                }.buttonStyle(.borderedProminent).tint(Racing.accent)
            }
            LazyVGrid(columns:Array(repeating: GridItem(.flexible(), spacing:6),count:3),spacing:6) {
                ForEach(RaceDemo.Scene.allCases,id:\.self) { item in
                    Button { demo.play(item) } label: {
                        HStack(spacing:6) {
                            Image(systemName: demo.scene == item ? "waveform" : "play.fill")
                                .foregroundStyle(Racing.accent)
                            Text(item.rawValue).font(.ui(11,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength:0)
                        }.padding(8).background(Color.primary.opacity(0.06),in:RoundedRectangle(cornerRadius:6))
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    private var details: some View {
        VStack(spacing: 14) {
            SSection(L("Hiệu ứng và âm thanh","Effects and sound")) {
                if options.value.radio {
                    RadioSamples()
                    SToggleRow(icon:"waveform",title:L("Âm mở bộ đàm","Radio click"),isOn:$options.value.sound)
                    SToggleRow(icon:"speaker.wave.2",title:L("Giọng kỹ sư đường đua","Race engineer voice"),
                               detail:L("Giọng hệ thống chỉ đọc câu radio, không đọc tên cuộc họp hay lệnh.","The system voice reads radio calls only, never meeting names or commands."),isOn:$options.value.voice)
                }
                switches
                if options.extraEffects {
                    SToggleRow(icon:"cloud.sun", title:L("Thời tiết động","Dynamic weather"), isOn:$options.dynamicWeather)
                    if options.dynamicWeather { track }
                }
            }
            RaceExtras()
            GrandPrixSettings()
            CareerSettings()
            if options.value.weekend {
                SSection("Focus", note:L("Tổng kết trên máy trong 90 ngày gần đây. Mỗi ngày đạt mục tiêu được tính vào chuỗi.", "Local results for the last 90 days. Meet your daily target to build a streak.")) {
                    SRow("target",L("Mục tiêu mỗi ngày","Daily goal"),divider:false) {
                        Stepper(L("\(options.value.goal) phút","\(options.value.goal) min"),value:$options.value.goal,in:15...480,step:15)
                            .fixedSize()
                    }
                    SBlock {
                        TimelineView(.periodic(from: .now, by:60)) { tick in
                            RaceResults(score:focus.score(goal:options.value.goal,now:tick.date))
                        }
                    }
                }
            }
        }
    }
    @ViewBuilder private var switches: some View {
        SToggleRow(icon:"wrench.and.screwdriver",title:"Pit Stop",isOn:$options.value.pit)
        SToggleRow(icon:"person.crop.circle",title:L("Cá tính tay đua","Driver personality"),isOn:$options.value.pet)
        SToggleRow(icon:"arrow.left.arrow.right",title:L("Chuyển cảnh F1","F1 transitions"),isOn:$options.value.transitions)
        SToggleRow(icon:"stopwatch",title:"Ghost Lap",
                    detail:L("So với lần nhanh nhất của cùng tác vụ roost live. Lưu tối đa 40 tác vụ trên máy.","Compare matching roost live tasks with your best time. Up to 40 stored locally."),isOn:$options.value.ghost)
        SToggleRow(icon:"trophy",title:"Race Weekend",isOn:$options.value.weekend)
    }
    @ViewBuilder private var track: some View {
        SBlock {
            VStack(alignment:.leading,spacing:8) {
                Label(L("Thời tiết đường đua","Track weather"),systemImage:"cloud.sun").font(.ui(13,weight:.semibold))
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4)) {
                    ForEach(RaceSky.allCases,id:\.self) { sky in
                        Button {
                            options.value.weather = sky
                            weather.refresh()
                        } label: {
                            Text(sky.title).frame(maxWidth:.infinity).lineLimit(1).minimumScaleFactor(0.8)
                                .padding(.vertical,5).background(options.value.weather == sky ? Racing.accent : Color.primary.opacity(0.06),
                                    in:RoundedRectangle(cornerRadius:5))
                                .foregroundStyle(options.value.weather == sky ? Racing.ink : .primary)
                        }.buttonStyle(.plain)
                    }
                }
                if options.value.weather == .live {
                    HStack {
                        TextField(L("Nhập thành phố","Enter city"),text:city.projectedValue).textFieldStyle(.roundedBorder)
                            .onAppear { city.wrappedValue = options.value.city }
                        Button(L("Áp dụng","Apply")) {
                            options.value.city = String(city.wrappedValue.trimmingCharacters(in:.whitespacesAndNewlines).prefix(80))
                            weather.refresh(force:true)
                        }
                    }
                    Text(L("Gửi tên thành phố và tọa độ thành phố đến Open-Meteo. Không dùng GPS.", "Sends the city name and city coordinates to Open-Meteo. No GPS."))
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Text(weather.status).font(.caption)
                        Spacer()
                        Link("Weather by Open-Meteo",destination:URL(string:"https://open-meteo.com/")!)
                    }
                }
            }
        }
    }
}

struct RaceShowcase: View {
    let scene: RaceDemo.Scene
    private var start = State(initialValue:Date())
    var sampleCall: RaceCall? = nil
    var sampleTitle: String? = nil
    var body: some View {
        VStack(spacing:5) {
            HStack {
                Text("F1  /  DEMO").foregroundStyle(Racing.accent)
                Spacer()
                Text(scene.rawValue.uppercased()).foregroundStyle(Racing.silver)
            }.font(.system(size:10,weight:.black).italic())
            sample.frame(maxWidth:.infinity,maxHeight:.infinity)
        }.foregroundStyle(.white).background(.black).environment(\.colorScheme,.dark)
    }
    @ViewBuilder private var sample: some View {
        switch scene {
        case .telemetry:
            PitTelemetry(stats:.init(cpu:0.72,memUsed:10,memTotal:16,batteryPercent:68,down:7_800_000,up:140_000),demo:true)
        case .lights:
            RacingStartLights(start:start.wrappedValue).scaleEffect(1.9)
        case .wear:
            RaceFrames(duration:4,still:0.66) { t in
                VStack(spacing: 5) {
                HStack {
                    ForEach(FocusTimer.Compound.allCases,id:\.self) { compound in
                        let life = compound.life(remaining:max(0,Double(compound.minutes)*60-t*3600))
                        VStack(spacing:3) {
                            RacingFocusTyre(compound:compound,life:life,side:42)
                            Text("\(compound.rawValue)  \(Int(life*100))%").font(.ui(10,weight:.bold))
                        }.frame(maxWidth:.infinity)
                    }
                }
                FocusSplitBar(life: 1-t, records: [1])
                }
            }
        case .coach: RaceRadioCard(call:PitCoach.advice(.init(cpu:0.92),quota:nil,work:25),detail:"CPU 92%")
        case .broadcast:
            RaceBroadcast(start:start.wrappedValue,duration:4.2,flag:.finish,lights:nil,sectors:[])
                .overlay { Text(L("Build thành công","Build complete")).font(.ui(15,weight:.heavy)) }
        case .career: CareerPanel(demo:true)
        case .gp: GrandPrixBoard(preview:true)
        case .pit:
            HStack {
                PitService(compound:.medium,compact:false)
                VStack(alignment:.leading) { Text("BOX  BOX").bold().italic(); Text("SOFT  →  MEDIUM").font(.caption).foregroundStyle(.yellow) }
            }
        case .engine:
            AlertCard(alert:NotchAlert(kind:.engineOn,title:"ENGINE ON",subtitle:L("Giữ máy thức 15 phút","Stay awake for 15 min"),
                      icon:.symbol("power"),tone:.green,priority:0,duration:3,action:.none),notchHeight:0).frame(height:60)
        case .driver:
            RaceFrames(duration:1.3) { progress in
                HStack(spacing:15) {
                    LapCar().frame(width:125,height:55)
                    VStack(alignment:.leading,spacing:4) {
                        Text("#\(Racing.driver.id)").font(.system(size:28,weight:.black).italic()).foregroundStyle(Racing.accent)
                        Text(Racing.driver.team.uppercased()).font(.ui(13,weight:.heavy))
                    }
                }.modifier(RacingDriverIntroFrame(intro:RacingDriverIntro(rawValue:Racing.driver.id) ?? .launch,
                                                 tint:Racing.accent,progress:progress))
            }
        case .radio: RaceRadioCard(call:sampleCall ?? .low,detail:sampleTitle ?? "ERS  20%")
        case .red: RaceRadioCard(call:.failed,detail:"BUILD  /  EXIT 1")
        case .rain:
            if let circuit = RacingCircuit.season.first {
                GeometryReader { proxy in
                    RaceFrames(duration:4,still:0.6) { t in
                        CircuitTrace(route:circuit.route,projection:circuit.route.projection(in:proxy.size,inset:14),
                                     progress:t,driver:Racing.driver.id,target:nil,lyricGate:nil,nextGate:nil,stop:nil,skyOverride:.rain)
                            .background { TrackSky(override:.rain,running:true) }
                    }
                }
            }
        case .ghost:
            RaceFrames(duration:3.8,still:0.7) { t in
                VStack {
                    HStack { Text("BUILD  /  LAP 07").bold(); Spacer(); Text("PB  01:23.70").foregroundStyle(Racing.silver) }
                    GeometryReader { geo in
                        LapCar().opacity(0.4).frame(width:56,height:21).offset(x:(geo.size.width-56)*t*0.91)
                        LapCar().frame(width:56,height:21).offset(x:(geo.size.width-56)*t,y:23)
                    }.frame(height:46)
                    HStack { RacingSectorStrip(progress:t); Spacer(); Text(t > 0.94 ? "FASTEST LAP" : "Δ  −1.60s").foregroundStyle(.purple).bold() }
                }.font(.ui(13))
            }
        case .strategy:
            VStack(alignment:.leading,spacing:6) {
                RaceRadioCard(call:.quota("Claude 5H",percent:92),detail:"FUEL TARGET")
                RacingMeter(value:0.92,count:25,tint:.orange).frame(height:7)
                Text(L("Codex còn 66%  /  Claude còn 8%","Codex 66% left  /  Claude 8% left")).font(.ui(12,weight:.bold))
            }
        case .shift:
            RaceFrames(duration:3,still:0.5) { t in
                VStack {
                    Text("GEAR  \(min(8,1+Int(t*8)))").font(.system(size:30,weight:.black).italic())
                    GearShift().id(Int(t*8))
                }
            }
        }
    }
}

private struct RadioSamples: View {
    @ObservedObject private var demo = RaceDemo.shared
    private var expanded = State(initialValue:false)
    var body: some View {
        let items: [(String, RaceCall)] = [
            ("ERS 20%",.low), ("ERS +",.charging), (L("Nhiệt độ","Temperatures"),.heat),
            ("Build OK",.success), ("Build Error",.failed), ("Claude 5H",.quota("Claude 5H",percent:90)),
            ("Codex 7D",.quota("Codex 7D",percent:nil)), ("Focus",.finish), (L("Họp đội","Team briefing"),.briefing(5))
        ]
        SBlock {
            DisclosureGroup(L("Thử 9 câu Team Radio","Try 9 Team Radio calls"), isExpanded:expanded.projectedValue) {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:3)) {
                    ForEach(items.indices,id:\.self) { index in
                        Button { demo.play(.radio,radio:items[index]) } label: {
                            Label(items[index].0,systemImage:"waveform").frame(maxWidth:.infinity)
                        }.controlSize(.small)
                    }
                }.padding(.top,6)
            }
        }
    }
}
