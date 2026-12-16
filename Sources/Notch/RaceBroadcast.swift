import SwiftUI

struct RaceBroadcast: View {
    let start: Date
    let duration: Double
    let flag: RaceControlFlag?
    let lights: Date?
    let sectors: [Int]
    var body: some View {
        let driver = Racing.driver
        let tint = sectors.isEmpty ? (flag == .stopped ? Racing.red : driver.tint) : .purple
        VStack(spacing:0) {
            HStack(spacing:6) {
                Text("  \(driver.id)  ").foregroundStyle(Racing.ink)
                    .background(PitPlate(rake:3).fill(driver.tint))
                Text(driver.name.uppercased()).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength:3)
                if !sectors.isEmpty {
                    Text("PURPLE " + sectors.map { "S"+String($0+1) }.joined(separator:" ")).foregroundStyle(.purple)
                } else if let lights {
                    RacingStartLights(start:lights).id(lights)
                } else {
                    Text("RACE CONTROL").foregroundStyle(Racing.silver)
                }
                if let flag { RaceControlGlyph(flag:flag,side:13) }
            }.font(.system(size:10,weight:.black).italic())
            Spacer(minLength:1)
            RaceFrames(duration:duration,still:0) { elapsed in
                GeometryReader { proxy in
                    let fraction = 1-elapsed
                    Rectangle().fill(tint).frame(width:proxy.size.width*fraction)
                }
            }.id(start).frame(height:2).background(Racing.graphite)
        }.allowsHitTesting(false)
    }
}
