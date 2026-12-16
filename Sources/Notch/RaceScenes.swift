import SwiftUI

/// Chỉ vẽ trong khoảng chuyển động, không để TimelineView chạy sau cảnh cuối.
struct RaceFrames<Content: View>: View {
    let duration: Double
    var still = 1.0
    var allowMinimal = false
    @ViewBuilder let content: (Double) -> Content
    private var start = State<Date?>(initialValue: nil)
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject private var system = SystemMonitor.shared
    var body: some View {
        let active = !reduced && !system.lowPower && (allowMinimal || RaceOptions.motion)
        Group {
            if active, let date = start.wrappedValue {
                TimelineView(.animation(minimumInterval: 1/30)) { tick in
                    content(min(1, max(0, tick.date.timeIntervalSince(date) / duration)))
                }
            } else { content(still) }
        }.task(id: active) {
            guard active else { return }
            start.wrappedValue = Date()
            try? await Task.sleep(for: .seconds(duration))
            if !Task.isCancelled { start.wrappedValue = nil }
        }
    }
}

func ease(_ t: Double, _ start: Double, _ end: Double) -> Double {
    let v = min(1, max(0, (t-start)/(end-start)))
    return v*v*(3-2*v)
}

private struct RaceBrush {
    var ctx: GraphicsContext
    let team: Color
    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ fill: Color, _ r: Double = 1) {
        ctx.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), with: .color(fill))
    }
    func dot(_ x: Double, _ y: Double, _ r: Double, _ color: Color) {
        ctx.fill(Path(ellipseIn: CGRect(x: x-r, y: y-r, width: r*2, height: r*2)), with: .color(color))
    }
    func line(_ a: CGPoint, _ b: CGPoint, _ color: Color, _ width: Double) {
        var path = Path()
        path.move(to: a); path.addLine(to: b)
        ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
    func crew(_ x: Double, _ y: Double, reaching: Double, step: Double, flip: Double = 1) {
        for s in [-1.0, 1.0] {
            let foot = x + s*(3+2*step)
            line(.init(x: x+s*2, y: y-8), .init(x: foot, y: y), Racing.graphite, 4)
            rect(foot-2, y, 5, 2, .black)
        }
        rect(x-5,y-18,10,11,team,2)
        rect(x-5,y-12,10,2,.black.opacity(0.6))
        dot(x,y-22,6,.black)
        dot(x,y-22,5.4,team)
        rect(x-4+flip*1.3,y-24,8,4,.black,2)
        rect(x-3+flip*1.3,y-23,4,1,.white.opacity(0.8))
        line(.init(x: x-2*flip,y: y-16),.init(x: x+3*flip,y: y-10), Racing.graphite, 4)
        let hand = CGPoint(x: x+(9+reaching*4)*flip,y: y-12-reaching*6)
        line(.init(x:x+3*flip,y:y-10),hand,team,3)
        dot(hand.x,hand.y,2.5,.white)
    }
}

