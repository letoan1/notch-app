import SwiftUI

// Chuyển động mở bảng tên theo số xe. Các cue là đồ họa của Roost, lấy ý tưởng từ đường đua.
enum RacingDriverIntro: Int, CaseIterable {
    case launch = 81, startingLights = 1
    case telemetry = 63, chicane = 12
    case apex = 16, hammer = 44
    case slipstream = 3, limiter = 6
    case crest = 10, switchback = 43
    case undercut = 14, spray = 18
    case torque = 5, sparks = 27
    case parallel = 11, downshift = 77
    case photoFinish = 31, pitBox = 87
    case steering = 41, lockup = 30
    case redline = 55, sectors = 23

    static let duration: TimeInterval = 1.05

    struct Pose {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rotation: Double = 0
        var scale: CGFloat = 1
        var opacity: Double = 1
        var reveal: CGFloat = 1
        var anchor: UnitPoint = .leading
    }

    func pose(at progress: CGFloat) -> Pose {
        func phase(_ start: CGFloat, _ end: CGFloat) -> CGFloat {
            Self.phase(progress, from: start, to: end)
        }

        let move = phase(0.1, 0.72)
        let tail = 1 - move
        switch self {
        case .launch:
            let travel = phase(0.08, 0.52)
            let overshoot = sin(phase(0.42, 0.78) * .pi) * 7
            return Pose(x: -92 * (1 - travel) + overshoot, opacity: phase(0.08, 0.32))
        case .startingLights:
            let release = phase(0.42, 0.69)
            return Pose(y: 24 * (1 - release), scale: 0.93 + 0.07 * release, opacity: phase(0.42, 0.57))
        case .telemetry:
            return Pose(reveal: phase(0.12, 0.68), anchor: .bottom)
        case .chicane:
            return Pose(x: -30 * tail + 25 * sin(move * 2 * .pi) * tail,
                        y: 18 * sin(move * 2 * .pi) * tail, rotation: Double(-12 * sin(move * 2 * .pi) * tail),
                        opacity: phase(0.12, 0.36))
        case .apex:
            return Pose(x: -14 * tail, y: 17 * tail, rotation: Double(-17 * tail),
                        scale: 0.84 + 0.16 * move, opacity: phase(0.08, 0.28), reveal: phase(0.1, 0.53))
        case .hammer:
            let strike = phase(0.24, 0.52)
            return Pose(y: -27 * (1 - strike) + 4 * sin(phase(0.49, 0.75) * .pi),
                        scale: 1 + 0.16 * (1 - strike), opacity: phase(0.2, 0.36))
        case .slipstream:
            let pass = phase(0.22, 0.65)
            return Pose(x: 112 * (1 - pass), rotation: Double(5 * (1 - pass)),
                        opacity: phase(0.2, 0.52), anchor: .trailing)
        case .limiter:
            let shifts = phase(0.14, 0.24) * 0.3 + phase(0.34, 0.43) * 0.25 + phase(0.52, 0.67) * 0.45
            return Pose(x: -40 * (1 - shifts), opacity: phase(0.13, 0.25), reveal: shifts)
        case .crest:
            return Pose(x: -32 * tail, y: -24 * sin(move * .pi) * tail,
                        rotation: Double(-9 * tail), opacity: phase(0.1, 0.27))
        case .switchback:
            let outward = sin(phase(0.08, 0.61) * .pi)
            return Pose(x: 50 * outward - 15 * tail, y: -17 * outward,
                        rotation: Double(10 * outward), opacity: phase(0.06, 0.26))
        case .undercut:
            return Pose(x: -46 * (1 - phase(0.16, 0.68)), y: 16 * (1 - phase(0.38, 0.72)),
                        opacity: phase(0.14, 0.44), reveal: phase(0.18, 0.7), anchor: .bottom)
        case .spray:
            return Pose(y: -13 * (1 - phase(0.17, 0.53)), scale: 0.87 + 0.13 * move,
                        opacity: phase(0.13, 0.52), reveal: phase(0.1, 0.64), anchor: .top)
        case .torque:
            return Pose(rotation: Double(-23 * tail), scale: 0.4 + 0.6 * move, opacity: phase(0.09, 0.38))
        case .sparks:
            let stop = phase(0.04, 0.44)
            return Pose(x: 72 * (1 - stop), y: 5 * sin(phase(0.37, 0.7) * .pi),
                        rotation: Double(10 * (1 - stop)), opacity: phase(0.06, 0.27))
        case .parallel:
            return Pose(x: -10 * tail, opacity: phase(0.1, 0.24), reveal: phase(0.1, 0.67), anchor: .center)
        case .downshift:
            let notch = phase(0.16, 0.33) * 0.58 + phase(0.44, 0.64) * 0.42
            return Pose(y: -29 * (1 - notch), rotation: Double(8 * (1 - notch)), opacity: phase(0.14, 0.31))
        case .photoFinish:
            return Pose(reveal: phase(0.1, 0.75))
        case .pitBox:
            return Pose(scale: 0.87 + 0.13 * phase(0.34, 0.69), opacity: phase(0.26, 0.65))
        case .steering:
            return Pose(x: -9 * tail, rotation: Double(18 * cos(move * 3 * .pi) * tail),
                        scale: 0.9 + 0.1 * move, opacity: phase(0.08, 0.3))
        case .lockup:
            let skid = phase(0.22, 0.63)
            return Pose(x: 26 * (1 - skid), y: 8 * (1 - skid), rotation: Double(-15 * (1 - skid)),
                        opacity: phase(0.17, 0.43), reveal: phase(0.16, 0.69), anchor: .trailing)
        case .redline:
            let hit = sin(phase(0.38, 0.78) * .pi)
            return Pose(y: 8 * tail, scale: 0.86 + 0.14 * move + 0.045 * hit,
                        opacity: phase(0.22, 0.44), reveal: phase(0.1, 0.62))
        case .sectors:
            return Pose(reveal: phase(0.08, 0.7), anchor: .top)
        }
    }

