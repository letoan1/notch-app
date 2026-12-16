import SwiftUI

/// Separate storage keeps old f1.options values intact across upgrades.
@MainActor
final class PitWall: ObservableObject {
    static let shared = PitWall()
    @Published var schedule: Bool { didSet { defaults.set(schedule,forKey:"f1.schedule") } }
    @Published var broadcast: Bool { didSet { defaults.set(broadcast,forKey:"f1.broadcast") } }
    @Published var lights: Bool { didSet { defaults.set(lights,forKey:"f1.lights") } }
    @Published var career: Bool { didSet { defaults.set(career,forKey:"f1.career") } }
    @Published var coach: Bool { didSet { defaults.set(coach,forKey:"f1.coach") } }
    private let defaults = UserDefaults.standard
    private init() {
        func enabled(_ key:String) -> Bool { UserDefaults.standard.object(forKey:"f1."+key) as? Bool ?? true }
        schedule = enabled("schedule")
        broadcast = enabled("broadcast")
        lights = enabled("lights")
        career = UserDefaults.standard.bool(forKey: "f1.career")
        coach = enabled("coach")
    }
}

struct RaceExtras: View {
    @ObservedObject private var wall = PitWall.shared
    var body: some View {
        SSection(L("Trải nghiệm", "Experience")) {
            SToggleRow(icon:"light.beacon.max",title:"Lights Out",isOn:$wall.lights)
            SToggleRow(icon:"tv",title:"F1 Broadcast",isOn:$wall.broadcast)
            SToggleRow(icon:"brain",title:"Race Engineer AI",detail:L("Phân tích trên máy. Dùng gợi ý theo quy tắc khi mô hình không khả dụng.","On-device analysis with rule-based advice when the model is unavailable."),isOn:$wall.coach)
            SToggleRow(icon:"medal",title:"Career Mode",isOn:$wall.career)
        }
    }
}
