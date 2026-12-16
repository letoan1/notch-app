import SwiftUI

struct RacingCircuitPlayer<Cover: View>: View {
    @ObservedObject var media: NowPlaying
    @ObservedObject var selection: RacingCircuitSelection
    @ObservedObject private var lyrics = LyricsStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let track: Track
    let cover: Cover
    private var shiftID = State<Int>(initialValue: 0)
    private var lastShift = State<(direction: Int, date: Date)?>(initialValue: nil)
    private var scrub = State<CircuitScrub?>(initialValue: nil)

    private var timed: Bool { track.duration.isFinite && track.duration > 0 }
    private var supportsLyrics: Bool { timed && LyricsStore.supports(track) }
    private var showLyrics: Bool { supportsLyrics && lyrics.showInNotch }

    var body: some View {
        let cue = showLyrics ? RacingLyricCue(store: lyrics, track: track) : nil
        let compact = timed && !showLyrics && selection.current != nil
        VStack(spacing: compact ? 3 : 5) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    recording
                    if !compact {
                        readout(cue).frame(maxHeight: .infinity, alignment: .leading)
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                if timed, let circuit = selection.current {
                    CircuitMap(circuit: circuit, track: track, lyrics: cue, seek: media.seek,
                               scrub: scrub.projectedValue)
                        .id(circuit.id)
                        // Tận dụng khe giữa các hàng, vẫn chừa 13 pt trong Canvas cho xe xoay.
                        .padding(.top, -6).padding(.bottom, -8)
                        .padding(.horizontal, -5)
                        .frame(minWidth: 0, maxWidth: .infinity)
                        .frame(width: showLyrics ? nil : 124)
                } else if !timed {
                    RacingCar()
                        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: 82)
                }
            }
            .frame(height: compact ? 76 : 90)
            if compact {
                ProgressRow(track: track, accent: Racing.accent, seek: media.seek)
            }
            controls(cue)
        }
        .overlay(alignment: .top) {
            if shiftID.wrappedValue > 0 && RaceOptions.motion && RaceOptions.active.transitions {
                GearShift().id(shiftID.wrappedValue).padding(.horizontal, 4)
            }
        }
        .onChange(of: [track.bundleID, track.title, track.artist]) { _, _ in
            scrub.wrappedValue = nil
            shiftID.wrappedValue += 1
        }
        .onAppear { selection.observe(track) }
        .background {
            if showLyrics {
                Color.clear
                    .allowsHitTesting(false)
                    .onAppear { lyrics.bind(media); lyrics.attach() }
                    .onDisappear { lyrics.detach() }
            }
        }
    }

    private var target: Double? {
        guard let circuit = selection.current else { return nil }
        return scrub.wrappedValue?.progress(for: track, circuit: circuit)
    }

    private var recording: some View {
        let identity = [track.bundleID, track.title, track.artist, track.album]
        let artist = track.artist.isEmpty ? track.appName : track.artist
        let coverSide: CGFloat = showLyrics ? 40 : 46
        return HStack(spacing: 8) {
            cover.frame(width: coverSide, height: coverSide)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.ui(showLyrics ? 14 : 15, weight: .heavy))
                    .minimumScaleFactor(0.9)
                    .foregroundStyle(Racing.primary)
                    .lineLimit(showLyrics ? 1 : 2)
                    .id(identity)
                    .transition(.asymmetric(insertion: .offset(x: slide).combined(with: .opacity), removal: .opacity))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: identity)
                if showLyrics, target == nil {
                    TimelineView(SecondTicks(track: track)) { tick in
                        RacingPlaybackTime(position: track.position(at: tick.date), duration: track.duration, compact: true)
                    }
                } else {
                    Text(artist).font(.system(size: 11, weight: .medium)).foregroundStyle(Racing.silver)
                }
            }
            .lineLimit(1)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .clipped()
            .contentShape(Rectangle())
            .onTapGesture { media.openPlayer() }
            .help("\(track.title) · \(artist)")
            if showLyrics { RacingFullscreenLyricsButton { LyricsFullscreen.shared.show(media: media) } }
        }
    }

    @ViewBuilder private func readout(_ cue: RacingLyricCue?) -> some View {
        if let target {
            RacingPlaybackTime(position: target * track.duration, duration: track.duration, preview: true)
        } else if let cue {
            if cue.status == .plain {
                LyricsLinesView(store: lyrics, size: 11, spacing: 3, compact: true)
            } else {
                RacingLyricReadout(cue: cue, track: track, seek: lyrics.seek)
            }
        } else if !timed {
            HStack(spacing: 6) {
                Circle().fill(track.isPlaying ? Racing.red : Racing.silver).frame(width: 6, height: 6)
                Text(track.isPlaying ? L("TRỰC TIẾP", "LIVE") : L("Tạm dừng", "Paused"))
                    .font(.ui(12, weight: .bold)).foregroundStyle(.white)
            }
        } else if selection.current == nil {
            RacingSectors(track: track, seek: media.seek)
        } else {
            TimelineView(SecondTicks(track: track)) { tick in
                RacingPlaybackTime(position: track.position(at: tick.date), duration: track.duration)
            }
        }
    }

    private func controls(_ cue: RacingLyricCue?) -> some View {
        HStack(spacing: 4) {
            HStack(spacing: 0) {
                if timed, let circuit = selection.current {
                    CircuitMenuButton(circuit: circuit, selection: selection)
                } else {
                    PitIcon(kind: .radio, side: 14)
                    Text(track.appName).font(.ui(10, weight: .medium)).foregroundStyle(Racing.silver).lineLimit(1)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 2) {
                if let modes = media.modes {
                    ModeButton(kind: .shuffle, modes: modes, side: 22, action: media.toggleShuffle)
                }
                RacingShiftControls(playing: track.isPlaying,
                                    previous: { shift(-1, action: media.previous) }, playPause: media.playPause,
                                    next: { shift(1, action: media.next) })
                if let modes = media.modes {
                    ModeButton(kind: .repeatMode, modes: modes, side: 22, action: media.cycleRepeat)
                }
            }
            .fixedSize()

            HStack(spacing: 3) {
                if supportsLyrics {
                    RacingLyricsKey(track: track, cue: cue) {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { lyrics.showInNotch.toggle() }
                    }
                }
                RacingSleepKey(track: track)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: 31)
    }

    private var slide: CGFloat {
        guard let last = lastShift.wrappedValue, Date().timeIntervalSince(last.date) < 2 else { return 0 }
        return CGFloat(last.direction) * 8
    }

    private func shift(_ direction: Int, action: () -> Void) {
        lastShift.wrappedValue = (direction, Date())
        action()
    }
}

struct RacingPlaybackTime: View {
    @ObservedObject private var options = RaceOptions.shared
    let position: Double
    let duration: Double
    var compact = false
    var preview = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: compact ? 3 : 5) {
            if preview {
                Image(systemName: "scope").font(.system(size: 11, weight: .bold)).foregroundStyle(Racing.silver)
            }
            Text(RacingCountdownFace.timeLabel(position.rounded(.down)))
                .font(.system(size: compact ? 10 : 17, weight: compact ? .semibold : .bold).monospacedDigit())
                .foregroundStyle(compact ? Racing.silver : .white)
                .minimumScaleFactor(0.7)
            Text("/ " + RacingCountdownFace.timeLabel(duration))
                .font(.system(size: compact ? 9 : 11, weight: .medium).monospacedDigit())
                .foregroundStyle(Racing.silver.opacity(0.78))
            if !options.minimal, !compact, !preview, position.isFinite, duration > 0 {
                Text("S\(min(3, Int(position / duration * 3) + 1))")
                    .font(.system(size: 10, weight: .heavy).italic())
                    .foregroundStyle(Racing.accent)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

private struct CircuitScrub {
    let recording: Track
    let circuitID: Int
    let fraction: Double

    func progress(for track: Track, circuit: RacingCircuit) -> Double? {
        circuit.id == circuitID && track.isSameRecording(as: recording) ? fraction : nil
    }
}

private struct CircuitMap: View {
    let circuit: RacingCircuit
    let track: Track
    let lyrics: RacingLyricCue?
    let seek: (Double) -> Void
    @Binding var scrub: CircuitScrub?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var system = SystemMonitor.shared
    @ObservedObject private var sleep = SleepTimer.shared

    var body: some View {
        GeometryReader { geometry in
            let projection = circuit.route.projection(in: geometry.size, inset: 13)
            map(projection: projection)
                .background { if !RaceOptions.shared.minimal { TrackSky(running: track.isPlaying) } }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let original = scrub?.recording ?? track
                        guard track.isSameRecording(as: original) else { return }
                        let target = circuit.route.progress(near: value.location, using: projection, previous: scrub?.progress(for: track, circuit: circuit))
                        scrub = CircuitScrub(recording: original, circuitID: circuit.id, fraction: target)
                    }
                    .onEnded { value in
                        defer { scrub = nil }
                        guard let progress = scrub?.progress(for: track, circuit: circuit) else { return }
                        let target = circuit.route.progress(near: value.location, using: projection, previous: progress)
                        seek(target * track.duration)
                    })
                .help(L("Bấm hoặc kéo trên đường đua để tua", "Click or drag the circuit to seek"))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("Tiến độ bài hát", "Track progress"))
                .accessibilityValue(Text(track.position(at: .now) / track.duration, format: .percent.precision(.fractionLength(0))))
                .accessibilityAdjustableAction { direction in
                    let seconds = track.position(at: Date())
                    switch direction {
                    case .increment: seek(min(track.duration, seconds + 5))
                    case .decrement: seek(max(0, seconds - 5))
                    @unknown default: break
                    }
                }
                .onDisappear { scrub = nil }
        }
    }

    @ViewBuilder private func map(projection: CGAffineTransform) -> some View {
        if !track.isPlaying {
            trace(at: .now, using: projection)
        } else if !reduceMotion, !system.lowPower, RaceOptions.motion {
            TimelineView(.animation(minimumInterval: 1.0 / 24)) { tick in trace(at: tick.date, using: projection) }
        } else {
            TimelineView(SecondTicks(track: track)) { tick in trace(at: tick.date, using: projection) }
        }
    }

    private func trace(at now: Date, using projection: CGAffineTransform) -> some View {
        let position = track.position(at: now)
        let target = scrub?.progress(for: track, circuit: circuit)
        let stop = RacingSleepCue(track: track, position: position, until: sleep.endsAt,
                                  endOfTrack: sleep.endOfTrack, now: now)
        return CircuitTrace(route: circuit.route, projection: projection,
                            progress: position.isFinite ? position / track.duration : 0, driver: Racing.driver.id,
                            target: target, lyricGate: lyrics?.gate(for: lyrics?.current, duration: track.duration),
                            nextGate: lyrics?.gate(for: lyrics?.next, duration: track.duration), stop: stop?.flag)
    }
}

