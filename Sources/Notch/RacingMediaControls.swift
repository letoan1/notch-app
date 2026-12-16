import SwiftUI

struct RacingShiftControls: View {
    let playing: Bool
    let previous: () -> Void
    let playPause: () -> Void
    let next: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var tilt = State(initialValue: 0.0)
    private var stroke = State(initialValue: 0)

    var body: some View {
        HStack(spacing: 0) {
            paddle(forward: false, title: L("Bài trước", "Previous track"), action: previous)
            let title = playing ? L("Tạm dừng", "Pause") : L("Phát", "Play")
            Button(action: playPause) {
                ZStack {
                    Circle().fill(playing ? Racing.accent : Color(white: 0.15))
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(playing ? Racing.ink : Racing.accent)
                }
                .frame(width: 26, height: 26)
                .frame(width: 30, height: 31)
                .contentShape(Rectangle())
            }
            .buttonStyle(RacingCockpitButtonStyle())
            .help(title)
            .accessibilityLabel(title)
            paddle(forward: true, title: L("Bài tiếp theo", "Next track"), action: next)
        }
        .background {
            GeometryReader { geometry in
                let w = geometry.size.width
                Path { path in
                    path.addLines([CGPoint(x: 0, y: 11), CGPoint(x: 6, y: 5), CGPoint(x: w - 6, y: 5),
                                   CGPoint(x: w, y: 11), CGPoint(x: w, y: 20), CGPoint(x: w - 6, y: 26),
                                   CGPoint(x: 6, y: 26), CGPoint(x: 0, y: 20)])
                    path.closeSubpath()
                }
                .fill(Racing.graphite)
                .rotationEffect(.degrees(tilt.wrappedValue))
            }
            .allowsHitTesting(false)
        }
        .task(id: stroke.wrappedValue) {
            guard tilt.wrappedValue != 0 else { return }
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.18)) { tilt.wrappedValue = 0 }
        }
    }

    private func paddle(forward: Bool, title: String, action: @escaping () -> Void) -> some View {
        Button {
            if !reduceMotion {
                withAnimation(.easeOut(duration: 0.07)) { tilt.wrappedValue = forward ? 5 : -5 }
                stroke.wrappedValue += 1
            }
            action()
        } label: {
            Image(systemName: forward ? "forward.end.fill" : "backward.end.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 26, height: 31)
                .contentShape(Rectangle())
        }
        .buttonStyle(RacingCockpitButtonStyle())
        .help(title)
        .accessibilityLabel(title)
    }
}

struct RacingLyricsKey: View {
    let track: Track
    let cue: RacingLyricCue?
    private var active: Bool { cue != nil }
    let toggle: () -> Void

    var body: some View {
        let title = active ? L("Ẩn lời bài hát", "Hide lyrics") : L("Lời bài hát", "Show lyrics")
        Button(action: toggle) {
            if let cue, cue.current?.time != nil {
                TimelineView(SecondTicks(track: track)) { tick in
                    let fraction = cue.progress(position: track.position(at: tick.date))
                    radio(lights: min(3, 1 + Int(fraction * 3)))
                }
            } else {
                radio(lights: 0)
            }
        }
        .buttonStyle(RacingCockpitButtonStyle())
        .help(title)
        .accessibilityLabel(title)
    }

    private func radio(lights: Int) -> some View {
        Canvas { context, _ in
            let housing = Path { path in
                path.addLines([CGPoint(x: 3, y: 4), CGPoint(x: 15, y: 4), CGPoint(x: 19, y: 8),
                               CGPoint(x: 19, y: 18), CGPoint(x: 16, y: 20), CGPoint(x: 3, y: 20)])
                path.closeSubpath()
            }
            let tint = active ? Racing.accent : Racing.silver
            context.fill(housing, with: .color(tint.opacity(0.15)))
            context.stroke(housing, with: .color(tint.opacity(0.62)), lineWidth: 0.85)
            let grille = Path { path in
                path.move(to: CGPoint(x: 15, y: 2))
                path.addLine(to: CGPoint(x: 15, y: 4))
                for x in [6.0, 8.6, 11.2, 13.8] {
                    path.move(to: CGPoint(x: x, y: 8))
                    path.addLine(to: CGPoint(x: x, y: 12))
                }
                path.move(to: CGPoint(x: 6, y: 16))
                path.addLine(to: CGPoint(x: 12, y: 16))
            }
            context.stroke(grille, with: .color(tint), style: StrokeStyle(lineWidth: 1.05, lineCap: .round))
            for index in 0..<3 {
                let lamp = CGRect(x: 16, y: 7 + CGFloat(index) * 3.3, width: 4.7, height: 1.8)
                context.fill(Path(roundedRect: lamp, cornerRadius: 0.65),
                             with: .color(index < lights ? tint : Racing.silver.opacity(0.34)))
            }
        }
        .frame(width: 23, height: 22)
        .frame(width: 25, height: 26)
        .contentShape(Rectangle())
    }
}

