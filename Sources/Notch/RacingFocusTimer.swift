import SwiftUI

extension FocusTimer.Compound {
    var tint: Color {
        switch self {
        case .soft: return Color(red: 0.98, green: 0.31, blue: 0.28)
        case .medium: return Color(red: 1, green: 0.79, blue: 0.24)
        case .hard: return Color(red: 0.90, green: 0.92, blue: 0.95)
        }
    }
}

struct RacingFocusTyre: View {
    let compound: FocusTimer.Compound
    let life: Double
    let side: CGFloat

    var body: some View {
        ZStack {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let unit = size.width / 56
                func circle(_ radius: CGFloat) -> Path {
                    let radius = radius * unit
                    return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                  width: 2 * radius, height: 2 * radius))
                }
                context.fill(circle(27.5), with: .linearGradient(
                    Gradient(colors: [Color(white: 0.25), Color(white: 0.075), Color(white: 0.11)]),
                    startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
                context.stroke(circle(27), with: .color(.white.opacity(0.3)), lineWidth: 0.7 * unit)
                context.stroke(circle(20.7), with: .color(compound.tint.opacity(0.76)), lineWidth: max(0.6, 1.05 * unit))
                context.fill(circle(15.5), with: .color(Color(white: 0.075)))
                context.stroke(circle(15.5), with: .color(.white.opacity(0.26)), lineWidth: 0.8 * unit)

                let count = side < 24 ? 8 : 24
                let step = 360 / Double(count)
                for index in 0..<count {
                    let tread = Path { path in
                        path.addRelativeArc(center: center, radius: 24.5 * unit,
                                            startAngle: .degrees(-90 + Double(index) * step), delta: .degrees(step * 0.58))
                    }
                    let remaining = min(1, max(0, life * Double(count) - Double(index)))
                    context.stroke(tread, with: .color(compound.tint.opacity(0.11 + remaining * 0.89)),
                                   style: StrokeStyle(lineWidth: max(1.3, 2.3 * unit), lineCap: .round))
                }
                if side >= 34 {
                    for index in 0..<8 {
                        let angle = Double(index) * .pi / 4
                        let axis = CGPoint(x: cos(angle), y: sin(angle))
                        let spoke = Path { path in
                            path.move(to: CGPoint(x: center.x + axis.x * 11.1 * unit, y: center.y + axis.y * 11.1 * unit))
                            path.addLine(to: CGPoint(x: center.x + axis.x * 14.6 * unit, y: center.y + axis.y * 14.6 * unit))
                        }
                        context.stroke(spoke, with: .color(.white.opacity(0.38)), lineWidth: 1.1 * unit)
                    }
                }
            }
            Text(String(compound.rawValue.prefix(1)))
                .font(.system(size: max(8, side * 0.27), weight: .black).italic())
                .foregroundStyle(compound.tint)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

private struct RacingFocusTick<Content: View>: View {
    let session: FocusTimer.Session
    @ViewBuilder let content: (Date) -> Content

    var body: some View {
        switch session {
        case let .running(_, until):
            TimelineView(.periodic(from: until.addingTimeInterval(-3600), by: 1)) { context in
                content(max(context.date, Date()))
            }
        case .paused:
            content(Date())
        }
    }
}

struct RacingFocusWing: View {
    enum Part: Equatable { case tyre, clock }

    let session: FocusTimer.Session
    let compound: FocusTimer.Compound?
    let part: Part

    var body: some View {
        RacingFocusTick(session: session) { now in
            switch part {
            case .tyre:
                if let compound {
                    RacingFocusTyre(compound: compound, life: compound.life(remaining: session.remaining(at: now)), side: 22)
                        .accessibilityHidden(false)
                        .accessibilityLabel(compound.rawValue)
                } else {
                    HStack(spacing: 4) {
                        PitIcon(kind: .garage, side: 15)
                        Text("PIT").font(.system(size: 10, weight: .black).italic())
                    }
                    .foregroundStyle(RacingFocusPanel.pitTint)
                    .accessibilityLabel(FocusTimer.Phase.rest.title)
                }
            case .clock:
                Text(session.countdown(at: now))
                    .font(.system(size: 14, weight: .heavy, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(session.isPaused ? Racing.silver : session.phase == .rest ? RacingFocusPanel.pitTint : .white)
                    .accessibilityLabel(session.statusText)
            }
        }
    }
}

struct RacingFocusPanel: View {
    static let pitTint = Color(red: 0.40, green: 0.90, blue: 0.67)

    @ObservedObject var timer: FocusTimer
    let close: () -> Void
    private var results = State(initialValue:false)
    private var planning = State(initialValue: false)
    private var draft = State(initialValue: [FocusTimer.Compound]())

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let session = timer.session {
                active(session)
            } else if results.wrappedValue && RaceOptions.active.weekend {
                Button { results.wrappedValue = false } label: {
                    Label(L("Trở lại chiến thuật","Back to strategy"),systemImage:"chevron.left")
                }.buttonStyle(.plain)
                RaceResults(score:timer.score(goal:RaceOptions.active.goal))
            } else {
                picker
                history
            }
        }
        .padding(11)
        .frame(width: 326)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(red: 0.040, green: 0.045, blue: 0.055), in: RoundedRectangle(cornerRadius: 10))
        .shadow(color: .black.opacity(0.55), radius: 8, y: 3)
        .environment(\.colorScheme, .dark)
        .onChange(of: timer.session) { previous, current in
            if previous != nil, current == nil { close() }
        }
    }

    @ViewBuilder private var picker: some View {
        HStack {
            heading(planning.wrappedValue ? L("Chiến thuật đua", "Race strategy") : FocusTimer.Phase.focus.title)
            Spacer()
            Button(planning.wrappedValue ? L("Phiên đơn", "Single stint") : L("Xếp chiến thuật", "Plan strategy")) {
                planning.wrappedValue.toggle()
            }.buttonStyle(.plain).foregroundStyle(Racing.accent).font(.ui(11, weight: .bold))
        }
        HStack(spacing: 6) {
            ForEach(FocusTimer.Compound.allCases, id: \.self) { compound in
                Button {
                    if planning.wrappedValue {
                        draft.wrappedValue.append(compound)
                    } else { timer.begin(compound) }
                } label: {
                    VStack(spacing: 4) {
                        RacingFocusTyre(compound: compound, life: 1, side: 40)
                        Text(compound.rawValue).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        Text(duration(compound.minutes))
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(Racing.silver)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(Racing.graphite, in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(RacingFocusButtonStyle())
                .disabled(planning.wrappedValue && draft.wrappedValue.count >= FocusTimer.Strategy.capacity)
                .accessibilityLabel("\(compound.rawValue), \(duration(compound.minutes))")
            }
        }
        if planning.wrappedValue {
            let plan = FocusTimer.Strategy(stints: draft.wrappedValue)
            HStack(spacing: 4) {
                if plan.stints.isEmpty {
                    Text(L("Chọn tối đa 6 phiên theo thứ tự.", "Pick up to 6 stints in order."))
                        .foregroundStyle(Racing.silver).font(.ui(11))
                }
                ForEach(plan.stints.indices, id: \.self) { index in
                    if index > 0 { Text("PIT").font(.system(size: 8, weight: .heavy)).foregroundStyle(Self.pitTint) }
                    Button { draft.wrappedValue.remove(at: index) } label: {
                        RacingFocusTyre(compound: plan.stints[index], life: 1, side: 26)
                    }
                    .buttonStyle(.plain)
                    .help(L("Gỡ phiên", "Remove stint"))
                    .accessibilityLabel(L("Gỡ phiên \(index + 1)", "Remove stint \(index + 1)"))
                }
            }.frame(height: 28)
            Button { timer.beginStrategy(plan.stints) } label: {
                HStack {
                    Text("LIGHTS OUT").font(.system(size: 13, weight: .black).italic())
                    Spacer()
                    Text(duration(plan.duration)).font(.ui(11, weight: .bold))
                }.foregroundStyle(Racing.ink).padding(9).background(PitPlate().fill(Racing.accent))
            }.buttonStyle(.plain).disabled(!plan.valid).opacity(plan.valid ? 1 : 0.46)
                .accessibilityLabel(L("Bắt đầu chiến thuật", "Start strategy"))
            Text(L("Tự chuyển phiên và nghỉ 5 phút giữa các phiên. Bấm lốp đã chọn để gỡ.",
                   "Auto-advance with 5-minute pit stops. Tap a selected tyre to remove it."))
                .font(.ui(10)).foregroundStyle(Racing.silver).fixedSize(horizontal: false, vertical: true)
        } else {
            Button { timer.beginBreak() } label: {
                HStack(spacing: 5) {
                    PitIcon(kind: .garage, side: 14)
                    Text(L("Nghỉ 5 phút", "Take a 5-minute break"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Racing.silver)
                }
                .padding(4)
                .contentShape(Rectangle())
            }
            .buttonStyle(RacingFocusButtonStyle())
        }
    }

    @ViewBuilder private var history: some View {
        let today = timer.stints(on: Date())
        if !today.isEmpty {
            let minutes = today.reduce(0) { $0 + $1.compound.minutes }
            HStack {
                if RaceOptions.active.weekend {
                    Button { results.wrappedValue = true } label: {
                        Label(timer.score(goal:RaceOptions.active.goal).badge,systemImage:"trophy.fill")
                            .font(.ui(10,weight:.bold)).foregroundStyle(Racing.accent)
                    }.buttonStyle(.plain).help(L("Kết quả đua","Race results"))
                } else { RacingLabel(text:L("Hôm nay","Today")) }
                Spacer()
                Text(L("\(today.count) phiên, \(minutes) phút", "\(today.count) stints, \(minutes) min"))
                    .font(.ui(11, weight: .bold)).foregroundStyle(.white)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    ForEach(today, id: \.end) { stint in
                        HStack(spacing: 4) {
                            RacingFocusTyre(compound: stint.compound, life: 1, side: 19)
                            Text(stint.end, style: .time).font(.ui(10).monospacedDigit()).foregroundStyle(Racing.silver)
                        }.help(duration(stint.compound.minutes))
                    }
                }
            }.frame(height: 22)
        }
    }

    private func active(_ session: FocusTimer.Session) -> some View {
        let compound = timer.compound
        let rest = session.phase == .rest
        let tint = compound?.tint ?? (rest ? Self.pitTint : Racing.accent)
        let title = if session.isPaused { L("Đã tạm dừng", "Paused") }
                    else if rest { L("Đang nghỉ", "In the pit") }
                    else { L("Đang tập trung", "Focusing") }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                heading(title)
                if let plan = timer.strategy {
                    Text("\(plan.index + 1)/\(plan.stints.count)").font(.ui(11, weight: .bold)).foregroundStyle(tint)
                }
                Spacer()
                if let start = timer.startedAt, !rest, !session.isPaused, PitWall.shared.lights {
                    RacingStartLights(start: start).id(start)
                }
            }
            if let plan = timer.strategy {
                HStack(spacing: 4) {
                    ForEach(plan.stints.indices, id: \.self) { i in
                        if i > 0 { Text("PIT").font(.system(size: 8, weight: .bold)).foregroundStyle(Self.pitTint) }
                        RacingFocusTyre(compound: plan.stints[i], life: 1, side: 24)
                            .opacity(i < plan.index || (rest && i == plan.index) ? 0.35 : 1)
                    }
                }
            }
            HStack(spacing: 10) {
                RacingFocusTick(session: session) { now in
                    HStack(spacing: 11) {
                        if let compound {
                            RacingFocusTyre(compound: compound, life: compound.life(remaining: session.remaining(at: now)), side: 56)
                        } else if rest, let plan = timer.strategy, plan.stints.indices.contains(plan.index + 1) {
                            if RaceOptions.active.pit {
                                PitService(compound:plan.stints[plan.index+1]).frame(width:80,height:42)
                            } else { RacingTyreChange(compound: plan.stints[plan.index + 1]).frame(width: 56) }
                        } else if rest && RaceOptions.active.pit {
                            PitService(compound:.medium).frame(width:80,height:42)
                        } else {
                            PitIcon(kind: rest ? .garage : .stopwatch, side: 30)
                                .frame(width: 56, height: 56)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            if let compound {
                                let life = compound.life(remaining: session.remaining(at: now))
                                HStack(spacing:5) {
                                    FocusSplitBar(life:life,records:timer.purple)
                                    Text("\(Int(ceil(100*life)))%").font(.system(size:9,weight:.heavy,design:.monospaced))
                                        .foregroundStyle(life < 0.15 ? Racing.red : Racing.silver)
                                }
                            }
                            Text(session.countdown(at: now))
                                .font(.system(size: 30, weight: .heavy, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                            Text(activeLabel(compound, rest: rest).uppercased())
                                .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                                .foregroundStyle(tint)
                        }
                    }
                }
                Spacer(minLength: 0)
                control(session.isPaused ? "play.fill" : "pause.fill",
                        title: session.isPaused ? L("Tiếp tục", "Resume") : L("Tạm dừng", "Pause"), tint: tint) {
                    if session.isPaused { timer.resume() } else { timer.pause() }
                }
                control("xmark", title: L("Huỷ phiên", "Cancel session"), tint: nil) { timer.cancel() }
            }
            .padding(9)
            .background(Color(red: 0.075, green: 0.082, blue: 0.102), in: RoundedRectangle(cornerRadius: 7))
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.ui(13, weight: .heavy)).foregroundStyle(.white)
    }

    private func duration(_ minutes: Int) -> String { L("\(minutes) phút", "\(minutes) min") }

    private func activeLabel(_ compound: FocusTimer.Compound?, rest: Bool) -> String {
        if let compound { return "\(compound.rawValue)  ·  \(duration(compound.minutes))" }
        if rest { return "PIT  ·  \(duration(FocusTimer.breakMinutes))" }
        return FocusTimer.Phase.focus.title
    }

    private func control(_ icon: String, title: String, tint: Color?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(tint == nil ? Racing.silver : Racing.ink)
                .frame(width: 29, height: 27)
                .background(PitPlate(rake: 3).fill(tint ?? Racing.graphite))
                .contentShape(Rectangle())
        }
        .buttonStyle(RacingFocusButtonStyle())
        .help(title)
        .accessibilityLabel(title)
    }
}

private struct RacingFocusButtonStyle: ButtonStyle {
    private var hovered = State(initialValue: false)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(hovered.wrappedValue ? 0.07 : 0)
            .opacity(configuration.isPressed ? 0.76 : 1)
            .onHover { hovered.wrappedValue = $0 }
    }
}

struct RacingStartLights: View {
    let start: Date
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var lit = State(initialValue: 0)

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<5, id: \.self) { index in
                Circle().fill(index < lit.wrappedValue ? Racing.red : Racing.graphite)
                    .frame(width: 10, height: 10)
            }
        }
        .accessibilityHidden(true)
        .task {
            guard PitWall.shared.lights, !reduce, !SystemMonitor.shared.lowPower, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
            for n in 1...6 {
                let wait = start.addingTimeInterval(Double(n - 1) * 0.25).timeIntervalSinceNow
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                guard !Task.isCancelled else { return }
                lit.wrappedValue = n == 6 ? 0 : n
            }
        }
    }
}

struct RacingTyreChange: View {
    let compound: FocusTimer.Compound
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var arrived = State(initialValue: false)

    var body: some View {
        RacingFocusTyre(compound: compound, life: 1, side: 40)
            .rotationEffect(.degrees(arrived.wrappedValue ? 0 : -240))
            .offset(x: arrived.wrappedValue ? 0 : -42)
            .clipped()
            .onAppear {
                let still = reduce || ProcessInfo.processInfo.isLowPowerModeEnabled
                withAnimation(still ? nil : .easeOut(duration: 0.55)) { arrived.wrappedValue = true }
            }
    }
}