struct RacingSleepCue {
    let remaining: Double
    let flag: Double?

    init?(track: Track, position: Double, until: Date?, endOfTrack: Bool, now: Date) {
        guard track.duration.isFinite, track.duration > 0, position.isFinite else { return nil }
        if endOfTrack {
            remaining = ceil(max(0, track.duration - position))
            flag = 1
        } else if let until {
            let seconds = max(0, until.timeIntervalSince(now))
            remaining = ceil(seconds)
            let projected = (position + seconds) / track.duration
            flag = track.isPlaying && projected <= 1 ? projected : nil
        } else {
            return nil
        }
    }
}

struct CircuitTrace: View {
    let route: CircuitRoute
    let projection: CGAffineTransform
    let progress: Double
    let driver: Int
    let target: Double?
    let lyricGate: Double?
    let nextGate: Double?
    let stop: Double?
    var skyOverride: RaceSky? = nil
    @ObservedObject private var weather = CircuitWeather.shared
    @ObservedObject private var options = RaceOptions.shared

    var body: some View {
        let clean = options.minimal && skyOverride == nil
        let sky = clean ? nil : (skyOverride ?? weather.resolve(options.value))
        Canvas { context, size in
            let accent = Racing.accent
            let track = route.outline(using: projection)
            let lap = route.traced(to: progress, using: projection)
            func stroke(_ path: Path, width: CGFloat, color: Color) {
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }

            if let sky, sky.wet || sky == .night {
                stroke(track, width: 8, color: sky.tint.opacity(0.18))
            }
            stroke(track, width: clean ? 1.8 : 3, color: Racing.silver.opacity(0.53))
            stroke(lap.path, width: clean ? 1.8 : 3, color: accent)
            if let target, target != progress {
                let interval = track.trimmedPath(from: min(progress, target), to: max(progress, target))
                context.stroke(interval, with: .color(Racing.silver.opacity(0.83)),
                               style: StrokeStyle(lineWidth: 1.7, dash: [3.6, 2.5]))
            }

            let marker = lap.marker
            var occupied = [CGRect(x: marker.x - 12, y: marker.y - 8, width: 24, height: 16)]
            if let target {
                let ghost = route.point(at: target).applying(projection)
                if hypot(ghost.x - marker.x, ghost.y - marker.y) > 8 {
                    var faded = context
                    faded.opacity = 0.72
                    RacingMapCar.draw(in: faded, center: ghost, heading: route.heading(at: target), tint: Racing.silver)
                    occupied.append(CGRect(x: ghost.x - 12, y: ghost.y - 8, width: 24, height: 16))
                }
            } else {
                if let stop {
                    let flag = drawFlag(at: stop, in: context, size: size)
                    occupied.append(flag)
                }
                for gate in [lyricGate, nextGate].compactMap({ $0 }) {
                    let point = route.point(at: gate).applying(projection)
                    guard !occupied.contains(where: { $0.insetBy(dx: -2, dy: -2).contains(point) }) else { continue }
                    drawGate(at: gate, tint: gate == nextGate ? Racing.silver : accent, filled: gate != nextGate, in: context)
                }
            }
            let heading = route.heading(at: progress)
            var tail = context
            tail.translateBy(x: marker.x, y: marker.y)
            tail.rotate(by: heading)
            if sky?.wet == true {
                for i in 0..<12 {
                    let dx = Double(i)*1.45
                    let dy = (i.isMultiple(of:2) ? 1.0 : -1.0)*(4+dx*0.3)
                    let r = 1+dx*0.18
                    tail.fill(Path(ellipseIn:CGRect(x:-12-dx,y:dy-r,width:r*1.8,height:r*1.8)),
                              with:.color(.white.opacity(0.45-dx*0.022)))
                }
            }
            if sky == .night || sky?.wet == true {
                tail.fill(Path(ellipseIn:CGRect(x:-15,y:-2,width:5,height:4)),with:.color(.red))
            }
            RacingMapCar.draw(in: context, center: marker, heading: heading, tint: accent, scale: clean ? 0.72 : 1)
            guard !clean else { return }
            let badge = badgeRect(near: marker, size: size, avoiding: occupied)
            drawBadge(String(driver), tint: accent, rect: badge, in: context)
        }
        .accessibilityHidden(true)
    }

