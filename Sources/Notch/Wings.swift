import SwiftUI

/// Nội dung một bên cánh notch lúc thu gọn, đã quyết theo Cài đặt + trạng thái hiện tại.
enum WingContent: Equatable {
    case driverNumber, artwork, equalizer, racingCountdown, racingMiniCar, battery, clock, coffee, claudeUsage, chirp
    case meeting(start: Date, end: Date, video: Bool)
    case meetingRadio(start: Date), meetingProvider(String)
    case focusTimer(FocusTimer.Session)
    case racingFocus(FocusTimer.Session, FocusTimer.Compound?, RacingFocusWing.Part)
    /// Live Activity: icon trong vòng tiến độ / chữ ngắn / cả hai gói vào một bên.
    case liveIcon, liveValue, liveBoth

    func width(height: CGFloat) -> CGFloat {
        switch self {
        case .artwork, .equalizer: return height
        case .racingCountdown: return max(height, 62)
        case .driverNumber, .racingMiniCar: return max(height, 52)
        case .clock: return 46
        case .claudeUsage: return 52
        case .chirp: return 64
        case .coffee: return 26
        case .battery: return 58
        case .meeting: return 64
        case .meetingRadio, .meetingProvider: return 64
        case .focusTimer: return 58
        case .racingFocus: return max(height, 68)
        case .liveIcon: return height
        case .liveValue: return 56
        case .liveBoth: return 76
        }
    }
}

/// Hai cánh lúc thu gọn, cân qua camera khi hiển thị một cặp thông tin.
struct WingLayout: Equatable {
    var left: WingContent?
    var right: WingContent?
    var leftWidth: CGFloat
    var rightWidth: CGFloat
    /// Nửa tổng bề rộng hai cánh (shapeSize nhân đôi); 0 = không có cánh.
    var width: CGFloat { (leftWidth + rightWidth) / 2 }
    /// Lệch tâm khi hai bên khác nhau: dời khung sang phải để mép notch vẫn khớp camera.
    var skew: CGFloat { (rightWidth - leftWidth) / 2 }
    var balancesF1Music: Bool {
        Theme.isF1 && (left == .artwork || left == .driverNumber) && (right == .racingMiniCar || right == .racingCountdown || right == .equalizer)
    }
    var balancesMeetingRadio: Bool {
        guard case .meetingRadio? = right else { return false }
        if case .meetingProvider? = left { return true }
        return left == .artwork
    }
    var balancesF1Focus: Bool {
        if case .racingFocus(_, _, .tyre)? = left, case .racingFocus(_, _, .clock)? = right { return true }
        return false
    }
    static let none = WingLayout(left: nil, right: nil, leftWidth: 0, rightWidth: 0)

    /// Chỉ hiện cuộc họp bắt đầu trong vòng 2 giờ tới (hoặc đang diễn ra).
    static let meetingWindow: TimeInterval = 2 * 3600

    @MainActor
    static func resolve(settings: SettingsStore, track: Track?, calendar: CalendarStore,
                        battery: Int?, height: CGFloat) -> WingLayout {
        let hasTrack = track != nil
        let musicIndicator: WingContent = if Theme.isF1, let track, track.duration.isFinite, track.duration > 0 {
            .racingCountdown
        } else {
            .equalizer
        }
        func content(_ item: SettingsStore.WingItem, auto: WingContent) -> WingContent? {
            switch item {
            case .auto: return hasTrack ? auto : nil
            case .artwork: return hasTrack ? .artwork : nil
            case .equalizer: return hasTrack ? musicIndicator : nil
            case .battery: return battery == nil ? nil : .battery
            case .clock: return .clock
            case .claude: return ClaudeUsage.shared.hasData ? .claudeUsage : nil
            case .chirp: return ChirpClient.shared.hasToken && ChirpClient.shared.summary != nil ? .chirp : nil
            case .none: return nil
            case .meeting:
                guard calendar.weekOffset == 0 else { return nil }
                let now = Date()
                guard let e = calendar.windowEvents.first(where: {
                    !$0.allDay && $0.end > now && $0.start.timeIntervalSince(now) <= meetingWindow
                }) else { return nil }
                return .meeting(start: e.start, end: e.end, video: e.meeting != nil)
            }
        }
        let rightAuto: WingContent = Theme.isF1 ? .racingMiniCar : musicIndicator
        var left = content(settings.leftWing, auto: .artwork)
        var right = content(settings.rightWing, auto: rightAuto)
        // Đang giữ máy thức: ly cà phê nhỏ ở bên còn trống (hết chỗ thì thay bên phải).
        if KeepAwake.shared.active {
            if left == nil { left = .coffee } else { right = .coffee }
        }
        let focus = FocusTimer.shared
        let session = focus.session
        if let session {
            if left == nil, right != nil { left = .focusTimer(session) } else { right = .focusTimer(session) }
        }
        if Theme.isF1, settings.showCalendar, settings.rightWing == .auto || settings.rightWing == .meeting,
           let call = calendar.meetingRadio {
            right = .meetingRadio(start: call.start)
        }
        // Live Activity (roost live): bên trái trống thì chia đôi kiểu Dynamic Island, không thì gói vào bên phải.
        // Không có chữ (không step, tiến độ, giờ): chỉ icon, cánh hẹp lại cho khỏi lệch.
        let live = LiveActivityCenter.shared
        let hasLive = AlertSettings.shared.live && live.primary != nil
        if hasLive {
            if live.primaryHasText {
                if left == nil { left = .liveIcon; right = .liveValue } else { right = .liveBoth }
            } else {
                if left == nil { left = .liveIcon } else { right = .liveIcon }
            }
        }
        if case .meetingRadio? = right, settings.leftWing == .auto, left == nil,
           let provider = calendar.meetingRadio?.meeting?.provider {
            left = .meetingProvider(provider)
        }
        if Theme.isF1, let session, focus.compound != nil || session.phase == .rest, !hasLive {
            if case .meetingRadio? = right {
                // Giữ radio cuộc họp sắp bắt đầu ở cánh phải.
            } else {
                left = .racingFocus(session, focus.compound, .tyre)
                right = .racingFocus(session, focus.compound, .clock)
            }
        }
        // Các hoạt động, lịch và tuỳ chỉnh cánh luôn ưu tiên hơn xe đang đỗ.
        if Theme.isF1, !hasTrack, left == nil, right == nil,
           settings.leftWing == .auto, settings.rightWing == .auto {
            left = .driverNumber
            right = .racingMiniCar
        }
        var layout = WingLayout(left: left, right: right,
                                leftWidth: left?.width(height: height) ?? 0, rightWidth: right?.width(height: height) ?? 0)
        if layout.balancesF1Music || layout.balancesMeetingRadio {
            let width = max(layout.leftWidth, layout.rightWidth)
            layout.leftWidth = width
            layout.rightWidth = width
        }
        return layout
    }
}