    func mask(in size: CGSize, pose: Pose) -> Path {
        let width = size.width
        let height = size.height
        let reveal = pose.reveal
        switch self {
        case .photoFinish:
            let columns = 10
            let cell = width / CGFloat(columns)
            return Path { path in
                for row in 0..<2 {
                    let lead = row == 0 ? reveal : max(0, reveal * 1.1 - 0.1)
                    for col in 0..<columns {
                        let fraction = min(1, max(0, lead * CGFloat(columns) - CGFloat(col)))
                        path.addRect(CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * height / 2,
                                            width: cell * fraction, height: height / 2))
                    }
                }
            }
        case .sectors:
            let cell = width / 3
            return Path { path in
                for sector in 0..<3 {
                    let fraction = min(1, max(0, reveal * 3 - CGFloat(sector)))
                    path.addRect(CGRect(x: CGFloat(sector) * cell, y: 0, width: cell, height: height * fraction))
                }
            }
        default:
            let vertical = pose.anchor == .top || pose.anchor == .bottom
            let shownWidth = width * (vertical ? 1 : reveal)
            let shownHeight = height * (vertical ? reveal : 1)
            return Path(CGRect(x: (width - shownWidth) * pose.anchor.x,
                               y: (height - shownHeight) * pose.anchor.y,
                               width: shownWidth, height: shownHeight))
        }
    }

    func draw(in context: GraphicsContext, size: CGSize, progress: CGFloat, tint: Color) {
        let p = progress
        guard p < 0.9 else { return }
        var context = context
        context.scaleBy(x: size.width / 230, y: size.height / 41)
        let ink = Cue(context: context, tint: tint, progress: p)

        switch self {
        case .launch:
            let head = -35 + 256 * Self.phase(p, from: 0.04, to: 0.6)
            for row in 0..<3 {
                let x = head - CGFloat(row) * 12
                let y = 13 + CGFloat(row) * 7
                ink.line([CGPoint(x: x - 52, y: y), CGPoint(x: x, y: y)], weight: row == 0 ? 3 : 1.5, trim: false)
            }
        case .startingLights:
            for lamp in 0..<5 {
                let x = 22 + CGFloat(lamp) * 19
                let lit = p >= 0.06 + Double(lamp) * 0.06 && p < 0.43
                let color = lit ? Racing.red : Racing.silver.opacity(0.24)
                ink.dot(x, 21, 3.8, color: color, opacity: 1 - Self.phase(p, from: 0.43, to: 0.58))
            }
        case .telemetry:
            ink.line([CGPoint(x: 0, y: 29), CGPoint(x: 24, y: 29), CGPoint(x: 34, y: 14),
                      CGPoint(x: 44, y: 32), CGPoint(x: 57, y: 9), CGPoint(x: 69, y: 25),
                      CGPoint(x: 97, y: 25), CGPoint(x: 114, y: 14), CGPoint(x: 138, y: 14)])
        case .chicane:
            let curve = Path { path in
                path.move(to: CGPoint(x: 2, y: 32))
                path.addCurve(to: CGPoint(x: 120, y: 12), control1: CGPoint(x: 60, y: -18),
                              control2: CGPoint(x: 68, y: 53))
            }
            ink.stroke(curve, weight: 3)
        case .apex:
            let curve = Path { path in
                path.move(to: CGPoint(x: 3, y: 37))
                path.addQuadCurve(to: CGPoint(x: 121, y: 6), control: CGPoint(x: 39, y: 6))
            }
            ink.stroke(curve, weight: 3)
            ink.dot(53, 13, 3, opacity: Self.phase(p, from: 0.24, to: 0.38))
        case .hammer:
            ink.line([CGPoint(x: 29, y: 0), CGPoint(x: 19, y: 19), CGPoint(x: 38, y: 16),
                      CGPoint(x: 28, y: 37)], weight: 3)
            ink.line([CGPoint(x: 50, y: 2), CGPoint(x: 41, y: 18), CGPoint(x: 57, y: 17),
                      CGPoint(x: 47, y: 39)], weight: 1.5)
        case .slipstream:
            let nose = 230 - 190 * Self.phase(p, from: 0, to: 0.56)
            for row in 0..<3 {
                let y = 9 + CGFloat(row) * 10
                ink.line([CGPoint(x: nose + 71, y: y), CGPoint(x: nose + 18, y: y),
                          CGPoint(x: nose, y: 20)], weight: 2, trim: false)
            }
        case .limiter:
            for shift in 0..<3 where p >= 0.1 + CGFloat(shift) * 0.17 {
                let x = 12 + CGFloat(shift) * 24
                ink.rect(CGRect(x: x, y: 16, width: 17, height: 9))
            }
        case .crest:
            let crest = Path { path in
                path.move(to: CGPoint(x: 0, y: 36))
                path.addQuadCurve(to: CGPoint(x: 130, y: 27), control: CGPoint(x: 65, y: -25))
            }
            ink.stroke(crest, weight: 2)
        case .switchback:
            ink.line([CGPoint(x: 3, y: 32), CGPoint(x: 61, y: 5), CGPoint(x: 108, y: 5),
                      CGPoint(x: 89, y: 21), CGPoint(x: 51, y: 22), CGPoint(x: 95, y: 36)], weight: 2.5)
        case .undercut:
            ink.line([CGPoint(x: 1, y: 14), CGPoint(x: 38, y: 14), CGPoint(x: 58, y: 32),
                      CGPoint(x: 99, y: 32), CGPoint(x: 119, y: 14), CGPoint(x: 157, y: 14)])
            ink.line([CGPoint(x: 2, y: 14), CGPoint(x: 157, y: 14)], dash: [3, 5])
        case .spray:
            for drop in 0..<8 {
                let x = 13 + CGFloat(drop) * 11
                let fall = Self.phase(p, from: CGFloat(drop % 3) * 0.048, to: 0.56)
                let y = -9 + fall * (26 + CGFloat(drop % 4) * 5)
                ink.line([CGPoint(x: x - 4, y: y - 7), CGPoint(x: x, y: y)], weight: 1.6, trim: false)
            }
        case .torque:
            ink.arc(x: 38, y: 20, radius: 14, start: -75, sweep: 275, weight: 3)
            ink.arc(x: 38, y: 20, radius: 9, start: 90, sweep: 210, weight: 1.4)
        case .sparks:
            let scatter = Self.phase(p, from: 0.22, to: 0.63)
            for spark in 0..<6 {
                let x = 43 + scatter * (14 + CGFloat(spark) * 9)
                let y = 28 + scatter * (CGFloat(spark) - 3) * 6
                ink.line([CGPoint(x: x - 5, y: y - 2), CGPoint(x: x + 3, y: y)], weight: 1.4, trim: false)
            }
        case .parallel:
            ink.line([CGPoint(x: 4, y: 11), CGPoint(x: 157, y: 11)], weight: 2.5)
            ink.line([CGPoint(x: 226, y: 30), CGPoint(x: 73, y: 30)], weight: 2.5)
        case .downshift:
            for row in 0..<2 where p >= 0.12 + CGFloat(row) * 0.23 {
                let y = 7 + CGFloat(row) * 12
                ink.line([CGPoint(x: 24, y: y), CGPoint(x: 34, y: y + 7), CGPoint(x: 44, y: y)],
                         weight: 3, trim: false)
            }
        case .photoFinish:
            let x = 220 * Self.phase(p, from: 0.08, to: 0.74)
            for row in 0..<4 {
                ink.rect(CGRect(x: x - CGFloat(row % 2) * 8, y: 3 + CGFloat(row) * 8, width: 8, height: 8))
            }
        case .pitBox:
            ink.line([CGPoint(x: 13, y: 33), CGPoint(x: 13, y: 8), CGPoint(x: 78, y: 8), CGPoint(x: 78, y: 33)], weight: 2)
            ink.line([CGPoint(x: 33, y: 33), CGPoint(x: 58, y: 33)], weight: 2.5)
        case .steering:
            let angle = Double(22 * cos(p * 4 * .pi))
            ink.arc(x: 36, y: 21, radius: 14, start: angle, sweep: 360, weight: 2)
            ink.arc(x: 36, y: 21, radius: 8, start: angle + 180, sweep: 122, weight: 2)
        case .lockup:
            ink.arc(x: 47, y: 21, radius: 13, start: -45, sweep: 305, weight: 2.8)
            ink.line([CGPoint(x: 36, y: 31), CGPoint(x: 10, y: 37)], weight: 2, dash: [4, 3], trim: false)
        case .redline:
            ink.arc(x: 41, y: 32, radius: 22, start: 200, sweep: 145, weight: 2)
            let angle = Double.pi * Double(200 + 145 * Self.phase(p, from: 0.04, to: 0.62)) / 180
            ink.line([CGPoint(x: 41, y: 32), CGPoint(x: 41 + 17 * cos(angle), y: 32 + 17 * sin(angle))],
                     weight: 2.2, trim: false)
        case .sectors:
            for sector in 0..<3 {
                let x = 8 + CGFloat(sector) * 72
                let fill = Self.phase(p, from: CGFloat(sector) * 0.16, to: 0.23 + CGFloat(sector) * 0.16)
                ink.rect(CGRect(x: x, y: 3, width: 64 * fill, height: 3))
            }
        }
    }

    private static func phase(_ value: CGFloat, from: CGFloat, to: CGFloat) -> CGFloat {
        let t = min(1, max(0, (value - from) / (to - from)))
        return t * t * (3 - 2 * t)
    }

    private struct Cue {
        let context: GraphicsContext
        let tint: Color
        let progress: CGFloat

        var fade: CGFloat { 1 - RacingDriverIntro.phase(progress, from: 0.49, to: 0.88) }

        func stroke(_ path: Path, weight: CGFloat = 2, dash: [CGFloat] = [], trim: Bool = true) {
            let end = trim ? RacingDriverIntro.phase(progress, from: 0.03, to: 0.59) : 1
            context.stroke(end < 1 ? path.trimmedPath(from: 0, to: end) : path,
                           with: .color(tint.opacity(0.88 * fade)),
                           style: StrokeStyle(lineWidth: weight, lineCap: .round, lineJoin: .round, dash: dash))
        }

        func line(_ points: [CGPoint], weight: CGFloat = 2, dash: [CGFloat] = [], trim: Bool = true) {
            stroke(Path { $0.addLines(points) }, weight: weight, dash: dash, trim: trim)
        }

        func arc(x: CGFloat, y: CGFloat, radius: CGFloat, start: Double, sweep: Double, weight: CGFloat) {
            let path = Path { path in
                path.addRelativeArc(center: CGPoint(x: x, y: y), radius: radius,
                                    startAngle: .degrees(start), delta: .degrees(sweep))
            }
            stroke(path, weight: weight)
        }

        func rect(_ rect: CGRect) {
            context.fill(Path(rect), with: .color(tint.opacity(0.84 * fade)))
        }

        func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, color: Color? = nil, opacity: CGFloat = 1) {
            let circle = CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)
            context.fill(Path(ellipseIn: circle), with: .color((color ?? tint).opacity(fade * opacity)))
        }
    }
}

struct RacingDriverIntroFrame: ViewModifier {
    let intro: RacingDriverIntro
    let tint: Color
    let progress: CGFloat

    @ViewBuilder func body(content: Content) -> some View {
        if progress >= 1 {
            content
        } else {
            let pose = intro.pose(at: progress)
            content
                .mask { Canvas { context, size in context.fill(intro.mask(in: size, pose: pose), with: .color(.white)) } }
                .rotationEffect(.degrees(pose.rotation), anchor: pose.anchor)
                .scaleEffect(pose.scale, anchor: pose.anchor)
                .offset(x: pose.x, y: pose.y)
                .opacity(pose.opacity)
                .overlay {
                    Canvas { context, size in intro.draw(in: context, size: size, progress: progress, tint: tint) }
                }
                .clipped()
        }
    }
}
