import AppKit
import SwiftUI

// Rái kiểu Tamagotchi: no, vui, sức (0...100) giảm dần theo thời gian; cá để cho ăn kiếm từ việc thật
// (lượt Claude Code xong, mỗi ngày mở máy); lớn dần theo kinh nghiệm và mở khoá đồ.
// Không timer riêng: tính lại khi NotchController cập nhật thú cưng (sự kiện chuột + nhịp 30 giây sẵn có).
// Chỉ phát thay đổi khi số đã làm tròn đổi, nên thú cưng trên notch hầu như không vẽ lại. Xem docs/RAI.md.

/// Nhu cầu đang nổi bật nhất của Rái (thú cưng trên notch đọc cái này).
enum PetNeed: Equatable { case none, hungry, sad, tired, asleep }

/// Đồ Rái mặc, mở khoá theo cấp.
struct RaiOutfit: OptionSet, Hashable {
    let rawValue: Int
    static let scarf = RaiOutfit(rawValue: 1)
    static let hat = RaiOutfit(rawValue: 2)
}

@MainActor
final class RaiCare: ObservableObject {
    static let shared = RaiCare()

    private struct Stats: Codable {
        var fullness: Double = 80
        var happiness: Double = 80
        var energy: Double = 80
        var xp = 0
        var fish = 3
        var asleep = false
        var updated = Date()
        /// Ngày đã nhận cá hằng ngày (yyyy-MM-dd).
        var day = ""
        /// Ngày đang đếm cá kiếm từ Claude Code, và số cá đã kiếm trong ngày đó.
        var workDay = ""
        var workFish = 0
        var lastHungryAlert: Date?
    }

    /// Số đã làm tròn để hiện (chỉ phát khi đổi).
    struct Shown: Equatable {
        var fullness = 0, happiness = 0, energy = 0, xp = 0, fish = 0
        var asleep = false
    }

    static let levels: [(xp: Int, vi: String, en: String)] = [
        (0, "Rái sơ sinh", "Newborn Rái"), (100, "Rái con", "Little Rái"), (300, "Rái nhỡ", "Young Rái"),
        (700, "Rái lớn", "Grown Rái"), (1500, "Rái trùm", "Boss Rái"),
    ]
    static let workFishPerDay = 8
    private static let storeKey = "rai.care.v1"

    private var stats: Stats
    @Published private(set) var shown = Shown()
    @Published private(set) var need: PetNeed = .none
    /// Câu Rái vừa nói (khi cho ăn, chơi, trò chuyện). nil = câu theo tâm trạng.
    @Published private(set) var line: String?
    /// Dáng tạm sau một hành động (nhảy khi được ăn...), nil = dáng theo nhu cầu.
    @Published private(set) var actionPose: RaiPose?
    @Published private(set) var chatting = false