    private func badgeRect(near marker: CGPoint, size: CGSize, avoiding occupied: [CGRect]) -> CGRect {
        let preferred = marker.x < size.width / 2 ? marker.x + 14 : marker.x - 33
        let other = preferred > marker.x ? marker.x - 33 : marker.x + 14
        let bounds = CGRect(origin: .zero, size: size)
        for x in [preferred, other] {
            for y in [marker.y - 13, marker.y + 3] {
                let rect = CGRect(x: x, y: y, width: 19, height: 11)
                if bounds.contains(rect), !occupied.contains(where: { $0.intersects(rect) }) { return rect }
            }
        }
        let y = marker.y < size.height / 2 ? marker.y + 15 : marker.y - 26
        return CGRect(x: marker.x - 9.5, y: y, width: 19, height: 11)
    }

    private func drawBadge(_ text: String, tint: Color, rect: CGRect, in context: GraphicsContext) {
        let plate = PitPlate(rake: 2).path(in: CGRect(origin: .zero, size: rect.size))
        context.fill(plate.offsetBy(dx: rect.minX, dy: rect.minY), with: .color(tint))
        context.draw(Text(text).font(.system(size: 7.5, weight: .black, design: .monospaced)).foregroundStyle(Racing.ink),
                     at: CGPoint(x: rect.midX, y: rect.midY))
    }

