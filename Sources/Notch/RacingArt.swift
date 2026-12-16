import SwiftUI

/// Bản vẽ vector dùng chung trên màn hình Retina và ở kích thước notch thu gọn.
private struct PitDrawing {
    var ctx: GraphicsContext
    let team: Color
    let dark = Color(red: 0.035, green: 0.043, blue: 0.065)
    let metal = Color(red: 0.67, green: 0.73, blue: 0.82)
    let glass = Color(red: 0.21, green: 0.85, blue: 1)

    init(_ context: GraphicsContext, size: CGSize, width: CGFloat = 24, height: CGFloat = 24, team: Color) {
        ctx = context
        self.team = team
        let scale = min(size.width / width, size.height / height)
        ctx.translateBy(x: (size.width - width * scale) / 2, y: (size.height - height * scale) / 2)
        ctx.scaleBy(x: scale, y: scale)
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat, _ color: Color) {
        ctx.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius), with: .color(color))
    }

    func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        ctx.fill(Path(ellipseIn: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r)), with: .color(color))
    }

    func path(_ points: [CGFloat]) -> Path {
        Path { p in
            p.move(to: CGPoint(x: points[0], y: points[1]))
            for i in stride(from: 2, to: points.count, by: 2) {
                p.addLine(to: CGPoint(x: points[i], y: points[i+1]))
            }
        }
    }

    func fill(_ color: Color, _ points: [CGFloat]) {
        ctx.fill(path(points), with: .color(color))
    }

    func line(_ color: Color, _ width: CGFloat, _ points: [CGFloat]) {
        ctx.stroke(path(points), with: .color(color),
                   style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    func flag(base: Color? = nil, alternate: Color = .white) {
        line(metal, 2, [3,22,5,3])
        for row in 0..<3 {
            for col in 0..<5 {
                let x = CGFloat(5 + 3*col) - CGFloat(row) * 0.35
                let y = CGFloat(3 + 3*row) + (col >= 2 ? 2 : 0)
                let shade = (row + col).isMultiple(of: 2) ? alternate : base ?? team
                fill(shade, [x,y,x+3.2,y,x+2.85,y+3.15,x-0.35,y+3.15])
            }
        }
    }
}

/// Biểu tượng vẽ trên lưới 24 điểm, giữ màu sơn của đội đang chọn.
struct PitIcon: View {
    enum Kind {
        case helmet, radio, garage, camera, dial, wheel, cup, flag, stopwatch, folder, chat, crew
        case speaker, mic, lamp, keyboard, sleep, lyrics, signal, charge, power, qr, shield, flip
        case question, clipboard, terminal
        case paint, bell, paw, faceID, portal, inspect, open, share, phone, trash
        init?(symbol: String) {
            switch symbol {
            case "music.note": self = .helmet
            case "headphones": self = .radio
            case "speaker.wave.1.fill", "speaker.wave.2.fill", "speaker.wave.3.fill", "speaker.wave.2",
                 "speaker.slash", "speaker.slash.fill": self = .speaker
            case "mic", "mic.fill", "mic.slash.fill": self = .mic
            case "tray.full.fill", "tray.full", "tray.and.arrow.down": self = .garage
            case "camera", "camera.fill", "video.fill", "camera.viewfinder", "camera.badge.ellipsis": self = .camera
            case "cpu", "gauge.with.dots.needle.33percent", "gauge.with.dots.needle.67percent": self = .dial
            case "gearshape", "gearshape.fill": self = .wheel
            case "cup.and.saucer", "cup.and.saucer.fill": self = .cup
            case "calendar", "calendar.badge.plus", "flag.checkered": self = .flag
            case "timer", "clock": self = .stopwatch
            case "folder": self = .folder
            case "text.bubble", "text.bubble.fill": self = .chat
            case "person.2", "person.2.fill": self = .crew
            case "lightbulb", "lightbulb.fill", "sun.min.fill", "sun.max", "sun.max.fill": self = .lamp
            case "light.min", "light.max", "keyboard": self = .keyboard
            case "moon.zzz", "moon.zzz.fill": self = .sleep
            case "quote.bubble", "quote.bubble.fill": self = .lyrics
            case "dot.radiowaves.left.and.right", "dot.radiowaves.up.forward",
                 "antenna.radiowaves.left.and.right": self = .signal
            case "bolt.fill": self = .charge
            case "power": self = .power
            case "qrcode": self = .qr
            case "lock.fill", "lock.shield", "lock.shield.fill": self = .shield
            case "arrow.left.and.right.righttriangle.left.righttriangle.right": self = .flip
            case "questionmark.bubble.fill": self = .question
            case "list.bullet.clipboard.fill": self = .clipboard
            case "terminal", "terminal.fill": self = .terminal
            case "flag.pattern.checkered", "paintbrush", "paintpalette.fill": self = .paint
            case "bell", "bell.badge", "bell.badge.fill": self = .bell
            case "pawprint", "pawprint.fill": self = .paw
            case "faceid": self = .faceID
            case "paperplane.fill": self = .portal
            case "eye": self = .inspect
            case "arrow.up.forward.app": self = .open
            case "square.and.arrow.up": self = .share
            case "iphone", "iphone.and.arrow.forward": self = .phone
            case "trash": self = .trash
            default: return nil
            }
        }
    }

    let kind: Kind
    var side: CGFloat = 18
    var level: Double = 0.73
    var tint: Color = Racing.accent
    var muted = false
    var active = true

    var body: some View {
        Canvas { context, size in
            let d = PitDrawing(context, size: size, team: tint)
            let ink = d.dark, alloy = d.metal, ice = d.glass
            switch kind {
            case .helmet:
                d.dot(11,12,10,.white)
                d.fill(.white,[4,13,20,10,23,19,13,22,3,19])
                d.fill(tint,[1,12,6,6,16,3,19,6,10,8,4,15,20,17,21,19,12,21,2,17])
                d.fill(ink,[9,9,21,8,22,15,13,15,9,13])
                d.fill(ice,[13,10,21,9,20,12,15,12])
                d.dot(8,12,3.1,ink)
                d.dot(8,12,1.5,alloy)
                d.line(ink,1.5,[15,18,19,17])
            case .crew:
                // Hai mũ lệch nhau, viền tối tách người phía trước ở cỡ 18 pt.
                d.box(12,3,11,11,5,.white)
                d.box(13,7,9,4,2,ink)
                d.box(15,7.5,5,1.5,0.75,ice)
                d.fill(.white,[11,20,12,16,16,15,20,15,23,17,24,20])
                d.box(1,3,15,16,7,ink)
                d.box(2.5,4.5,12,12,5.5,tint)
                d.box(3.5,9,10,4.5,2,ink)
                d.box(5,9.5,6,1.5,0.75,ice)
                d.fill(ink,[0,22,0,19,4,16,13,16,18,19,19,22])
                d.fill(tint,[0,22,1,19,5,17.5,12,17.5,16,19,17,22])
                d.fill(.white,[6,17.5,11,17.5,9.5,21,7.5,21])
            case .radio:
                d.line(.white,2.5,[3,14,3,9,6,4,10,2.5,14,2.5,18,4,21,9,21,14])
                d.box(1,9,6,10,2,tint)
                d.box(17,9,6,10,2,tint)
                d.line(.white,1.7,[20,17,18,21,12,21])
                d.box(9,19,6,4,2,alloy)
                for (x,h) in [(9,4),(12,9),(15,6)] {
                    d.box(CGFloat(x)-0.8,12-CGFloat(h)/2,1.6,CGFloat(h),0.6,ice)
                }
            case .garage:
                d.fill(alloy,[1,21,1,6,12,2,23,6,23,21,20,21,20,9,4,9,4,21])
                d.fill(tint,[0,6,12,1,24,6,24,8,12,4,0,8])
                d.box(5,18,14,3,1,.white)
                d.line(tint,2.6,[12,8,12,15])
                d.line(tint,2.6,[8,12,12,16,16,12])
            case .camera:
                d.box(1,4,22,15,3,.white)
                d.box(2,8,7,10,1,tint)
                d.dot(5,6.5,1.4,.red)
                d.dot(15,11.5,6,ink)
                d.dot(15,11.5,4,ice)
                d.dot(15,11.5,2.6,ink)
                d.dot(16,10,1,.white)
                d.box(8,19,8,3,1,alloy)
            case .dial:
                for i in 0..<9 {
                    let a = CGFloat(i) * .pi * 1.5 / 8 + .pi * 0.75
                    d.line(i < 5 ? alloy : i < 7 ? tint : .red, 2.4,
                           [12+7*cos(a),14+7*sin(a),12+10*cos(a),14+10*sin(a)])
                }
                let angle = .pi*(0.75+1.5*min(1,max(0,level)))
                d.line(.white,2.1,[12,14,12+CGFloat(8*cos(angle)),14+CGFloat(8*sin(angle))])
                d.dot(12,14,2.6,tint)
            case .wheel:
                d.fill(alloy,[1,6,5,3,19,3,23,6,23,17,19,21,5,21,1,17])
                d.box(3,6,18,12,3,ink)
                d.box(7,4,10,2,1,tint)
                d.box(8,8,8,5,1,ice)
                for x in [5,19] as [CGFloat] {
                    d.dot(x,9,1.5,.red)
                    d.dot(x,14,1.5,.yellow)
                }
                d.dot(12,16,2,tint)
            case .cup:
                d.box(13,8,9,9,4,alloy)
                d.box(14,10,6,5,2,ink)
                d.box(2,7,15,13,4,.white)
                d.box(2,11,15,5,0,tint)
                d.line(alloy,2,[2,22,19,22])
                for x in [6,11] as [CGFloat] { d.line(tint,1.6,[x,5,x-1,3,x,1]) }
            case .flag: d.flag()
            case .stopwatch:
                d.box(9,1,6,3,1,tint)
                d.dot(12,14,9,.white)
                d.dot(12,14,7,ink)
                d.line(tint,2,[12,8,12,14,16,16])
            case .speaker:
                d.fill(.white,[1,8,6,8,12,3,12,21,6,16,1,16])
                d.box(1,9,5,6,1,tint)
                if !muted {
                    d.line(tint,2,[15,8,17,12,15,16])
                    d.line(ice,2,[19,5,22,9,22,15,19,19])
                }
            case .mic:
                d.line(alloy,2,[5,11,5,15,8,18,16,18,19,15,19,11])
                d.box(8,2,8,13,4,tint)
                for y in [5,8,11] as [CGFloat] { d.box(10,y,4,1.2,0.6,ink) }
                d.line(.white,2,[12,18,12,22])
                d.box(8,21,8,2,1,.white)
            case .lamp:
                d.fill(alloy,[1,5,14,7,14,17,1,19])
                d.box(2,8,10,8,1,ink)
                d.box(8,7,5,10,2,active ? tint : alloy)
                let beam = active ? Color.yellow : Color(white: 0.60)
                d.line(beam,1.8,[17,7,22,4])
                d.line(beam,1.8,[17,12,23,12])
                d.line(beam,1.8,[17,17,22,20])
            case .keyboard:
                d.box(1,7,22,15,3,alloy)
                d.box(2,8,20,13,2,ink)
                for x in [5,9,13,17] as [CGFloat] {
                    d.box(x,11,2,2,0.4,.white)
                    d.box(x,15,2,2,0.4,tint)
                }
                d.box(8,18,8,1.5,0.6,ice)
                d.line(tint,1.5,[7,4,6,2])
                d.line(tint,1.5,[12,4,12,1])
                d.line(tint,1.5,[17,4,18,2])
            case .sleep:
                let moon = Path { p in
                    p.move(to: CGPoint(x: 11, y: 3))
                    p.addQuadCurve(to: CGPoint(x: 20, y: 14), control: CGPoint(x: 5, y: 16))
                    p.addQuadCurve(to: CGPoint(x: 4, y: 19), control: CGPoint(x: 15, y: 27))
                    p.addQuadCurve(to: CGPoint(x: 11, y: 3), control: CGPoint(x: -3, y: 10))
                }
                d.ctx.fill(moon, with: .color(active ? tint : alloy))
                d.box(16,3,5,2,1,active ? .yellow : .white)
                d.box(18,8,4,2,1,active ? .yellow : .white)
            case .lyrics:
                d.box(1,3,22,15,4,tint)
                d.fill(tint,[5,17,5,22,11,17])
                d.box(5,7,6,6,1,ink)
                d.box(13,7,6,6,1,ink)
                d.fill(.white,[7,11,10,11,8,15,6,15])
                d.fill(.white,[15,11,18,11,16,15,14,15])
            case .signal:
                d.line(alloy,1.8,[7,4,4,7,3,11,4,15,7,18])
                d.line(alloy,1.8,[17,4,20,7,21,11,20,15,17,18])
                d.line(tint,2,[10,7,8,9,8,13,10,15])
                d.line(tint,2,[14,7,16,9,16,13,14,15])
                d.dot(12,11,2.2,ice)
                d.box(9,20,6,2,1,tint)
            case .charge:
                d.box(2,6,18,12,2,alloy)
                d.box(3.5,7.5,15,9,1,ink)
                d.box(20,10,2.5,4,0.8,alloy)
                d.fill(.green,[13,2,6,13,11,13,10,22,17,10,12,10])
            case .power:
                d.line(alloy,2.5,[7,5,3,9,3,16,7,21,17,21,21,16,21,9,17,5])
                d.line(Racing.red,3,[12,2,12,11])
            case .qr:
                for (x,y) in [(2.0,2.0),(14,2),(2,14)] {
                    d.box(x,y,8,8,1,.white)
                    d.box(x+2,y+2,4,4,0.5,ink)
                }
                for (x,y) in [(12.0,12.0),(16,15),(20,15),(13,19),(19,20)] {
                    d.box(x,y,2.5,2.5,0.35,tint)
                }
            case .shield:
                d.fill(alloy,[12,1,22,5,21,16,12,23,3,16,2,5])
                d.fill(ink,[12,4,19,7,18,15,12,19,6,15,5,7])
                d.line(.white,1.8,[9,11,9,8,11,6,13,6,15,8,15,11])
                d.box(7,10,10,7,2,tint)
                d.dot(12,13.5,1.2,ink)
            case .flip:
                d.line(alloy,1.3,[12,2,12,22])
                d.fill(tint,[2,18,10,18,10,6])
                d.fill(ice,[22,18,14,18,14,6])
            case .question:
                d.box(1,3,22,15,4,.white)
                d.fill(.white,[5,17,5,22,12,17])
                d.line(ink,2.3,[9,8,11,6,15,6,16,8,12,11,12,12])
                d.dot(12,15,1.3,tint)
            case .clipboard:
                d.box(3,4,18,19,2,alloy)
                d.box(5,6,14,15,1,ink)
                d.box(8,2,8,5,1,tint)
                for y in [10,14,18] as [CGFloat] {
                    d.box(7,y,2,2,0.4,tint)
                    d.box(11,y,6,1.6,0.6,.white)
                }
            case .terminal:
                d.box(1,3,22,18,3,alloy)
                d.box(2.5,5,19,14.5,2,ink)
                d.line(tint,2,[6,9,10,12,6,15])
                d.line(ice,1.8,[12,15,17,15])
            case .paint:
                d.fill(.white,[1,18,5,5,21,5,23,8,19,21,3,21])
                d.fill(tint,[2,17,6,6,12,6,8,21,3,21])
                d.fill(ink,[11,21,15,5,18,5,14,21])
            case .bell:
                d.fill(.white,[1,18,5,15,5,9,7,5,12,3,17,5,19,9,19,15,23,18])
                d.box(3,17,18,2.5,1,tint)
                d.dot(12,21,1.9,alloy)
                d.dot(19,5,3.3,ink)
                d.dot(19,5,2.1,Racing.red)
            case .paw:
                for (x,y) in [(4.0,9.0),(9,5),(15,5),(20,9)] {
                    d.dot(x,y,2.6,.white)
                }
                d.fill(tint,[3,19,4,15,8,12,16,12,20,15,21,19,18,22,12,20,6,22])
                d.line(.white,1.25,[10,13,8,19])
            case .faceID:
                for (x,y) in [(2.0,2.0),(22,2),(2,22),(22,22)] {
                    let dx = x < 12 ? 4.0 : -4.0
                    let dy = y < 12 ? 4.0 : -4.0
                    d.line(ice,1.8,[x,y+dy,x,y,x+dx,y])
                }
                d.box(5,5,14,15,5,tint)
                d.box(5,9,14,6,2,ink)
                d.box(8,11,2,2,0.6,.white)
                d.box(14,11,2,2,0.6,.white)
            case .portal:
                d.fill(.white,[1,8,23,2,18,21,12,15,8,19,8,12])
                d.fill(tint,[8,12,21,4,11,14,8,19])
                d.line(ice,1.8,[2,15,5,15])
                d.line(ice,1.8,[1,20,5,20])
            case .inspect:
                d.fill(alloy,[0,12,5,7,10,5,14,5,19,7,24,12,19,17,14,19,10,19,5,17])
                d.dot(12,12,5.8,ink)
                d.dot(12,12,4.4,tint)
                d.dot(12,12,2.4,ink)
                d.dot(13.5,10.5,1,.white)
            case .open, .share:
                d.line(alloy,2,[6,9,4,9,4,21,20,21,20,9,18,9])
                if kind == .open {
                    d.line(tint,2.5,[9,15,20,4,14,4])
                    d.line(tint,2.5,[20,4,20,10])
                } else {
                    d.line(tint,2.5,[12,15,12,3,7,8])
                    d.line(tint,2.5,[12,3,17,8])
                }
            case .phone:
                d.box(5,1,14,22,3,alloy)
                d.box(6.5,2.5,11,19,2,ink)
                d.box(10,3,4,1.5,0.7,.white)
                d.line(tint,2,[8,12,15,12,12,9])
                d.line(tint,2,[15,12,12,15])
                d.box(10,19,4,1,0.5,.white)
            case .trash:
                d.fill(alloy,[5,7,19,7,17,22,7,22])
                d.box(3,5,18,2.5,1,Racing.red)
                d.box(9,2,6,2.5,1,alloy)
                for x in [9,12,15] as [CGFloat] { d.line(ink,1.4,[x,10,x,19]) }
            case .folder, .chat:
                if kind == .folder {
                    d.fill(alloy,[2,18,2,4,10,4,12,7,22,7,22,18])
                    d.fill(tint,[1,9,23,9,20,20,4,20])
                    d.line(ink,2,[12,13,17,13])
                } else {
                    d.box(1,3,22,15,4,.white)
                    d.fill(.white,[5,17,5,23,12,17])
                    for x in [7,12,17] as [CGFloat] { d.dot(x,10,2,x == 12 ? ink : tint) }
                }
            }
            if muted {
                d.line(ink,4,[3,3,21,21])
                d.line(Racing.red,2.2,[3,3,21,21])
            }
        }.frame(width: side, height: side)
    }
}

/// Giữ biểu tượng hệ thống cho các lệnh chung và icon do app khác cung cấp.
struct RacingSymbol: View {
    let symbol: String
    var side: CGFloat = 18
    var dot: Color? = nil

    var body: some View {
        if Theme.isF1, let kind = PitIcon.Kind(symbol: symbol) {
            PitIcon(kind: kind, side: side, muted: symbol.contains(".slash"),
                    active: symbol != "moon.zzz" && symbol != "lightbulb" && symbol != "sun.min.fill")
        } else {
            AppSymbol(name: symbol, dot: dot)
        }
    }
}

/// Ô nền than để icon màu đội có cùng độ tương phản trên cửa sổ sáng và tối.
struct RacingIconBadge: View {
    let symbol: String
    let side: CGFloat

    var body: some View {
        RacingSymbol(symbol: symbol, side: side * 0.7, dot: ChirpMark.yellow)
            .font(.system(size: side * 0.53, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: side, height: side)
            .background(Racing.graphite, in: RoundedRectangle(cornerRadius: side * 0.2))
    }
}

/// Biên dạng lẫy chuyển số và ô số trên bảng thời gian.
struct PitPlate: Shape {
    var rake: CGFloat = 4
    func path(in r: CGRect) -> Path {
        let x = min(r.width/3, rake)
        return Path { p in
            p.move(to: CGPoint(x: x, y: 0))
            p.addLine(to: CGPoint(x: r.width, y: 0))
            p.addLine(to: CGPoint(x: r.width-x, y: r.height))
            p.addLine(to: CGPoint(x: 0, y: r.height))
            p.closeSubpath()
        }
    }
}

enum RaceControlFlag {
    case caution, finish, stopped

    static func forAlert(_ alert: NotchAlert) -> Self? {
        switch alert.kind {
        case .lowBattery, .networkLost, .permissionLost, .automationDenied:
            return .caution
        case .focusEnded where alert.icon == .symbol("tray.full") || alert.nextStint:
            return nil
        case .focusEnded, .batteryFull:
            return .finish
        case .push where alert.tone == .red:
            return .stopped
        case .push where alert.tone == .yellow:
            return .caution
        case .push where alert.liveEnded || alert.progress == 1:
            return .finish
        default:
            return nil
        }
    }

    var color: Color { self == .stopped ? Racing.red : self == .caution ? Color(red: 1, green: 0.81, blue: 0.2) : .white }
    var title: String {
        self == .stopped ? L("Cờ đỏ", "Red flag") : self == .caution ? L("Cờ vàng", "Yellow flag") : L("Cờ về đích", "Chequered flag")
    }
}

struct RaceControlGlyph: View {
    let flag: RaceControlFlag
    let side: CGFloat

    var body: some View {
        Canvas { context, size in
            let drawing = PitDrawing(context, size: size, team: flag.color)
            if flag != .finish {
                drawing.flag(base: flag.color.opacity(0.82), alternate: flag.color)
            } else {
                drawing.flag(base: .black)
            }
        }
        .frame(width: side, height: side)
        .accessibilityLabel(flag.title)
    }
}

struct PitLaneEntrance: View {
    let targeted: Bool
    let large: Bool
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var openness = State(initialValue: 0.0)

    var body: some View {
        PitLaneDrawing(openness: openness.wrappedValue, tint: tint)
            .frame(width: large ? 186 : 122, height: large ? 96 : 64)
            .accessibilityHidden(true)
            .onChange(of: targeted, initial: true) { _, targeted in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) {
                    openness.wrappedValue = targeted ? 1 : 0
                }
            }
    }
}

/// Dãy gara, khu thao tác và làn chạy nằm song song, nhìn từ phía tường pit.
private struct PitLaneDrawing: View, Animatable {
    var openness: Double
    let tint: Color
    var animatableData: Double {
        get { openness }
        set { openness = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let d = PitDrawing(context, size: size, width: 132, height: 70, team: tint)
            let concrete = Color(red: 0.36, green: 0.39, blue: 0.43)
            let asphalt = Color(red: 0.14, green: 0.16, blue: 0.2)
            // Khu thao tác trước cửa gara, làn chạy và tường pit.
            d.box(3,39,126,14,1,concrete)
            d.box(3,53,126,13,0,asphalt)
            d.box(3,66,126,3,0,d.metal.opacity(0.45))
            d.line(.white.opacity(0.78), 1.15, [4,53,128,53])
            d.fill(.white.opacity(0.8), [100,58,113,58,113,56,119,59,113,62,113,60,100,60])
            d.line(.white.opacity(0.7), 1, [47,48,47,44,52,44])
            d.line(.white.opacity(0.7), 1, [85,48,85,44,80,44])
            d.box(53,49,26,1,0,tint.opacity(0.65))

            // Khối gara liền nhau với mái bằng và mặt tiền lùi dưới dầm.
            d.fill(Color(red: 0.55, green: 0.59, blue: 0.64), [3,11,12,3,121,3,129,11])
            d.box(3,11,126,29,0,Color(red: 0.23, green: 0.26, blue: 0.31))
            for (index, x) in ([9, 49, 89] as [CGFloat]).enumerated() {
                let selected = index == 1
                d.box(x,13,34,3,0,selected ? tint : d.metal.opacity(0.55))
                d.box(x,17,34,22,0,d.dark)
                if selected {
                    d.box(x + 3,18.5,28,2,0.5,.white.opacity(0.75))
                    d.line(tint.opacity(openness), 2, [66,22,66,33,61,28])
                    d.line(tint.opacity(openness), 2, [66,33,71,28])
                }
                var shutter = d
                shutter.ctx.clip(to: Path(CGRect(x: x, y: 17, width: 34, height: 22)))
                let y = 17 - (selected ? openness * 22 : 0)
                shutter.box(x,y,34,22,0,d.metal.opacity(selected ? 0.82 : 0.55))
                for delta in [4.0, 8, 12, 16] {
                    shutter.box(x,y+delta,34,0.85,0,d.dark.opacity(0.55))
                }
            }
        }
    }
}

/// Xe chỉ vị trí đang nghe. Dùng hình chiếu ngang để đọc được trên cánh notch.
struct LapCar: View {
    var braking = false

    var body: some View {
        let team = Racing.accent
        Canvas { context, size in
            let d = PitDrawing(context, size: size, width: 76, height: 24, team: team)
            d.fill(team,[1,2,13,2,12,6,8,7,10,16,5,16])
            d.fill(d.metal,[5,15,14,14,33,9,46,10,70,16,76,16,75,20,6,20])
            d.fill(team,[9,14,19,10,29,3,34,3,38,10,50,10,69,16,45,16,38,19,11,19])
            d.fill(d.dark,[18,16,34,12,44,12,37,16])
            d.line(.white,1.5,[23,10,31,5,33,5])
            d.dot(40,7,3,.yellow)
            d.line(d.dark,2.4,[37,7,43,6,47,10])
            d.line(team,3,[69,18,75,18])
            for x in [14,58] as [CGFloat] {
                d.dot(x,16,8,d.dark)
                d.dot(x,16,6.7,.white)
                d.dot(x,16,5.5,.black)
                d.dot(x,16,2.3,d.metal)
            }
            if braking {
                d.box(0,12,6,6,2,.red)
                d.box(1,13,4,4,1,Color(red: 1, green: 0.6, blue: 0.5))
            }
        }
        .aspectRatio(76/24, contentMode: .fit)
        .shadow(color: .black, radius: 1, y: 1)
        .accessibilityHidden(true)
    }
}

/// Sàn phản chiếu và dải đèn của gara, dùng cùng màu sơn với xe trên cánh.
struct RacingGarage: View {
    var body: some View {
        let team = Racing.accent
        return ZStack {
            LinearGradient(colors: [Color(white: 0.22), Racing.graphite, .black],
                           startPoint: .top, endPoint: .bottom)
            Canvas { ctx, size in
                let d = PitDrawing(ctx, size: size, width: 300, height: 128, team: team)
                d.box(0,0,300,79,0,d.dark)
                d.box(30,5,240,68,2,Color(white: 0.16))
                for i in 0..<8 { d.box(31,CGFloat(i * 8 + 7),238,1,0,.black.opacity(0.44)) }
                for x in [6,271] as [CGFloat] {
                    d.box(x,8,23,69,1,Racing.graphite)
                    d.box(x+2,13,19,3,1,team)
                    for i in 0..<4 { d.box(x+3,CGFloat(i*9+36),17,6,1,.black.opacity(0.75)) }
                }
                for x in [46,127,208] as [CGFloat] {
                    d.box(x,6,46,2.5,1,.white.opacity(0.94))
                    d.fill(.white.opacity(0.055),[x,9,x+46,9,x+69,74,x-23,74])
                }
                d.box(0,76,300,2,0,team)
                d.line(team.opacity(0.6),2,[45,80,5,126])
                d.line(team.opacity(0.6),2,[255,80,295,126])
            }
            GeometryReader { proxy in
                let height = min(proxy.size.height, proxy.size.width * 128 / 300)
                let side = height * 0.46
                VStack(spacing: 0) {
                    LapCar().frame(height: side)
                    LapCar().frame(height: side).scaleEffect(x: 1, y: -1)
                        .mask(LinearGradient(colors: [.white.opacity(0.32), .clear, .clear],
                                             startPoint: .top, endPoint: .bottom))
                }
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2 + height * 0.115)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Xe nhìn từ trên xuống để vẫn đọc được dáng xe khi xoay qua các góc cua.
enum RacingMapCar {
    static func draw(in context: GraphicsContext, center: CGPoint, heading: Angle, tint: Color) {
        var rotated = context
        rotated.translateBy(x: center.x, y: center.y)
        rotated.rotate(by: heading)
        rotated.translateBy(x: -12, y: -7)
        rotated.addFilter(.shadow(color: .black.opacity(0.85), radius: 1, x: 0, y: 0))
        let car = PitDrawing(rotated, size: CGSize(width: 24, height: 14), width: 24, height: 14, team: tint)

        for x in [3.5, 16.5] as [CGFloat] {
            car.box(x + 1.9, 2.5, 1.1, 9, 0.4, car.metal)
            for y in [0.9, 9.2] as [CGFloat] {
                car.box(x, y, 4.8, 3.9, 1, car.metal.opacity(0.88))
                car.box(x + 0.5, y + 0.5, 3.8, 2.9, 0.7, car.dark)
            }
        }
        car.fill(car.dark, [1,4,6,4,9,2.9,14,3.9,18,5.2,23,5.2,23,8.8,18,8.8,14,10.1,9,11.1,6,10,1,10])
        car.fill(tint, [2,5,6,5,9,3.7,13,4.2,17,5.6,22.8,6.1,22.8,7.9,17,8.4,13,9.8,9,10.3,6,9,2,9])
        car.box(0.8, 1.5, 2.8, 11, 0.7, tint)
        car.box(21, 1.6, 2.7, 10.8, 0.7, tint)
        car.box(10.1, 5.2, 4.7, 3.6, 1.3, car.dark)
        car.line(.white.opacity(0.88), 0.8, [15.6,7,20.4,7])
    }
}

/// Sơ đồ xe nhìn từ trên xuống, đối xứng qua trục dọc.
struct TelemetryCar: View {
    enum Part { case cpu, memory, disk, battery, network, thermal }
    let snapshot: SystemStats.Snapshot
    let highlighted: Part?
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var flash = State(initialValue: false)
    private var pulse = State(initialValue: false)

    private var warning: Bool {
        snapshot.thermal == .critical || snapshot.thermal == .serious ||
        (!snapshot.batteryOnAC && (snapshot.batteryPercent ?? 100) <= 20) || disk >= 0.9
    }
    private var disk: Double {
        guard let total = snapshot.diskTotal, total > 0, let free = snapshot.diskFree else { return 0 }
        return 1 - Double(free) / Double(total)
    }
    private var traffic: Double { (snapshot.up ?? 0) + (snapshot.down ?? 0) }
    private var thermal: Color {
        switch snapshot.thermal {
        case .fair: return SystemPalette.warm
        case .serious: return SystemPalette.hotter
        case .critical: return SystemPalette.hot
        default: return SystemPalette.cpu
        }
    }

    var body: some View {
        let still = reduce || ProcessInfo.processInfo.isLowPowerModeEnabled
        return chassis
            .task(id: warning) {
                flash.wrappedValue = false
                guard warning, !still else { return }
                for _ in 0..<4 {
                    flash.wrappedValue.toggle()
                    try? await Task.sleep(for: .milliseconds(175))
                    if Task.isCancelled { return }
                }
            }
            .task(id: traffic) {
                pulse.wrappedValue = false
                guard traffic > 0, !still else { return }
                pulse.wrappedValue = true
                try? await Task.sleep(for: .milliseconds(260))
                if !Task.isCancelled { pulse.wrappedValue = false }
            }
    }

    private var chassis: some View {
        let team = Racing.accent
        let ink = Racing.ink
        let number = String(Racing.driver.id)
        return Canvas { context, size in
            let panel = PitDrawing(context, size: size, width: 152, height: 144, team: team)
            var drawing = panel
            if highlighted != nil { drawing.ctx.opacity = 0.35 }
            for mirror in [false,true] {
                var d = drawing
                d.ctx.translateBy(x: 76, y: 0)
                if mirror { d.ctx.scaleBy(x: -1, y: 1) }
                let carbon = Color(white: 0.18)
                // Cánh gió, hệ thống treo và lốp.
                d.fill(carbon,[-0.5,4,28,7,28,16,8,14,0,15])
                d.line(team,2,[0,4,28,7,28,15])
                d.line(d.metal,1,[0,8,25,10])
                d.line(d.metal,1,[4,11,25,13])
                for y in [29,115] as [CGFloat] {
                    d.line(d.metal,1.8,[4,y-7,21,y,5,y+8])
                    d.box(18,y-11,11,23,3,carbon)
                    d.box(20,y-11,7,23,1,.black)
                    d.box(18,y-6,11,1,0,d.metal.opacity(0.5))
                    d.box(18,y+5,11,1,0,d.metal.opacity(0.5))
                }
                d.fill(carbon,[-0.5,48,18,55,19,103,10,119,0,127])
                d.fill(team,[-0.5,3,2,4,6,45,10,53,17,58,15,77,7,101,5,119,0,132,-0.5,132])
                d.fill(.white.opacity(0.75),[0,7,1,8,3,41,1,46])
                d.fill(d.dark,[9,56,16,58,14,64,8,61])
                d.fill(d.dark,[7,78,14,68,6,103,1,117])
                d.line(d.metal,1.3,[15,80,10,101,10,108])
                d.box(8,48,7,3,1,team)
                d.fill(carbon,[-0.5,126,16,126,16,141,0,141])
                d.line(team,2,[0,139,16,139,16,127])
                d.line(d.metal,1,[0,130,14,130])
            }
            drawing.box(69,49,14,25,7,drawing.dark)
            drawing.line(drawing.metal,1.6,[70,65,70,56,76,53,82,56,82,65])
            drawing.line(drawing.metal,1.5,[76,50,76,54])
            drawing.dot(76,63,4.6,.white)
            drawing.box(72,60,8,3,1,drawing.glass)
            instruments(panel)
            panel.dot(76,134,flash.wrappedValue ? 5 : 2.3, warning ? .red : .red.opacity(0.35))
            drawing.ctx.draw(Text(number).font(.system(size: 8, weight: .black).italic()).foregroundColor(ink),
                             at: CGPoint(x:76,y:81))
        }
        .accessibilityHidden(true)
    }

    private func instruments(_ panel: PitDrawing) {
        let memory = Double(snapshot.memUsed) / Double(max(1, snapshot.memTotal))
        let charge = Double(snapshot.batteryPercent ?? 0) / 100
        let rate = min(1, log10(1 + traffic / 1000) / 5)
        func link(_ part: Part, _ color: Color, _ points: [CGFloat]) -> PitDrawing {
            var d = panel
            let active = highlighted == part
            if highlighted != nil && !active { d.ctx.opacity = 0.22 }
            d.line(color.opacity(active ? 1 : 0.5), active ? 1.8 : 0.8, points)
            d.dot(points[0], points[1], active ? 3 : 2, color)
            if active {
                d.dot(points[points.count - 2], points[points.count - 1], 9, color.opacity(0.35))
            }
            return d
        }
        let cpu = link(.cpu, SystemPalette.cpu, [1,26,30,26,39,35,39,83,57,101,76,101])
        cpu.box(70,94,12,16,3,SystemPalette.cpu.opacity(0.15 + (snapshot.cpu ?? 0) * 0.85))
        let ram = link(.memory, SystemPalette.memory, [1,72,45,72,51,78,58,78])
        let diskTint = disk >= 0.9 ? SystemPalette.hot : SystemPalette.disk
        let storage = link(.disk, diskTint, [1,118,33,118,45,130,58,130])
        let batteryTint = (snapshot.batteryPercent ?? 100) <= 20 && !snapshot.batteryOnAC ? SystemPalette.hot : SystemPalette.battery
        let ers = link(.battery, batteryTint, [151,26,113,26,104,17,84,17,76,25])
        for i in 0..<8 {
            let threshold = Double(i) / 8
            ram.box(56, 87 - CGFloat(i)*3, 5, 2, 0.6, SystemPalette.memory.opacity(threshold < memory ? 1 : 0.2))
            storage.box(53 + CGFloat(i)*2.2, 130, 1.6, 5, 0.4, diskTint.opacity(threshold < disk ? 1 : 0.2))
            ers.box(73, 39 - CGFloat(i)*3, 6, 2, 0.6, batteryTint.opacity(threshold < charge ? 1 : 0.15))
        }
        let antenna = link(.network, SystemPalette.network, [151,72,117,72,92,47,76,47])
        antenna.dot(76,47,2 + rate*3,SystemPalette.network.opacity(traffic > 0 ? 1 : 0.3))
        if pulse.wrappedValue { antenna.dot(76,47,5 + rate*6,SystemPalette.network.opacity(0.35)) }
        let cooling = link(.thermal, thermal, [151,118,119,118,111,110,111,91,94,78])
        for i in 0..<5 { cooling.box(91, 69 + CGFloat(i)*4, 6, 2.5, 0.6, thermal) }
    }
}