struct RacingSleepKey: View {
    @ObservedObject private var timer = SleepTimer.shared
    @ObservedObject private var menu = RoostMenu.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let track: Track

    var body: some View {
        RoostMenuButton(key: "f1.sleep", items: SleepTimerMenu.items) {
            if timer.active {
                TimelineView(.periodic(from: .now, by: 1)) { tick in face(now: tick.date) }
            } else {
                face(now: .now)
            }
        }
        .help(timer.statusText)
        .accessibilityLabel(timer.statusText)
    }

    private func face(now: Date) -> some View {
        let open = menu.key == "f1.sleep"
        let amber = Color(red: 1, green: 0.70, blue: 0.42)
        let stop = RacingSleepCue(track: track, position: track.position(at: now), until: timer.endsAt,
                                  endOfTrack: timer.endOfTrack, now: now)
        return HStack(spacing: 1) {
            ZStack(alignment: .top) {
                Canvas { context, _ in
                    let housing = Path { path in
                        path.addLines([CGPoint(x: 3, y: 5), CGPoint(x: 19, y: 5), CGPoint(x: 19, y: 17),
                                       CGPoint(x: 17, y: 20), CGPoint(x: 5, y: 20), CGPoint(x: 3, y: 17)])
                        path.closeSubpath()
                    }
                    let color = timer.active ? amber : Racing.silver
                    context.fill(housing, with: .color(Color(white: 0.15)))
                    context.stroke(housing, with: .color(color.opacity(0.53)), lineWidth: 0.9)
                    context.stroke(Path(ellipseIn: CGRect(x: 7, y: 9, width: 8, height: 8)), with: .color(color), lineWidth: 0.9)
                    let angle = dialAngle(now: now)
                    let hand = Path { path in
                        path.move(to: CGPoint(x: 11, y: 13))
                        path.addLine(to: CGPoint(x: 11 + 2.7 * sin(angle), y: 13 - 2.7 * cos(angle)))
                    }
                    context.stroke(hand, with: .color(color), style: StrokeStyle(lineWidth: 1, lineCap: .round))
                }
                .frame(width: 22, height: 22)
                Path { path in
                    path.addLines([CGPoint(x: 3, y: 7), CGPoint(x: 5, y: 4), CGPoint(x: 17, y: 4),
                                   CGPoint(x: 19, y: 7), CGPoint(x: 19, y: 8.5), CGPoint(x: 3, y: 8.5)])
                    path.closeSubpath()
                }
                .fill(open || timer.active ? amber : Racing.silver.opacity(0.66))
                .frame(width: 22, height: 22)
                .rotationEffect(.degrees(open ? -11 : 0), anchor: .topLeading)
                .offset(y: open ? -3 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: open)
            }
            if timer.active {
                let remaining = stop?.remaining ?? timer.endsAt.map { max(0, $0.timeIntervalSince(now)) }
                if let remaining {
                    Text(RacingCountdownFace.timeLabel(remaining))
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(amber)
                }
            }
        }
        .frame(minWidth: 25, minHeight: 26)
        .contentShape(Rectangle())
    }

    private func dialAngle(now: Date) -> Double {
        if timer.endOfTrack, track.duration.isFinite, track.duration > 0 {
            return track.position(at: now) / track.duration * 2 * .pi
        }
        guard let end = timer.endsAt else { return 0 }
        let seconds = max(0, end.timeIntervalSince(now)).truncatingRemainder(dividingBy: 60)
        return (60 - seconds) / 60 * 2 * .pi
    }
}

private struct RacingCockpitButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.92 : 1)
            .opacity(configuration.isPressed ? 0.78 : 1)
    }
}