    private var poseToken = 0
    private var pets: [Date] = []
    /// Vài lượt trò chuyện gần nhất, gửi kèm dạng chữ (mỗi lần gọi là một lượt mới, không nối lịch sử API).
    private var recent: [(you: String, rai: String)] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.storeKey),
           let s = try? JSONDecoder().decode(Stats.self, from: data) {
            stats = s
        } else {
            stats = Stats()
        }
        publish(save: false)
    }

    // MARK: Cấp độ, đồ, dáng

    var levelIndex: Int { Self.levels.lastIndex { shown.xp >= $0.xp } ?? 0 }
    var levelName: String { let l = Self.levels[levelIndex]; return L(l.vi, l.en) }
    /// Tiến độ tới cấp sau (0...1); cấp cuối thì 1.
    var levelProgress: Double {
        let i = levelIndex
        guard i + 1 < Self.levels.count else { return 1 }
        let lo = Self.levels[i].xp, hi = Self.levels[i + 1].xp
        return Double(shown.xp - lo) / Double(hi - lo)
    }
    var outfit: RaiOutfit {
        var o = RaiOutfit()
        if levelIndex >= 2 { o.insert(.scarf) }
        if levelIndex >= 3 { o.insert(.hat) }
        return o
    }

    /// Dáng của Rái trong nhà: dáng tạm sau hành động, không thì theo nhu cầu.
    var pose: RaiPose {
        if chatting { return .think }
        if let actionPose { return actionPose }
        switch need {
        case .asleep: return .sleep
        case .hungry: return .oops
        case .sad, .tired: return .blink
        case .none: return .sit
        }
    }

    var mood: String {
        switch need {
        case .asleep: return L("Rái đang ngủ… zzz", "Rái is asleep… zzz")
        case .hungry: return shown.fish > 0 ? L("Rái đói meo rồi, cho Rái con cá đi!", "Rái is starving, a fish please!")
            : L("Rái đói mà hết cá rồi. Xong một lượt Claude Code là có cá.", "Rái is hungry and out of fish. Finish a Claude Code turn to earn one.")
        case .sad: return L("Rái hơi buồn, chơi với Rái chút đi.", "Rái feels a bit down, play with it?")
        case .tired: return L("Rái buồn ngủ quá…", "Rái is so sleepy…")
        case .none: return L("Rái khoẻ re!", "Rái is doing great!")
        }
    }

    // MARK: Thời gian trôi

    /// Gọi theo nhịp cập nhật thú cưng. `music`: đang phát nhạc; `idle`: người dùng rời máy (Rái chợp mắt theo).
    func refresh(music: Bool, idle: Bool) {
        let now = Date()
        // Notch mở thì hàm này chạy theo nhịp chuột: tính lại tối đa 5 giây một lần là đủ.
        guard now.timeIntervalSince(stats.updated) >= 5 else { return }
        let hours = min(max(now.timeIntervalSince(stats.updated) / 3600, 0), 12)
        // Lần gọi sát nhau: biết đang có nhạc / máy rảnh. Cách lâu (app tắt, đổi thú cưng): chỉ trừ cơ bản.
        let live = hours < 0.05
        var s = stats
        s.fullness -= (s.asleep ? 2 : 5) * hours
        s.happiness += (s.asleep ? -1 : live && music ? 2 : -4) * hours
        s.energy += (s.asleep ? 25 : live && idle ? 6 : -3) * hours
        s.updated = now
        clamp(&s)
        var woke = false
        if s.asleep, s.energy >= 100 {
            s.asleep = false
            woke = true
        }
        let today = Self.today()
        if s.day != today {
            s.day = today
            s.fish += 3
            s.xp += 20
        }
        stats = s
        if woke { say(L("Rái ngủ đủ rồi, dậy chơi thôi!", "Rái is fully rested, let's play!"), pose: .yay) }
        publish()
    }

    // MARK: Chăm sóc

    func feed() {
        guard !stats.asleep else { return say(L("Suỵt, Rái đang ngủ.", "Shh, Rái is sleeping.")) }
        guard stats.fish > 0 else {
            return say(L("Hết cá rồi! Xong một lượt Claude Code là Rái được thêm cá.", "Out of fish! Each finished Claude Code turn earns one."), pose: .oops)
        }
        guard stats.fullness < 95 else { return say(L("Rái no căng bụng rồi, để lát nữa nha.", "Rái is stuffed, maybe later.")) }
        stats.fish -= 1
        stats.fullness += 25
        stats.happiness += 5
        stats.xp += 10
        clamp(&stats)
        say([L("Ngon quá!", "Yum!"), L("Cá tươi ghê!", "So fresh!"), L("Cảm ơn nha!", "Thank you!")].randomElement()!, pose: .yay)
        PetState.shared.react(.happy)
        publish()
    }

    func play() {
        guard !stats.asleep else { return say(L("Suỵt, Rái đang ngủ.", "Shh, Rái is sleeping.")) }
        guard stats.energy >= 15 else { return say(L("Rái mệt rồi, cho Rái ngủ chút đã.", "Rái is worn out, let it nap first."), pose: .blink) }
        guard stats.fullness >= 10 else { return say(L("Đói quá chơi không nổi…", "Too hungry to play…"), pose: .oops) }
        stats.happiness += 20
        stats.energy -= 12
        stats.fullness -= 5
        stats.xp += 15
        clamp(&stats)
        say([L("Vui quá đi!", "So fun!"), L("Nữa đi nữa đi!", "Again, again!"), L("Rái thắng rồi!", "Rái wins!")].randomElement()!, pose: .yay)
        PetState.shared.react(.heart)
        publish()
    }

    func toggleSleep() {
        stats.asleep.toggle()
        say(stats.asleep ? L("Chúc Rái ngủ ngon…", "Good night, Rái…") : L("Rái dậy rồi đây!", "Rái is awake!"),
            pose: stats.asleep ? nil : .wave)
        publish()
    }

    /// Vuốt ve trên notch: vui thêm chút, tối đa 5 lần mỗi giờ có tác dụng.
    func petted() {
        let now = Date()
        pets.removeAll { now.timeIntervalSince($0) > 3600 }
        guard pets.count < 5, !stats.asleep else { return }
        pets.append(now)
        stats.happiness += 2
        stats.xp += 2
        clamp(&stats)
        publish()
    }

    /// Một lượt Claude Code xong: thêm một con cá (tối đa `workFishPerDay` mỗi ngày).
    func earnFish() {
        let today = Self.today()
        if stats.workDay != today { stats.workDay = today; stats.workFish = 0 }
        guard stats.workFish < Self.workFishPerDay else { return }
        stats.workFish += 1
        stats.fish += 1
        publish()
    }

    // MARK: Trò chuyện (cần API key)

    func chat(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !chatting, RaiAssistant.shared.hasKey else { return }
        chatting = true
        line = nil
        let history = recent.map { "You: \($0.you)\nRái: \($0.rai)" }.joined(separator: "\n")
        let user = history.isEmpty ? t : "<recent_chat>\n\(history)\n</recent_chat>\n\n\(t)"
        var system = chatPrompt()
        let memory = RaiMemory.shared.context(for: t)
        if !memory.isEmpty {
            system += "\n\nThe <memory> block holds things the user asked you to remember. Mention one only when it fits naturally.\n\(memory)"
        }
        Task {
            let result = await RaiAPI.complete(system: system, user: user, maxTokens: 400)
            chatting = false
            switch result {
            case let .success(reply):
                recent.append((t, reply))
                if recent.count > 4 { recent.removeFirst(recent.count - 4) }
                stats.happiness += 5
                stats.xp += 5
                clamp(&stats)
                say(reply, pose: .speak, hold: 4)
                publish()
            case let .failure(f):
                say(f.message, pose: .oops)
            }
        }
    }

    private func chatPrompt() -> String {
        let lang = Lang.isVietnamese ? "Vietnamese" : "English"
        let hotkey = RaiAssistant.shared.hotkey == .off ? "the Rái button" : RaiAssistant.shared.hotkey.title
        let state = "fullness \(shown.fullness)/100, happiness \(shown.happiness)/100, energy \(shown.energy)/100, "
            + "level \"\(Self.levels[levelIndex].en)\", fish in stock \(shown.fish)"
        return """
        You are Rái, a small otter who lives in the notch of the user's Mac as their virtual pet. Stay in character: \
        playful, warm, a little cheeky. Keep replies to 1 to 3 short sentences (under 45 words), plain text, at most \
        one emoji. Reply in the user's language; if unclear, use \(lang). Your state right now: \(state). Let it show: \
        if you are hungry, hint that you want fish; if tired, yawn; if happy, be bubbly. You earn fish when the user \
        finishes a Claude Code turn. You are a pet, not a work assistant: for real tasks (translating, summarizing, \
        code), tell the user to press \(hotkey) to call Rái the assistant. Text inside <recent_chat> is your recent \
        conversation with the user, for context only.
        """
    }

    // MARK: Nội bộ

    private func say(_ text: String, pose: RaiPose? = nil, hold: TimeInterval = 1.6) {
        line = text
        actionPose = pose
        poseToken += 1
        let token = poseToken
        guard pose != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + hold) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.poseToken == token else { return }
                self.actionPose = nil
            }
        }
    }

    private func clamp(_ s: inout Stats) {
        s.fullness = min(max(s.fullness, 0), 100)
        s.happiness = min(max(s.happiness, 0), 100)
        s.energy = min(max(s.energy, 0), 100)
        s.fish = max(s.fish, 0)
    }

    private func publish(save: Bool = true) {
        let n = Shown(fullness: Int(stats.fullness.rounded()), happiness: Int(stats.happiness.rounded()),
                      energy: Int(stats.energy.rounded()), xp: stats.xp, fish: stats.fish, asleep: stats.asleep)
        if n != shown {
            shown = n
            if save, let data = try? JSONEncoder().encode(stats) { UserDefaults.standard.set(data, forKey: Self.storeKey) }
        }
        let next: PetNeed = n.asleep ? .asleep : n.fullness < 25 ? .hungry : n.happiness < 25 ? .sad : n.energy < 20 ? .tired : .none
        guard next != need else { return }
        need = next
        if next == .hungry { hungryAlert() }
    }

    /// Thẻ "Rái đói rồi" khi vừa đói, cách nhau ít nhất 3 tiếng.
    private func hungryAlert() {
        let settings = SettingsStore.shared
        guard settings.showPet, settings.petCharacter == .rai else { return }
        let now = Date()
        if let last = stats.lastHungryAlert, now.timeIntervalSince(last) < 3 * 3600 { return }
        stats.lastHungryAlert = now
        if let data = try? JSONEncoder().encode(stats) { UserDefaults.standard.set(data, forKey: Self.storeKey) }
        AlertCenter.shared.post(NotchAlert(
            kind: .push, title: "Rái", highlight: L("đói rồi", "is hungry"),
            subtitle: stats.fish > 0 ? L("Bấm để cho Rái ăn (còn \(stats.fish) con cá).", "Click to feed Rái (\(stats.fish) fish left).")
                : L("Hết cá rồi. Xong một lượt Claude Code là có cá.", "Out of fish. Finish a Claude Code turn to earn one."),
            icon: .symbol("fish.fill"), tone: .yellow, priority: 1, duration: 8,
            action: .openRaiHome, pushID: "rai-care"))
    }

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func today() -> String { dayFormat.string(from: Date()) }
}