/// Chỉ sáng khi đổi bài hoặc kết thúc tác vụ.
struct RacingLights: View {
    var success: Bool? = nil
    var phase: Double = 0

    var body: some View {
        HStack(spacing: 0) {
            strip.scaleEffect(x: -1, y: 1)
            Spacer(minLength: 0)
            strip
        }
        .padding(.horizontal, 9).padding(.top, 2)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var strip: some View {
        HStack(spacing: 1.5) {
            ForEach(0..<9, id: \.self) { i in
                let base = i < 4 ? Racing.accent : i < 7 ? Racing.red : Color.cyan
                let color = success.map { $0 ? Color.green : Racing.red } ?? base
                Capsule().fill(color).frame(width: 2.5, height: 2.5)
                    .opacity(success != false ? ease(phase, Double(i)/16, Double(i)/16+0.12) : 1)
            }
        }.opacity(1-ease(phase, 0.72, 1))
    }
}

/// Vẽ hai cánh theo kích thước mà WingLayout đã tính.
struct CollapsedWings: View {
    @ObservedObject private var racing = RaceOptions.shared
    @ObservedObject var media: NowPlaying
    @ObservedObject var system = SystemMonitor.shared
    private var shift = State(initialValue: 0)
    let layout: WingLayout
    let height: CGFloat
    let ns: Namespace.ID

    var body: some View {
        HStack(spacing: 0) {
            // Mỗi món giữ bề rộng riêng, bám mép ngoài khi bên kia rộng hơn (không trôi vào giữa khe).
            side(layout.left).frame(width: layout.leftWidth, height: height)
            Spacer(minLength: 0)
            side(layout.right).frame(width: layout.rightWidth, height: height)
        }
        .overlay(alignment: .top) {
            if layout.balancesF1Music && shift.wrappedValue > 0 && racing.value.transitions {
                RaceFrames(duration: 0.24, allowMinimal: true) { t in
                    RacingLights(phase: t)
                }.id(shift.wrappedValue)
            }
        }
        .onChange(of: media.track) { old, new in
            guard layout.balancesF1Music, let old, let new, !new.isSameRecording(as: old) else { return }
            shift.wrappedValue += 1
        }
    }