    private func drawGate(at progress: Double, tint: Color, filled: Bool, in context: GraphicsContext) {
        var marker = context
        let point = route.point(at: progress).applying(projection)
        marker.translateBy(x: point.x, y: point.y)
        marker.rotate(by: route.heading(at: progress))
        let gate = Path(roundedRect: CGRect(x: -1.5, y: -6.5, width: 3, height: 13), cornerRadius: 0.5)
        marker.fill(gate, with: .color(filled ? tint : .black))
        marker.stroke(gate, with: .color(filled ? .black : tint), lineWidth: 0.8)
    }

    private func drawFlag(at progress: Double, in context: GraphicsContext, size: CGSize) -> CGRect {
        let point = route.point(at: progress).applying(projection)
        let x = min(max(3, point.x), size.width - 15)
        let y = max(12, point.y)
        let pole = CGRect(x: x - 1, y: y - 12, width: 1, height: 16)
        context.fill(Path(pole), with: .color(Racing.silver))
        let cloth = CGRect(x: x, y: y - 12, width: 12, height: 9)
        context.fill(Path(cloth.insetBy(dx: -0.7, dy: -0.7)), with: .color(Racing.ink))
        for row in 0..<3 {
            for col in 0..<4 {
                let square = CGRect(x: cloth.minX + CGFloat(col) * 3, y: cloth.minY + CGFloat(row) * 3, width: 3, height: 3)
                context.fill(Path(square), with: .color((col + row).isMultiple(of: 2) ? .white : Racing.ink))
            }
        }
        return cloth.union(pole)
    }
}

