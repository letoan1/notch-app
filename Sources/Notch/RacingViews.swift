import SwiftUI

/// Vạch đích và đường kẻ màu đội ở mép dưới mọi bảng mở rộng.
struct RacingSurface: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var opened = State(initialValue: false)
    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [.black, Color(red: 0.056, green: 0.062, blue: 0.081)],
                           startPoint: .top, endPoint: .bottom)
            HStack(spacing: 0) {
                LinearGradient(colors: [Racing.accent, Racing.accent.opacity(0.15)],
                               startPoint: .leading, endPoint: .trailing).frame(height: 2)
                RacingChecks().frame(width: 46, height: 6)
            }
            .scaleEffect(x: opened.wrappedValue ? 1 : 0.1, y: 1)
            .padding(.horizontal, 27).padding(.bottom, 3)
            .onAppear {
                let still = reduce || ProcessInfo.processInfo.isLowPowerModeEnabled
                withAnimation(still ? nil : .easeOut(duration: 0.36)) { opened.wrappedValue = true }
            }
        }.allowsHitTesting(false)
    }
}

struct RacingChecks: View {
    var body: some View {
        Canvas { ctx, size in
            let side = size.height / 2
            guard side > 0 else { return }
            for i in 0..<Int(size.width / side) {
                let rect = CGRect(x: CGFloat(i) * side, y: i.isMultiple(of: 2) ? 0 : side, width: side, height: side)
                ctx.fill(Path(rect), with: .color(.white.opacity(0.72)))
            }
        }.accessibilityHidden(true)
    }
}

/// Dải đèn tua máy: đọc từ trái sang phải hoặc từ dưới lên theo giá trị thật.
struct RacingMeter: View {
    let value: Double
    var vertical = false
    var count = 18
    var tint: Color? = nil

    var body: some View {
        let team = Racing.accent
        Canvas { ctx, size in
            let pitch = (vertical ? size.height : size.width) / CGFloat(count)
            let gap = min(1.5, pitch * 0.24)
            for i in 0..<count {
                let offset = CGFloat(i) * pitch
                let rect = vertical
                    ? CGRect(x: 0, y: size.height - offset - pitch, width: size.width, height: pitch - gap)
                    : CGRect(x: offset, y: 0, width: pitch - gap, height: size.height)
                let level = Double(i) / Double(count)
                let color = tint ?? (level >= 0.85 ? Racing.red : level >= 0.68 ? .yellow : team)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 0.8),
                         with: .color(level < value ? color : .white.opacity(0.15)))
            }
        }.accessibilityHidden(true)
    }
}

struct RacingLabel: View {
    let text: String
    var color: Color = Racing.accent
    var body: some View {
        HStack(spacing: 5) {
            Rectangle().fill(color).frame(width: 3, height: 11)
            Text(text.uppercased()).font(.system(size: 10, weight: .heavy).italic())
                .tracking(0.5).foregroundStyle(.white).lineLimit(1)
        }
    }
}

/// Làm dịu chi tiết trong ảnh xe để đọc lời bài hát.
struct RacingLyricsBackdrop: View {
    var body: some View {
        RacingCar()
            .overlay {
                LinearGradient(stops: [
                    .init(color: .black.opacity(0.82), location: 0),
                    .init(color: .black.opacity(0.24), location: 0.36),
                    .init(color: .black.opacity(0.42), location: 0.53),
                    .init(color: .black.opacity(0.91), location: 0.92)
                ], startPoint: .top, endPoint: .bottom)
                Color.black.opacity(0.45)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct RacingIdle: View {
    var body: some View {
        let driver = Racing.driver
        RacingGarage()
            .frame(maxWidth: 340)
            .overlay { RacingSweep(tint: .white).opacity(0.14) }
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 8) {
                    Text("\(driver.id)").font(.system(size: 24, weight: .black).italic())
                        .foregroundStyle(Racing.ink).frame(width: 42, height: 30)
                        .background(Racing.accent, in: RoundedRectangle(cornerRadius: 3))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(driver.team.uppercased()).font(.ui(12, weight: .heavy))
                        Label(L("Chưa phát nhạc", "Nothing playing"), systemImage: "music.note")
                            .font(.system(size: 10, weight: .medium))
                    }.foregroundStyle(.white)
                }.padding(8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 15).padding(.top, 4).padding(.bottom, 14)
            .help(driver.name)
    }
}

/// Cánh thu gọn đếm theo thời gian còn lại, kể cả khi nguồn phát lẻ giây.
struct RacingCountdownWing: View {
    let track: Track