struct PitService: View {
    let compound: FocusTimer.Compound
    var compact = true
    var body: some View {
        RaceFrames(duration: 3.2, still: 0.54) { t in
            Canvas { ctx, size in
                let k = min(size.width/220,size.height/110)
                ctx.translateBy(x: size.width/2, y: size.height/2)
                ctx.scaleBy(x:k,y:k)
                let team = Racing.accent
                let brush = RaceBrush(ctx: ctx, team: team)
                let lift = ease(t,0.19,0.3) - ease(t,0.76,0.82)
                let x = -210*(1-ease(t,0,0.22)) + 210*ease(t,0.82,1)
                let move = ease(t,0.17,0.31) - ease(t,0.7,0.84)
                let color: Color = compound == .soft ? Racing.red : compound == .medium ? .yellow : .white
                brush.rect(-110,-54,220,108,Racing.graphite,7)
                for s in [-1.0,1.0] {
                    brush.rect(-108,s*29,216,1,.white.opacity(0.27))
                    brush.rect(-108,s*31,216,1,team.opacity(0.7))
                    brush.rect(s*46-1,-24,2,48,.yellow.opacity(0.6))
                    brush.rect(s*46-4,-10,8,20,.black)
                }
                var car = ctx
                let scale = 3.75 + lift*0.20
                car.translateBy(x: x, y: 0)
                car.scaleBy(x: scale,y:scale)
                RacingMapCar.draw(in: car, center: .zero, heading: .zero,tint: team, wheels: false)
                for axle in [-6.1,6.9] {
                    let a = axle * scale
                    for s in [-1.0,1.0] {
                        let removed = ease(t,0.32,0.51)
                        let replaced = ease(t,0.5,0.7)
                        let y = 4.15 * scale
                        func wheel(_ cx: Double, _ cy: Double, _ tint: Color) {
                            brush.rect(cx-9,cy-7,18,14,.black,3)
                            brush.rect(cx-8,cy-5,16,1.5,tint)
                            brush.rect(cx-8,cy+4,16,1.5,tint)
                            brush.rect(cx-6,cy-2,12,2,.white.opacity(0.18))
                        }
                        if t < 0.54 { wheel(x+a-removed*19, s*(y+removed*30),Racing.silver) }
                        if t >= 0.22 { wheel(x+a+(1-replaced)*19, s*(y+(1-replaced)*30),color) }
                        let cy = s*(55-move*17)
                        for dx in [-7.0,7.0] {
                            brush.line(.init(x:a,y:cy),.init(x:a+dx,y:cy-s*11),team,4)
                            brush.dot(a+dx,cy-s*11,2,.white)
                        }
                        brush.rect(a-10,cy-6,20,12,team,4)
                        brush.dot(a,cy,7,.black); brush.dot(a,cy,5,.white)
                        brush.rect(a-4,cy-s*3-1.5,8,3,.black)
                    }
                }
                brush.dot(88,-40,6,t < 0.8 ? Racing.red : .green)
            }
            .overlay(alignment: .leading) {
                if !compact {
                    Text(t < 0.2 ? "BOX" : t < 0.8 ? String(format:"%.2f", (t-0.2)*3.2) : "GO!")
                        .font(.system(size: 11,weight:.black,design:.monospaced)).foregroundStyle(.white)
                }
            }
        }.clipped().accessibilityLabel(L("Thay bốn lốp \(compound.rawValue)", "Pit stop, four \(compound.rawValue) tyres"))
    }
}

struct GearShift: View {
    var body: some View {
        RaceFrames(duration: 0.46) { t in
            HStack(spacing: 3) {
                ForEach(0..<19) { i in
                    let tint: Color = i < 8 ? .green : i < 14 ? .red : .purple
                    Capsule().fill(tint.opacity(t*25 > Double(i) ? 0.95 : 0.14))
                }
            }.opacity(1-ease(t,0.73,1))
        }.frame(height:3).allowsHitTesting(false)
    }
}

struct ShiftOverlay: View {
    let tab: String
    var body: some View {
        VStack(spacing:0) {
            GearShift()
            RaceFrames(duration:0.32) { t in
                HStack {
                    PitPlate(rake:6).fill(Racing.accent)
                    Spacer()
                    PitPlate(rake:6).fill(Racing.accent)
                }
                .frame(height:34)
                .mask(HStack { Rectangle().frame(width:13); Spacer(); Rectangle().frame(width:13) })
                .opacity(sin(t*Double.pi)*0.75)
                .scaleEffect(x:1-0.04*sin(t*Double.pi),y:1)
            }
        }.id(tab).allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct CrewPickup: View {
    let progress: CGFloat
    var body: some View {
        Canvas { ctx,size in
            let b = RaceBrush(ctx:ctx,team:Racing.accent)
            b.crew(size.width*0.5-16,size.height*0.58,reaching:0.4,step:sin(progress*18))
        }.allowsHitTesting(false)
    }
}
