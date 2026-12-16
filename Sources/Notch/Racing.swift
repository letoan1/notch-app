import SwiftUI
import AppKit
import Combine

struct RacingEntry: Identifiable {
    let id: Int
    let name: String
    let team: String
    let hex: String
    var tint: Color { Color(hex: hex) ?? Racing.red }

    static let piastri = RacingEntry(id: 81, name: "Oscar PIASTRI", team: "McLaren", hex: "F47600")
    static let grid: [RacingEntry] = [
        .init(id: 10, name: "Pierre GASLY", team: "Alpine", hex: "00A1E8"),
        .init(id: 43, name: "Franco COLAPINTO", team: "Alpine", hex: "00A1E8"),
        .init(id: 14, name: "Fernando ALONSO", team: "Aston Martin", hex: "229971"),
        .init(id: 18, name: "Lance STROLL", team: "Aston Martin", hex: "229971"),
        .init(id: 5, name: "Gabriel BORTOLETO", team: "Audi", hex: "F50537"),
        .init(id: 27, name: "Nico HULKENBERG", team: "Audi", hex: "F50537"),
        .init(id: 11, name: "Sergio PEREZ", team: "Cadillac", hex: "909090"),
        .init(id: 77, name: "Valtteri BOTTAS", team: "Cadillac", hex: "909090"),
        .init(id: 16, name: "Charles LECLERC", team: "Ferrari", hex: "ED1131"),
        .init(id: 44, name: "Lewis HAMILTON", team: "Ferrari", hex: "ED1131"),
        .init(id: 31, name: "Esteban OCON", team: "Haas F1 Team", hex: "9C9FA2"),
        .init(id: 87, name: "Oliver BEARMAN", team: "Haas F1 Team", hex: "9C9FA2"),
        piastri,
        .init(id: 1, name: "Lando NORRIS", team: "McLaren", hex: "F47600"),
        .init(id: 63, name: "George RUSSELL", team: "Mercedes", hex: "00D7B6"),
        .init(id: 12, name: "Kimi ANTONELLI", team: "Mercedes", hex: "00D7B6"),
        .init(id: 41, name: "Arvid LINDBLAD", team: "Racing Bulls", hex: "6C98FF"),
        .init(id: 30, name: "Liam LAWSON", team: "Racing Bulls", hex: "6C98FF"),
        .init(id: 6, name: "Isack HADJAR", team: "Red Bull Racing", hex: "4781D7"),
        .init(id: 3, name: "Max VERSTAPPEN", team: "Red Bull Racing", hex: "4781D7"),
        .init(id: 55, name: "Carlos SAINZ", team: "Williams", hex: "1868DB"),
        .init(id: 23, name: "Alexander ALBON", team: "Williams", hex: "1868DB"),
    ]
}

enum Racing {
    static var driver: RacingEntry {
        entry(UserDefaults.standard.integer(forKey: "f1.driver"))
    }

    static func entry(_ number: Int) -> RacingEntry {
        RacingEntry.grid.first { $0.id == number } ?? RacingEntry.piastri
    }

    static var accent: Color { driver.tint }
    static var ink: Color {
        // Chọn màu chữ tương phản theo độ chói của màu sơn đội.
        let rgb = NSColor(accent).usingColorSpace(.sRGB) ?? .white
        func linear(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
        return luminance > 0.179 ? .black : .white
    }

    static let red = Color(red: 1, green: 0.16, blue: 0.13)
    static let primary = Color(red: 245/255, green: 245/255, blue: 247/255)
    static let graphite = Color(red: 20/255, green: 20/255, blue: 22/255)
    static let silver = Color(red: 137/255, green: 137/255, blue: 145/255)

    static var resources: URL? {
        if let url = Bundle.main.url(forResource: "Racing", withExtension: nil) { return url }
        #if DEBUG
        // swift run chưa qua bước đóng gói tài nguyên của build.sh.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return root.appendingPathComponent("Resources/Racing")
        #else
        return nil
        #endif
    }

    private static let photos = NSCache<NSString, NSImage>()

    static func image(for number: Int) -> NSImage? {
        photo(named: "f1-\(number)")
    }

    static func portrait(for number: Int) -> NSImage? {
        photo(named: "Portraits/f1-\(number)")
    }

    private static func photo(named name: String) -> NSImage? {
        let key = name as NSString
        if let image = photos.object(forKey: key) { return image }
        guard let url = resources?.appendingPathComponent("\(name).jpg"),
              let image = NSImage(contentsOf: url) else { return nil }
        photos.setObject(image, forKey: key)
        return image
    }
}

struct RacingCar: View {
    var number = Racing.driver.id

    var body: some View {
        Color.black.overlay {
            if let image = Racing.image(for: number) {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
            }
        }.clipped().accessibilityHidden(true)
    }
}

// Tay đua nhìn qua kính mũ bảo hiểm, dùng chung chuyển động và phản ứng của PetBase.
final class RacingDriver: PetBase {
    private let glove = CALayer()
    private let bottle = CALayer()
    private var routine = Racing.driver.id % 4
    private let style = RacingDriverIntro(rawValue:Racing.driver.id) ?? .launch

    private var rhythm: (tilt: Double, beat: Double, hops: Int) {
        switch style {
        case .slipstream, .redline, .limiter: return (0.23, 0.46, 3)
        case .apex, .sparks, .startingLights: return (0.29, 0.6, 2)
        case .hammer, .chicane, .undercut: return (0.17, 0.74, 2)
        case .launch, .telemetry, .steering: return (0.12, 0.86, 1)
        default: return (0.2, 0.52 + Double(Racing.driver.id % 7)*0.046, 2)
        }
    }
    private let pupils = CALayer()
    private let visor = CALayer()
    private var focusObserver: AnyCancellable?
    override var ink: NSColor { .white }