    var body: some View {
        TimelineView(SecondTicks(track: track, countingDown: true)) { tick in
            let position = track.position(at: tick.date)
            RacingCountdownFace(remaining: track.duration - position,
                                progress: position / track.duration, playing: track.isPlaying)
        }
    }
}

struct RacingCountdownFace: View {
    let remaining: TimeInterval
    let progress: Double
    let playing: Bool

    var body: some View {
        let label = Self.timeLabel(remaining)
        let accent = Racing.accent
        let sector = progress >= 2.0 / 3 ? 2 : progress >= 1.0 / 3 ? 1 : 0
        VStack(spacing: 2) {
            HStack(spacing: 3) {
                Text(remaining > 0 ? "−" + label : label)
                    .font(.system(size: 12, weight: .heavy).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                if !playing {
                    Image(systemName: "pause.fill").font(.system(size: 6, weight: .heavy))
                }
            }
            .foregroundStyle(accent)
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { index in
                    PitPlate(rake: 1)
                        .fill(accent.opacity(index == sector ? 1 : index < sector ? 0.65 : 0.32))
                        .frame(width: 10, height: 2)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Còn lại \(label)", "\(label) remaining"))
        .accessibilityValue(playing ? L("Đang phát", "Playing") : L("Tạm dừng", "Paused"))
    }

    static func timeLabel(_ seconds: TimeInterval) -> String {
        let total = Int(exactly: max(0, seconds).rounded(.up)) ?? 0
        if total >= 3_600 {
            return String(format: "%d:%02d:%02d", total / 3_600, total / 60 % 60, total % 60)
        }
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Xe chạy theo vị trí phát. Khi giảm chuyển động hoặc tiết kiệm pin, cập nhật mỗi giây.
struct RacingMiniCarWing: View {
    let track: Track
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var system = SystemMonitor.shared

    var body: some View {
        if reduceMotion || system.lowPower || !track.isPlaying {
            TimelineView(SecondTicks(track: track)) { tick in
                car(at: tick.date)
            }
        } else {
            TimelineView(.animation(minimumInterval: 0.1)) { tick in
                car(at: tick.date)
            }
        }
    }

    private func car(at date: Date) -> some View {
        RacingMiniCarFace(progress: track.position(at: date) / track.duration, playing: track.isPlaying)
    }
}

struct RacingMiniCarFace: View {
    let progress: Double
    let playing: Bool

    private var position: Double { progress.isFinite ? min(max(progress, 0), 1) : 0 }

    var body: some View {
        let accent = Racing.accent
        GeometryReader { geometry in
            let carWidth: CGFloat = min(23, geometry.size.width * 0.48)
            let roadWidth = max(0, geometry.size.width - carWidth)
            ZStack(alignment: .bottomLeading) {
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { sector in
                        let completed = min(max(position * 3 - Double(sector), 0), 1)
                        PitPlate(rake: 1)
                            .fill(accent.opacity(0.27))
                            .overlay(alignment: .leading) {
                                PitPlate(rake: 1).fill(accent)
                                    .scaleEffect(x: completed, y: 1, anchor: .leading)
                            }
                    }
                }
                .frame(width: roadWidth, height: 3)
                .offset(x: carWidth / 2)

                LapCar(braking: !playing)
                    .frame(width: carWidth, height: 10)
                    .offset(x: position * roadWidth, y: -4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .frame(height: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(playing ? L("Đang phát", "Playing") : L("Tạm dừng", "Paused"))
        .accessibilityValue(Text(position, format: .percent.precision(.fractionLength(0))))
    }
}

/// Mỗi chặng bằng một phần ba bài. Mốc và thanh tiến độ dùng chung vị trí khi kéo.
struct RacingSectors: View {
    let track: Track
    let seek: (Double) -> Void
    private struct Scrub {
        let track: Track
        var position: Double
    }
    private var drag = State<Scrub?>(initialValue: nil)

    init(track: Track, seek: @escaping (Double) -> Void) {
        self.track = track
        self.seek = seek
    }

    var body: some View {
        TimelineView(SecondTicks(track: track)) { tick in
            let current = drag.wrappedValue.flatMap { track.isSameRecording(as: $0.track) ? $0.position : nil }
            let position = current ?? track.position(at: tick.date)
            let ratio = position / track.duration
            HStack(alignment: .bottom, spacing: 8) {
                Text(ProgressRow.format(position))
                GeometryReader { geo in
                    let carWidth = min(38, geo.size.width / 4)
                    let inset = carWidth / 2
                    let span = max(1, geo.size.width - carWidth)
                    ZStack(alignment: .bottomLeading) {
                        HStack(spacing: 2) {
                            ForEach(0..<3, id: \.self) { i in
                                let done = 3 * ratio - Double(i)
                                let color: Color = done >= 1 ? .green : Racing.accent
                                VStack(spacing: 2) {
                                    ZStack(alignment: .leading) {
                                        PitPlate(rake: 2).fill(.white.opacity(0.27))
                                        PitPlate(rake: 2).fill(color)
                                            .scaleEffect(x: min(1, max(0, done)), anchor: .leading)
                                    }.frame(height: 4)
                                    Text("S\(i + 1)").font(.system(size: 8, weight: .black).italic())
                                        .foregroundStyle(done >= 1 ? color : done >= 0 ? .white : Racing.silver)
                                }
                            }
                        }.padding(.horizontal, inset)
                        RacingChecks().frame(width: 9, height: 6)
                            .offset(x: min(geo.size.width - 9, inset + span + 1), y: -11)
                        LapCar(braking: !track.isPlaying)
                            .frame(width: carWidth, height: 13)
                            .offset(x: span * CGFloat(ratio), y: -15)
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged {
                            let original = drag.wrappedValue?.track ?? track
                            guard track.isSameRecording(as: original) else { return }
                            drag.wrappedValue = Scrub(track: original, position: time($0.location.x, inset: inset, span: span))
                        }
                        .onEnded {
                            defer { drag.wrappedValue = nil }
                            guard let drag = drag.wrappedValue, track.isSameRecording(as: drag.track) else { return }
                            seek(time($0.location.x, inset: inset, span: span))
                        })
                    .help(L("Kéo xe để tua bài hát", "Drag the car to seek"))
                    .accessibilityLabel(L("Tiến độ bài hát", "Track progress"))
                    .accessibilityValue(Text(ratio, format: .percent.precision(.fractionLength(0))))
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: seek(min(track.duration, position + 5))
                        case .decrement: seek(max(0, position - 5))
                        @unknown default: break
                        }
                    }
                }.frame(height: 29)
                Text(ProgressRow.format(track.duration))
            }
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white)
        }
    }

    private func time(_ x: CGFloat, inset: CGFloat, span: CGFloat) -> Double {
        min(1, max(0, (x - inset) / span)) * track.duration
    }
}

struct PitBox: View {
    static let compactWidth: CGFloat = 142
    let targeted: Bool
    let wide: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        let layout = wide ? AnyLayout(HStackLayout(spacing: 20))
            : AnyLayout(VStackLayout(spacing: 6))
        layout {
            PitLaneEntrance(targeted: targeted, large: wide, tint: tint)
            VStack(alignment: wide ? .leading : .center, spacing: 3) {
                Text("PIT LANE")
                    .font(.ui(wide ? 20 : 12, weight: .heavy))
                    .tracking(wide ? 1.8 : 1)
                    .foregroundStyle(.white)
                Text(targeted ? L("Thả tệp vào khay", "Drop files to store them")
                              : L("Kéo tệp vào đây", "Drag files here"))
                    .font(.system(size: wide ? 12 : 10, weight: .medium))
                    .foregroundStyle(targeted ? tint : Racing.silver)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            shape.fill(Racing.graphite)
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [Color.clear, tint.opacity(targeted ? 0.1 : 0.03)],
                                   startPoint: .top, endPoint: .bottom)
                    .clipShape(shape)
                }
        }
        .overlay(shape.strokeBorder(targeted ? tint.opacity(0.9) : .white.opacity(0.13),
                                    lineWidth: targeted ? 1.5 : 1))
        .contentShape(shape)
        .animation(.easeInOut(duration: 0.2), value: targeted)
    }

    private var tint: Color { targeted ? Color(red: 0.40, green: 0.94, blue: 0.55) : Racing.accent }
}

struct DriverNumberButton: View {
    @ObservedObject var settings: SettingsStore
    let select: (RacingEntry) -> Void
    private let anchor = State(initialValue: MenuAnchor())

    var body: some View {
        Button {
            RoostMenu.shared.show(key: "f1.driver", anchor: anchor.wrappedValue.screenFrame) { close, resized in
                RacingDriverPicker(current: Racing.entry(settings.racingNumber)) { driver in
                    select(driver)
                    close()
                }
                .padding(RoostMenuView.margin)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { resized($0) }
            }
        } label: {
            Text("\(settings.racingNumber)")
                .font(.system(size: 15, weight: .black).italic())
                .foregroundStyle(Racing.accent)
                .frame(width: 25, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(MenuAnchorReader(anchor: anchor.wrappedValue))
        .help(Racing.driver.name + " · " + Racing.driver.team + " · " + L("Đổi tay đua", "Switch driver"))
        .accessibilityLabel(L("Đổi tay đua", "Switch driver"))
    }
}

struct RacingDriverPicker: View {
    private static let teams = Dictionary(grouping: RacingEntry.grid, by: \.team)
        .values.sorted { $0[0].team < $1[0].team }

    let current: RacingEntry
    let select: (RacingEntry) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var team: State<String>
    private var hoveredTeam = State<String?>(initialValue: nil)
    private var hoveredDriver = State<Int?>(initialValue: nil)

    init(current: RacingEntry, select: @escaping (RacingEntry) -> Void) {
        self.current = current
        self.select = select
        team = State(initialValue: current.team)
    }

    var body: some View {
        let teamName = team.wrappedValue
        let drivers = Self.teams.first { $0[0].team == teamName } ?? [current]
        let shape = RoundedRectangle(cornerRadius: 10)
        HStack(alignment: .top, spacing: 9) {
            VStack(spacing: 0) {
                ForEach(Self.teams.map { $0[0] }) { entry in teamRow(entry) }
            }
            .frame(width: 129)

            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(teamName)
                        .font(.system(size: 12, weight: .heavy).italic())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.top, 3)
                    ForEach(drivers) { driver in driverCard(driver) }
                }
                .id(teamName)
                .transition(.opacity)
            }
            .frame(width: 156, height: CGFloat(Self.teams.count) * 21, alignment: .topLeading)
        }
        .padding(8)
        .fixedSize()
        .background(shape.fill(Racing.graphite))
        .overlay(shape.strokeBorder(.white.opacity(0.16)))
        .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
        .environment(\.colorScheme, .dark)
    }

    private func teamRow(_ entry: RacingEntry) -> some View {
        let active = team.wrappedValue == entry.team
        let tint = entry.tint
        return Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) { team.wrappedValue = entry.team }
        } label: {
            HStack(spacing: 6) {
                PitPlate(rake: 2).fill(tint).frame(width: 7, height: 10)
                Text(entry.team)
                    .font(.system(size: 11, weight: active ? .semibold : .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if active {
                    Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold))
                        .foregroundStyle(tint)
                }
            }
            .foregroundStyle(.white.opacity(active ? 1 : 0.82))
            .padding(.horizontal, 6)
            .frame(height: 21)
            .background(active ? tint.opacity(0.19) : .white.opacity(hoveredTeam.wrappedValue == entry.team ? 0.09 : 0),
                        in: RoundedRectangle(cornerRadius: 4))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hoveredTeam.wrappedValue = entry.team }
            else if hoveredTeam.wrappedValue == entry.team { hoveredTeam.wrappedValue = nil }
        }
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func driverCard(_ driver: RacingEntry) -> some View {
        let selected = current.id == driver.id
        let tint = driver.tint
        let shape = RoundedRectangle(cornerRadius: 6)
        return Button { select(driver) } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(String(driver.id))
                    .font(.system(size: 23, weight: .black).italic())
                    .foregroundStyle(tint)
                Text(driver.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(9)
            .frame(maxWidth: .infinity, minHeight: 99, alignment: .bottomLeading)
            .background {
                RacingCar(number: driver.id)
                    .overlay {
                        LinearGradient(colors: [.black.opacity(0.92), .black.opacity(0.76), .black.opacity(0.3)],
                                       startPoint: .bottomLeading, endPoint: .topTrailing)
                    }
                    .clipShape(shape)
            }
            .overlay(shape.strokeBorder(selected ? tint : .white.opacity(hoveredDriver.wrappedValue == driver.id ? 0.52 : 0.16)))
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(tint)
                        .padding(7)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hoveredDriver.wrappedValue = driver.id }
            else if hoveredDriver.wrappedValue == driver.id { hoveredDriver.wrappedValue = nil }
        }
        .accessibilityLabel("\(driver.id), \(driver.name)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct RacingDriverAnnouncement: View {
    let driver: RacingEntry
    let startedAt: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var settled = State(initialValue: false)

    var body: some View {
        if reduceMotion || settled.wrappedValue {
            RacingDriverAnnouncementFace(driver: driver, progress: 1)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 40)) { timeline in
                let elapsed = timeline.date.timeIntervalSince(startedAt)
                let progress = min(1, max(0, elapsed / RacingDriverIntro.duration))
                RacingDriverAnnouncementFace(driver: driver, progress: progress)
            }
            .task {
                let remaining = RacingDriverIntro.duration + startedAt.timeIntervalSinceNow
                do { try await Task.sleep(for: .seconds(max(0, remaining))) }
                catch { return }
                settled.wrappedValue = true
            }
        }
    }
}

