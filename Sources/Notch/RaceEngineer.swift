import SwiftUI
import AVFoundation
import Combine

/// Công tắc chỉ dùng cho giao diện F1. Giọng đọc và âm thanh mặc định tắt.
@MainActor
final class RaceOptions: ObservableObject {
    static let shared = RaceOptions()
    @Published var extraEffects = UserDefaults.standard.bool(forKey: "f1.extraEffects") {
        didSet {
            UserDefaults.standard.set(extraEffects, forKey: "f1.extraEffects")
            CircuitWeather.shared.refresh()
        }
    }
    var minimal: Bool { !extraEffects }
    @Published var dynamicWeather = UserDefaults.standard.bool(forKey: "f1.dynamicWeather") {
        didSet {
            UserDefaults.standard.set(dynamicWeather, forKey: "f1.dynamicWeather")
            CircuitWeather.shared.refresh()
        }
    }
    struct Values: Codable {
        var radio = true, voice = false, sound = false, pit = true
        var transitions = true, pet = true, ghost = true, strategy = true, weekend = true
        var goal = 90
        var weather = RaceSky.local
        var city = ""
    }
    @Published var value: Values {
        didSet {
            if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: "f1.options") }
            if !value.voice || !value.radio { RaceEngineer.shared.stopSpeech() }
            if !value.strategy && oldValue.strategy {
                RaceStrategy.shared.clear("Codex")
                RaceStrategy.shared.clear("Claude")
            }
        }
    }
    private init() {
        value = UserDefaults.standard.data(forKey: "f1.options").flatMap { try? JSONDecoder().decode(Values.self, from: $0) } ?? Values()
    }
    static var active: Values { shared.value }
    static var motion: Bool {
        !shared.minimal && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }
}

struct RaceCall {
    let line: String
    var flag: RaceControlFlag = .finish
    static func quota(_ label: String, percent: Int?) -> Self {
        guard let percent else { return Self(line: L("Cờ xanh! \(label) đã hồi. Đẩy tốc độ!", "Green flag! \(label) reset. Push now!")) }
        return Self(line: L("\(label) đã dùng \(percent)%. Giảm nhịp đến lần đặt lại.", "\(label) at \(percent)%. Lift and coast, save fuel."), flag: .caution)
    }
    static func briefing(_ minutes: Int) -> Self {
        Self(line: L("Về pit. Còn \(minutes) phút đến họp đội.", "Box this lap. Team briefing in \(minutes) min."))
    }
    static var charging: Self { Self(line: L("Vào pit. Đang sạc pin.", "In the box. ERS charging, hold position.")) }
    static var heat: Self { Self(line: L("Máy nóng! Giảm tải để hạ nhiệt.", "Temps are high. Lift and coast. Cool-down lap."), flag: .caution) }
    static var low: Self { Self(line: L("Box, box! Pin yếu, vào pit sạc ngay.", "Box, box! Battery low. Recharge this lap."), flag: .caution) }
    static var pit: Self { Self(line: L("Box, box! Bật giới hạn tốc độ. Đổi lốp!", "Box, box! Pit limiter on. Stand by for tyres.")) }
    static var finish: Self { Self(line: L("Cờ ca rô! Đã xong phiên tập trung.", "Chequered flag! Beautiful stint. Bring it home.")) }
    static var fastest: Self { Self(line: L("Vòng tím! Kỷ lục cá nhân mới.", "Purple on the board! New personal best.")) }
    static var failed: Self { Self(line: L("Cờ đỏ! Dừng xe, kiểm tra nhật ký lỗi.", "Red flag! Stop the car. Check the logs."), flag: .stopped) }
    static var success: Self { Self(line: L("Cờ ca rô! Tác vụ hoàn tất.", "Chequered flag! Clean lap. Nice work.")) }
    static func forAlert(_ alert: NotchAlert) -> Self? {
        if let call = alert.radio { return call }
        switch alert.kind {
        case .lowBattery: return .low
        case .batteryFull: return Self(line: L("ERS sẵn sàng. Có thể rời pit.", "ERS ready. Clear to leave the box."))
        case .focusEnded:
            if alert.podium { return Self(line: L("Lên bục! Đã đạt mục tiêu tập trung hôm nay.", "Podium! Daily focus goal reached.")) }
            if alert.strategyComplete { return .finish }
            if alert.pitTyre != nil { return .pit }
            if alert.buttonAction == .startFocusBreak { return .finish }
            if alert.nextStint { return Self(line: L("Đường trống. Lốp mới, đẩy tốc độ!", "Clear track. Fresh rubber. Push now!")) }
            return Self(line: L("Cờ xanh! Sẵn sàng cho phiên tiếp theo.", "Green flag! Ready for the next stint."))
        case .push where alert.liveEnded:
            if alert.tone == .red { return .failed }
            return alert.tone == .green ? .success : nil
        default: return nil
        }
    }
}

@MainActor
final class RaceEngineer {
    static let shared = RaceEngineer()
    private var speech: AVSpeechSynthesizer?
    private var meeting: Timer?
    private var spokenMeeting: Date?
    private var tokens = Set<AnyCancellable>()
    private var hot = false
    private var lastHeat = Date.distantPast
    private var lastSpoken: UUID?
    private var squelch: AVAudioPlayer?
    static var on: Bool { Theme.isF1 && RaceOptions.active.radio }