    init() {
        super.init(size: CGSize(width: 24, height: 22), head: CGRect(x: 2, y: 3, width: 20, height: 13), pixel: false)
        func panel(_ rect: CGRect, _ radius: CGFloat, _ color: NSColor, on parent: CALayer) {
            let layer = CALayer()
            layer.frame = rect
            layer.cornerRadius = radius
            layer.backgroundColor = color.cgColor
            parent.addSublayer(layer)
        }
        panel(CGRect(x: 1, y: 0, width: 22, height: 22), 9, NSColor(Racing.accent), on: actor)
        panel(CGRect(x: 10, y: 0, width: 4, height: 22), 1, .white, on: actor)
        panel(CGRect(x: 1, y: 6, width: 22, height: 11), 5, .white, on: actor)
        panel(CGRect(x: 2, y: 7, width: 20, height: 9), 4, .black, on: actor)
        panel(CGRect(x: 8, y: 18, width: 8, height: 2), 1, .black, on: actor)
        pupils.frame = CGRect(x: 6, y: 9, width: 12, height: 5)
        actor.addSublayer(pupils)
        for x in [0, 9] {
            panel(CGRect(x: x, y: 0, width: 3, height: 5), 1.5, .white, on: pupils)
        }
        visor.bounds = CGRect(x: 0, y: 0, width: 20, height: 9)
        visor.anchorPoint = CGPoint(x: 0.5, y: 0)
        visor.position = CGPoint(x: 12, y: 7)
        visor.cornerRadius = 4
        visor.backgroundColor = NSColor(Racing.accent).withAlphaComponent(0.68).cgColor
        panel(CGRect(x: 3, y: 1, width: 12, height: 1), 0.5, .white, on: visor)
        actor.addSublayer(visor)
        glove.frame = CGRect(x:17,y:14,width:6,height:7)
        bottle.frame = CGRect(x:17,y:14,width:5,height:10)
        for prop in [glove,bottle] {
            prop.opacity = 0
            actor.addSublayer(prop)
        }
        panel(CGRect(x:0,y:1,width:6,height:6),2,.white,on:glove)
        panel(CGRect(x:1,y:-2,width:2,height:5),1,.white,on:glove)
        panel(CGRect(x:1,y:5,width:5,height:2),1,NSColor(Racing.accent),on:glove)
        panel(CGRect(x:0,y:0,width:5,height:9),1,.white,on:bottle)
        panel(CGRect(x:0,y:2,width:5,height:4),1,NSColor(Racing.accent),on:bottle)
        panel(CGRect(x:1,y:-2,width:3,height:2),1,.cyan,on:bottle)
        focusObserver = FocusTimer.shared.$session.map { $0?.phase == .focus && $0?.isPaused == false }
            .removeDuplicates().sink { [weak self] down in
                guard let self else { return }
                let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled
                CATransaction.begin()
                CATransaction.setDisableActions(still)
                CATransaction.setAnimationDuration(0.24)
                visor.transform = CATransform3DMakeScale(1, down ? 1 : 0.12, 1)
                CATransaction.commit()
            }
    }

    override func render() {
        pupils.position.x = 12 + lookX * 2
        pupils.transform = CATransform3DMakeScale(1, eyes == .closed ? 0.2 : eyes == .wide ? 1.4 : 1, 1)
    }

    override func clearParts() {
        pupils.removeAllAnimations()
        glove.removeAllAnimations()
        bottle.removeAllAnimations()
    }

    private var personality: Bool {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return false }
        return RaceOptions.active.pet
    }

    override func moodAnimations(_ mood: PetMood) {
        guard personality else { return }
        switch mood {
        case .idle:
            pupils.add(loop("transform.scale.y", [1, 0.2, 1], times: [0, 0.92, 0.96], duration: 4), forKey: "blink")
        case .dance:
            root.add(loop("transform.rotation", [-rhythm.tilt, rhythm.tilt, -rhythm.tilt], times: [0, 0.5, 1], duration: rhythm.beat, smooth: true), forKey: "turn")
        case .sleep:
            root.add(loop("transform.scale.y", [1, 0.9, 1], times: [0, 0.5, 1], duration: 3, smooth: true), forKey: "rest")
        case .alert:
            root.add(loop("transform.translation.y", [0, 3, 0], times: [0, 0.15, 0.3], duration: 1, smooth: true), forKey: "jump")
        }
    }

    override func special() -> (CFTimeInterval, String?) {
        guard personality else { return (0.5,nil) }
        defer { routine = (routine+1)%4 }
        let prop = routine == 1 ? bottle : glove
        let duration = 1.3 + Double(Racing.driver.id % 7)*0.07
        prop.add(once("opacity",[0,1,1,0],times:[0,0.12,0.87,1],duration:duration),forKey:"show")
        let xs: [[Double]] = [[0,-12,0,-12,0],[0,-6,-6,-6,0],[0,-3,0,-3,0],[0,-5,-2,-5,0]]
        let ys: [[Double]] = [[0,-7,-6,-7,0],[0,-3,-4,-3,0],[0,-9,-5,-9,0],[0,-1,-2,-1,0]]
        prop.add(once("transform.translation.x",xs[routine],times:[0,0.28,0.5,0.76,1],duration:duration),forKey:"armX")
        prop.add(once("transform.translation.y",ys[routine],times:[0,0.28,0.5,0.76,1],duration:duration),forKey:"armY")
        if routine == 2 { hop(3,count:rhythm.hops,period:0.45) }
        return (duration, [nil,"H₂O","P1!","READY"][routine])
    }
}