    @ViewBuilder private func side(_ content: WingContent?) -> some View {
        switch content {
        case .driverNumber?:
            DriverPlate(height: height)
        case .artwork?:
            Group {
                if Theme.isF1 && media.artwork == nil {
                    DriverPlate(height: height)
                } else if Theme.isCassette {
                    MiniTape(band: CassettePalette.band, name: "")
                        .frame(width: height - 8, height: (height - 8) * 0.66)
                } else if Theme.isVanGogh {
                    // Bản sơn dầu nếu đã vẽ xong, viền vàng như khung tranh nhỏ.
                    Artwork(image: media.artwork.map { OilPaint.cached($0) ?? $0 }, corner: 5)
                        .frame(width: height - 13, height: height - 13)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(VG.yellow, lineWidth: 1.6))
                        .matchedGeometryEffect(id: "artwork", in: ns)
                } else {
                    Artwork(image: media.artwork, corner: Theme.isF1 ? 3 : 6)
                        .overlay(alignment: .bottom) {
                            if Theme.isF1 && !racing.minimal { Rectangle().fill(Racing.accent).frame(height: 2) }
                        }
                        .frame(width: height - 12, height: height - 12)
                        .matchedGeometryEffect(id: "artwork", in: ns)
                }
            }
        case .equalizer?:
            Group {
                if Theme.isCassette {
                    HStack(spacing: 3) {
                        MiniReel(spinning: media.isPlaying).frame(width: 13, height: 13)
                        MiniReel(spinning: media.isPlaying).frame(width: 13, height: 13)
                    }
                } else if media.isPlaying {
                    EqualizerBars(active: true, color: Theme.isF1 ? Racing.accent : Theme.isVanGogh ? VG.yellow : media.accent)
                        .frame(width: height, height: height)
                } else {
                    // Tạm dừng: nốt nhạc đứng yên thay cho sóng.
                    RacingSymbol(symbol: "music.note", side: 14)
                        .font(.ui(9, weight: .semibold))
                        .foregroundStyle((Theme.isF1 ? Racing.accent : Theme.isVanGogh ? VG.yellow : media.accent).opacity(0.85))
                }
            }
            .transition(.opacity)
        case .racingCountdown?:
            if let track = media.track {
                RacingCountdownWing(track: track)
                    .padding(.horizontal, 4)
            }
        case .racingMiniCar?:
            RacingMiniCarFace(playing: media.isPlaying, minimal: racing.minimal)
                .padding(.horizontal, 4)
        case .clock?:
            // Cập nhật mỗi phút, không có timer theo giây.
            TimelineView(.everyMinute) { ctx in
                Text(Self.clock.string(from: ctx.date))
                    .font(.ui(12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.isF1 ? Racing.accent : Theme.isVanGogh ? VG.cream : .white.opacity(0.85))
            }
        case .battery?:
            if let percent = system.batteryPercent {
                let color: Color = system.batteryCharging ? Color(red: 0.30, green: 0.85, blue: 0.40)
                    : percent <= 20 ? Color(red: 1, green: 0.35, blue: 0.3) : Theme.isVanGogh ? VG.cream : .white.opacity(0.85)
                HStack(spacing: 4) {
                    Text("\(percent)%")
                        .font(.ui(11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(color)
                    if Theme.isF1 {
                        RacingMeter(value: Double(percent) / 100, count: 5,
                                    tint: system.batteryCharging || percent <= 20 ? color : Racing.accent)
                            .frame(width: 16, height: 8)
                    } else {
                        MiniBattery(level: Double(percent) / 100, color: color)
                    }
                }
            }
        case let .meeting(start, end, video)?:
            TimelineView(.everyMinute) { ctx in
                HStack(spacing: 4) {
                    RacingSymbol(symbol: video ? "video.fill" : "calendar", side: 13)
                        .font(.system(size: 9, weight: .semibold))
                    Text(Self.meetingText(start: start, end: end, now: ctx.date))
                        .font(.ui(11, weight: .semibold).monospacedDigit())
                        .lineLimit(1)
                }
                .foregroundStyle(Theme.isVanGogh ? VG.yellow : Color(red: 0.45, green: 0.75, blue: 1))
            }
        case let .meetingRadio(start)?:
            HStack(spacing: 3) {
                PitIcon(kind: .radio, side: 13)
                RacingMeetingCountdown(start: start, compact: true)
            }
        case let .meetingProvider(provider)?:
            Text(provider)
                .font(.ui(10, weight: .bold))
                .foregroundStyle(Racing.silver)
                .lineLimit(1)
        case .claudeUsage?:
            ClaudeUsageWing()
        case .chirp?:
            ChirpWing()
        case let .focusTimer(session)?:
            FocusTimerWing(session: session)
        case let .racingFocus(session, compound, part)?:
            RacingFocusWing(session: session, compound: compound, part: part)
        case .liveIcon?:
            LiveWing(part: .icon, height: height)
        case .liveValue?:
            LiveWing(part: .value, height: height)
        case .liveBoth?:
            LiveWing(part: .both, height: height)
        case .coffee?:
            RacingSymbol(symbol: "cup.and.saucer.fill", side: 14)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(KeepAwakeButton.activeColor)
        case nil:
            Color.clear
        }
    }

    private static let clock: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    /// "12p" khi còn dưới 1 giờ, "9:30" khi xa hơn, "Bây giờ" khi đã bắt đầu.
    static func meetingText(start: Date, end: Date, now: Date) -> String {
        if now >= start { return L("Bây giờ", "Now") }
        let minutes = Int(ceil(start.timeIntervalSince(now) / 60))
        if minutes < 60 { return L("\(minutes)p", "\(minutes)m") }
        return clock.string(from: start)
    }
}

/// Biểu tượng pin nhỏ cho cánh notch.
private struct MiniBattery: View {
    let level: Double
    let color: Color

    var body: some View {
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2.5)
                    .stroke(.white.opacity(0.45), lineWidth: 1)
                    .frame(width: 18, height: 9)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(color)
                    .frame(width: max(1.5, 15 * level), height: 6)
                    .padding(.leading, 1.5)
            }
            RoundedRectangle(cornerRadius: 0.5)
                .fill(.white.opacity(0.45))
                .frame(width: 1.5, height: 3)
        }
    }
}