    func listen(calendar: CalendarStore) {
        calendar.$upcomingCalls.sink { [weak self] calls in self?.scheduleBriefing(calls) }.store(in: &tokens)
        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] _ in
                guard let self else { return }
                let state = ProcessInfo.processInfo.thermalState
                let high = state == .serious || state == .critical
                defer { self.hot = high }
                guard high, !self.hot, Self.on, Date().timeIntervalSince(self.lastHeat) > 600 else { return }
                self.lastHeat = Date()
                self.send(.heat, title: L("Nhiệt độ máy cao", "High Mac temperature"), id: "heat")
            }.store(in: &tokens)
        SettingsStore.shared.$theme.dropFirst().sink { [weak self] theme in
            if theme != .f1 {
                self?.stopSpeech()
                RaceDemo.shared.stop()
            }
        }.store(in: &tokens)
    }

    private func scheduleBriefing(_ calls: [CalendarStore.Item]) {
        meeting?.invalidate()
        guard let next = calls.filter({ !$0.allDay && $0.meeting != nil && $0.start > Date() && $0.start != spokenMeeting })
            .min(by: { $0.start < $1.start }) else { return }
        let timer = Timer(fire: max(Date(), next.start.addingTimeInterval(-300)), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.spokenMeeting = next.start
                let seconds = next.start.timeIntervalSinceNow
                if Self.on && SettingsStore.shared.showCalendar && seconds > 0 {
                    self.send(.briefing(Int(ceil(seconds / 60))), title: next.title, id: "meeting", action: .openNotch,
                              expires: next.start)
                }
                self.scheduleBriefing(calls.filter { $0.start > next.start })
            }
        }
        meeting = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func send(_ call: RaceCall, title: String, id: String, action: NotchAlert.Action = .none, expires: Date? = nil) {
        guard Self.on else { return }
        var alert = NotchAlert(kind: .push, title: title, subtitle: call.line, icon: .symbol("radio.fill"),
                               tone: call.flag == .finish ? .green : .yellow, priority: 0, duration: 5,
                               action: action, pushID: "f1.radio." + id)
        alert.radio = call
        alert.radioExpiry = expires ?? Date().addingTimeInterval(50)
        AlertCenter.shared.post(alert)
    }

    func stopSpeech() {
        if speech?.isSpeaking == true { speech?.stopSpeaking(at: .immediate) }
    }

    func play(_ alert: NotchAlert) {
        guard Self.on, lastSpoken != alert.id, let call = alert.radio else { return }
        lastSpoken = alert.id
        let options = RaceOptions.active
        if options.sound {
            if squelch == nil { squelch = Self.makeClick() }
            squelch?.currentTime = 0
            squelch?.play()
        }
        if options.voice {
            stopSpeech()
            let text = AVSpeechUtterance(string: call.line)
            text.voice = AVSpeechSynthesisVoice(language: Lang.isVietnamese ? "vi-VN" : "en-GB")
            text.rate = 0.51
            text.preUtteranceDelay = options.sound ? 0.13 : 0
            if speech == nil { speech = AVSpeechSynthesizer() }
            speech?.speak(text)
        }
    }

    // Tín hiệu mở bộ đàm ngắn, tạo trên máy.
    private static func makeClick() -> AVAudioPlayer? {
        var wav = Data("RIFF".utf8)
        func word(_ x: Int, _ bytes: Int = 4) {
            for i in 0..<bytes { wav.append(UInt8(truncatingIfNeeded: x >> (8*i))) }
        }
        word(36 + 960); wav.append(Data("WAVEfmt ".utf8)); word(16)
        word(1,2); word(1,2); word(8000); word(8000); word(1,2); word(8,2)
        wav.append(Data("data".utf8)); word(960)
        for i in 0..<960 {
            let t = Double(i) / 960
            let sample = i < 400 ? Double.random(in: -13...13) : 20 * sin(Double(i) * 0.88)
            wav.append(UInt8(128 + sample * sin(.pi*t)))
        }
        return try? AVAudioPlayer(data: wav)
    }
}

struct RaceRadioCard: View {
    let call: RaceCall
    let detail: String
    var tyre: FocusTimer.Compound?
    var body: some View {
        HStack(spacing: 10) {
            if let tyre, RaceOptions.active.pit {
                PitService(compound: tyre).frame(width: 108, height: 58)
            } else {
                VStack(spacing: 5) {
                    PitIcon(kind: .radio, side: 20)
                    RaceControlGlyph(flag: call.flag, side: 15)
                }.frame(width: 32)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("TEAM RADIO").font(.system(size: 9, weight: .black).italic()).foregroundStyle(Racing.accent)
                    RaceWave().frame(width: 34, height: 11)
                    Text(detail).font(.ui(10, weight: .semibold)).foregroundStyle(Racing.silver).lineLimit(1)
                        .truncationMode(.middle).minimumScaleFactor(0.85)
                }
                Text(call.line).font(.ui(12, weight: .bold)).foregroundStyle(.white).lineLimit(2)
                    .minimumScaleFactor(0.88).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct RaceWave: View {
    var body: some View {
        RaceFrames(duration: 2.1) { t in
            Canvas { ctx, size in
                for i in 0..<11 {
                    let amp = abs(sin(Double(i)*3.7 + t*25)) * 0.8 + 0.2
                    let h = amp * size.height
                    ctx.fill(Path(roundedRect: CGRect(x: CGFloat(i)*size.width/11, y: (size.height-h)/2,
                                                    width: 1.8, height: h), cornerRadius: 1), with: .color(Racing.accent))
                }
            }
        }
    }
}