struct RacingDriverAnnouncementFace: View {
    let driver: RacingEntry
    let progress: CGFloat

    var body: some View {
        let tint = driver.tint
        let shape = PitPlate(rake: 9)
        let portrait = Racing.portrait(for: driver.id)
        HStack(spacing: 8) {
            Text(String(driver.id))
                .font(.system(size: 25, weight: .black).italic())
                .foregroundStyle(tint)
                .frame(minWidth: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text(driver.name).font(.system(size: 12, weight: .heavy).italic()).foregroundStyle(.white)
                Text(driver.team).font(.system(size: 9, weight: .semibold)).foregroundStyle(tint)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.87)
        }
        .padding(.leading, 13)
        .padding(.trailing, portrait == nil ? 9 : 57)
        .frame(width: 230, height: 50, alignment: .leading)
        .background(alignment: .trailing) {
            ZStack(alignment: .trailing) {
                Racing.graphite
                RacingCar(number: driver.id)
                    .frame(width: 128)
                    .padding(.trailing, portrait == nil ? 0 : 30)
                LinearGradient(stops: [.init(color: Racing.graphite, location: 0.45),
                                       .init(color: Racing.graphite.opacity(0.84), location: 0.68),
                                       .init(color: Racing.graphite.opacity(0.15), location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                if let portrait {
                    Image(nsImage: portrait)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: 56, height: 50)
                        .clipped()
                        .mask {
                            LinearGradient(stops: [.init(color: .clear, location: 0),
                                                   .init(color: .white, location: 0.22),
                                                   .init(color: .white, location: 1)],
                                           startPoint: .leading, endPoint: .trailing)
                        }
                }
            }
            .overlay(alignment: .leading) { PitPlate(rake: 9).fill(tint).frame(width: 13) }
            .clipShape(shape)
        }
        .overlay(shape.stroke(tint.opacity(0.65)))
        .modifier(RacingDriverIntroFrame(intro: RacingDriverIntro(rawValue: driver.id) ?? .launch,
                                         tint: tint, progress: progress))
        .shadow(color: .black.opacity(0.55), radius: 5, y: 2)
        .accessibilityHidden(true)
    }
}

/// Lốp xe: màu vòng ngoài là loại tệp, chữ giữa là đuôi tệp.
struct RacingTyre: View {
    let label: String
    let color: Color

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(white: 0.24), .black, Color(white: 0.12)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Circle().strokeBorder(Racing.silver.opacity(0.34)))
            Circle().strokeBorder(color, lineWidth: 2.5).padding(3)
            Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1).padding(8)
            Canvas { context, size in
                context.translateBy(x: size.width / 2, y: size.height / 2)
                for _ in 0..<12 {
                    var blade = Path()
                    blade.move(to: CGPoint(x: -2, y: -17))
                    blade.addLine(to: CGPoint(x: 1, y: -17))
                    blade.addLine(to: CGPoint(x: 4, y: -9))
                    blade.addLine(to: CGPoint(x: 2, y: -9))
                    context.fill(blade, with: .color(Racing.silver.opacity(0.55)))
                    context.rotate(by: .degrees(30))
                }
            }
            PitPlate(rake: 2).fill(.black).frame(width: 35, height: 15)
            Text(label).font(.ui(10, weight: .heavy))
                .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.65)
                .frame(width: 31)
        }.frame(width: 54, height: 54)
    }
}