private struct CircuitMenuButton: View {
    let circuit: RacingCircuit
    let selection: RacingCircuitSelection
    private let anchor = State(initialValue: MenuAnchor())

    var body: some View {
        Button {
            RoostMenu.shared.show(key: "f1.circuit", anchor: anchor.wrappedValue.screenFrame) { close, resized in
                CircuitPicker(selection: selection, close: close)
                    .padding(RoostMenuView.margin)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { resized($0) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(circuit.name).font(.ui(10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)).foregroundStyle(Racing.accent)
            }
            .foregroundStyle(Racing.silver)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(MenuAnchorReader(anchor: anchor.wrappedValue))
        .help(L("Đổi đường đua", "Switch circuit"))
        .accessibilityLabel(L("Đổi đường đua · \(circuit.name)", "Switch circuit · \(circuit.name)"))
    }
}

struct CircuitPicker: View {
    @ObservedObject var selection: RacingCircuitSelection
    let close: () -> Void

    var body: some View {
        VStack(spacing: 5) {
            Button {
                selection.randomize()
                close()
            } label: {
                Label(L("Chọn chặng ngẫu nhiên", "Random circuit"), systemImage: "shuffle")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Racing.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(RacingCircuit.season) { circuit in
                            circuitRow(circuit).id(circuit.id)
                        }
                    }
                }
                .onAppear { if let id = selection.current?.id { reader.scrollTo(id, anchor: .center) } }
            }
            .frame(height: 252)
        }
        .padding(6)
        .frame(width: 245)
        .background(Racing.graphite, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.17)))
        .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
        .environment(\.colorScheme, .dark)
    }

    private func circuitRow(_ circuit: RacingCircuit) -> some View {
        let selected = selection.current?.id == circuit.id
        return Button {
            selection.select(circuit)
            close()
        } label: {
            HStack(spacing: 7) {
                Text(String(format: "%02d", circuit.round))
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(selected ? Racing.accent : Racing.silver)
                    .frame(width: 18)
                Canvas { context, size in
                    let projection = circuit.route.projection(in: size, inset: 2)
                    context.stroke(circuit.route.outline(using: projection),
                                   with: .color(selected ? Racing.accent : Racing.silver), lineWidth: 1.2)
                }
                .frame(width: 29, height: 22)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(circuit.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                    Text(circuit.race).font(.system(size: 9, weight: .medium)).foregroundStyle(Racing.silver)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Racing.accent)
                }
            }
            .padding(.horizontal, 5)
            .frame(height: 32)
            .background(selected ? Racing.accent.opacity(0.16) : .white.opacity(0.035), in: RoundedRectangle(cornerRadius: 4))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
