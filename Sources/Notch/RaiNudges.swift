import AppKit
import Combine
import SwiftUI

/// Rái chủ động nhắc, dựa trên tín hiệu chỉ Roost có. Không timer chạy đều: chạy theo sự kiện (mở khoá / thức máy,
/// lịch đổi, Claude Code xin quyền, mức dùng cập nhật) và một mốc hẹn một lần trước cuộc họp kế tiếp.
/// - Tóm tắt đầu ngày (cần API key): lần mở máy đầu tiên buổi sáng, lịch hôm nay + việc Rái nhớ sắp tới hạn.
/// - Sắp họp mà Claude Code còn chờ duyệt: nhắc duyệt nốt (5 phút trước giờ họp).
/// - Mức dùng Claude sắp chạm trần trước giờ đặt lại.
@MainActor
final class RaiNudges: ObservableObject {
    static let shared = RaiNudges()

    @Published var brief: Bool = RaiNudges.flag("rai.nudge.brief") { didSet { UserDefaults.standard.set(brief, forKey: "rai.nudge.brief") } }
    @Published var meeting: Bool = RaiNudges.flag("rai.nudge.meeting") { didSet { UserDefaults.standard.set(meeting, forKey: "rai.nudge.meeting"); scheduleMeeting() } }
    @Published var usage: Bool = RaiNudges.flag("rai.nudge.usage") { didSet { UserDefaults.standard.set(usage, forKey: "rai.nudge.usage") } }

    private static func flag(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    /// Nhắc họp trước bao lâu.
    static let meetingLead: TimeInterval = 5 * 60
    /// Tóm tắt đầu ngày chỉ trong khoảng giờ này.
    static let briefHours = 5..<12

    private weak var calendar: CalendarStore?
    private weak var permissions: PermissionCenter?
    private var cancellables: Set<AnyCancellable> = []
    private var meetingTimer: Timer?
    private var nudgedMeetings: Set<String> = []
    private var briefing = false

    private init() {}

    func start(calendar: CalendarStore, permissions: PermissionCenter) {
        self.calendar = calendar
        self.permissions = permissions
        calendar.$windowEvents.receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleMeeting() }
        }.store(in: &cancellables)
        permissions.$requests.receive(on: DispatchQueue.main).sink { [weak self] requests in
            MainActor.assumeIsolated { if !requests.isEmpty { self?.checkMeeting() } }
        }.store(in: &cancellables)
        ClaudeUsage.shared.$fiveHour.combineLatest(ClaudeUsage.shared.$sevenDay)
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.checkUsage() } }
            .store(in: &cancellables)
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.awake() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.awake() }
        }
        awake()
    }

    /// Mở khoá / thức máy / mở app: đợi chút cho lịch và mạng sẵn sàng rồi xem có cần tóm tắt đầu ngày.
    private func awake() {
        scheduleMeeting()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            MainActor.assumeIsolated { self?.morningBrief() }
        }
    }

    // MARK: Tóm tắt đầu ngày

    private func morningBrief() {
        let now = Date()
        let day = Self.dayKey(now)
        guard brief, !briefing, RaiAssistant.shared.hasKey,
              Self.briefHours.contains(Calendar.current.component(.hour, from: now)),
              UserDefaults.standard.string(forKey: "rai.nudge.briefDay") != day else { return }
        let events = todayEvents()
        let eventLines = events.map { e -> String in
            let time = e.allDay ? L("cả ngày", "all day") : "\(Self.clock(e.start))-\(Self.clock(e.end))"
            return "- \(time) \(e.title)" + (e.meeting.map { " (\($0.provider))" } ?? "")
        }
        let memory = RaiMemory.shared.context(for: events.map(\.title).joined(separator: " ") + " deadline hạn hôm nay ngày mai tuần này họp")
        guard !eventLines.isEmpty || !memory.isEmpty else { return }
        // Đánh dấu trước khi gọi: lỗi mạng thì bỏ qua hôm nay, không gọi lại liên tục.
        UserDefaults.standard.set(day, forKey: "rai.nudge.briefDay")
        briefing = true

        let lang = Lang.isVietnamese ? "Vietnamese" : "English"
        let today = DateFormatter.localizedString(from: now, dateStyle: .full, timeStyle: .short)
        let system = """
        You are Rái, a small otter in the notch of the user's Mac. Write the user's morning brief in \(lang). \
        Line 1: one short friendly sentence (at most 14 words) naming the single most important thing today. \
        Then a blank line, then at most 5 short bullet points ("- "): today's schedule in time order, and any notes \
        from <memory> that are due today or in the next few days (judge their dates against today; the date in \
        parentheses is when the note was saved, not a due date). Skip notes that are not about time. Plain text, \
        no headings, no closing remarks.
        """
        var user = "Now: \(today)\n\n<calendar_today>\n"
            + (eventLines.isEmpty ? "(no events)" : eventLines.joined(separator: "\n")) + "\n</calendar_today>"
        if !memory.isEmpty { user += "\n\n" + memory }
        let prompt = user
        Task { @MainActor [weak self] in
            let result = await RaiAPI.complete(system: system, user: prompt, model: .haiku, maxTokens: 500)
            self?.briefing = false
            guard case .success(let text) = result else { return }
            let full = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !full.isEmpty else { return }
            let headline = full.components(separatedBy: "\n").first ?? full
            let label = L("Tóm tắt hôm nay", "Today's brief")
            RaiAssistant.shared.seed(label: label, prompt: prompt, answer: full)
            AlertCenter.shared.post(NotchAlert(
                kind: .push, title: "Rái", highlight: L("chào buổi sáng", "good morning"), subtitle: headline,
                icon: .symbol("sun.max.fill"), tone: .yellow, priority: 1, duration: 10,
                action: .openRai, pushID: "rai-brief"))
        }
    }

    private func todayEvents() -> [CalendarStore.Item] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let end = cal.date(byAdding: .day, value: 1, to: start)!
        return (calendar?.windowEvents ?? []).filter { $0.start < end && $0.end > start }
    }

    // MARK: Sắp họp mà Claude Code còn chờ duyệt

    /// Hẹn một lần tới mốc "5 phút trước cuộc họp kế tiếp" hôm nay.
    private func scheduleMeeting() {
        meetingTimer?.invalidate()
        meetingTimer = nil
        guard meeting else { return }
        let now = Date()
        let marks = todayEvents().filter { !$0.allDay }.map { $0.start.addingTimeInterval(-Self.meetingLead) }.filter { $0 > now }
        guard let next = marks.min() else { return }
        let t = Timer(fire: next.addingTimeInterval(1), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkMeeting()
                self?.scheduleMeeting()
            }
        }
        t.tolerance = 10
        RunLoop.main.add(t, forMode: .common)
        meetingTimer = t
    }

    /// Có cuộc họp trong 5 phút tới và Claude Code đang chờ duyệt: nhắc một lần cho mỗi cuộc họp.
    private func checkMeeting() {
        guard meeting, let requests = permissions?.requests, !requests.isEmpty else { return }
        let now = Date()
        guard let event = todayEvents().first(where: {
            !$0.allDay && $0.start > now && $0.start.timeIntervalSince(now) <= Self.meetingLead + 30
                && !nudgedMeetings.contains($0.id)
        }) else { return }
        nudgedMeetings.insert(event.id)
        let mins = max(1, Int((event.start.timeIntervalSince(now) / 60).rounded()))
        let projects = Set(requests.map(\.project)).sorted().joined(separator: ", ")
        AlertCenter.shared.post(NotchAlert(
            kind: .push, title: "Rái",
            highlight: L("\(mins) phút nữa họp", "meeting in \(mins) min"),
            subtitle: L("\(event.title). Claude Code đang chờ bạn duyệt \(requests.count) yêu cầu (\(projects)), duyệt nốt trước khi vào họp nhé.",
                        "\(event.title). Claude Code is waiting on \(requests.count) request(s) (\(projects)); approve them before you go."),
            icon: .symbol("person.2.wave.2"), tone: .yellow, priority: 2, duration: 12,
            action: .openNotch, pushID: "rai-meeting"))
    }

    // MARK: Mức dùng sắp chạm trần

    private func checkUsage() {
        guard usage else { return }
        let u = ClaudeUsage.shared
        for (w, threshold) in [(ClaudeUsage.Window.fiveHour, 85.0), (.sevenDay, 90.0)] {
            guard let l = u.limit(w), l.usedPercent >= threshold, l.usedPercent < 100 else { continue }
            let left = l.resetsAt.timeIntervalSinceNow
            guard left > 15 * 60 else { continue }
            let key = "\(w.rawValue)-\(Int(l.resetsAt.timeIntervalSince1970 / 60))"
            var seen = UserDefaults.standard.stringArray(forKey: "rai.nudge.usageSeen") ?? []
            guard !seen.contains(key) else { continue }
            seen = Array((seen + [key]).suffix(10))
            UserDefaults.standard.set(seen, forKey: "rai.nudge.usageSeen")
            let pct = Int(l.usedPercent.rounded())
            AlertCenter.shared.post(NotchAlert(
                kind: .push, title: "Rái", highlight: L("đã dùng \(pct)%", "\(pct)% used"),
                subtitle: L("\(w.title) còn \(Self.duration(left)) nữa mới đặt lại. Việc nhẹ thì chuyển sang Sonnet hoặc Haiku cho đỡ tốn.",
                            "\(w.title) resets in \(Self.duration(left)). Switch light tasks to Sonnet or Haiku to stretch it."),
                icon: .symbol("gauge.with.dots.needle.100percent"), tone: l.usedPercent >= 95 ? .red : .yellow,
                priority: 1, duration: 9, action: .none, pushID: "rai-usage"))
            return
        }
    }

    // MARK: Tiện ích

    private static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    private static func clock(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    private static func duration(_ s: TimeInterval) -> String {
        let m = Int(s / 60)
        if m < 60 { return L("\(m) phút", "\(m) min") }
        let h = m / 60, r = m % 60
        if h >= 24 { return L("\(h / 24) ngày \(h % 24) giờ", "\(h / 24)d \(h % 24)h") }
        return r == 0 ? L("\(h) giờ", "\(h)h") : L("\(h) giờ \(r) phút", "\(h)h \(r)m")
    }
}

// MARK: - Cài đặt

struct RaiNudgesSection: View {
    @ObservedObject var nudges = RaiNudges.shared

    var body: some View {
        SSection(L("Rái chủ động nhắc", "Rái nudges"),
                 note: L("Rái tự lên tiếng khi có chuyện đáng nói, không chạy nền liên tục.",
                         "Rái speaks up on its own when something matters, without running in the background.")) {
            SToggleRow(icon: "sun.max", title: L("Tóm tắt đầu ngày", "Morning brief"),
                       detail: L("Lần mở máy đầu tiên buổi sáng (5 đến 12 giờ): lịch hôm nay và những việc Rái nhớ sắp tới hạn. Cần API key, dùng Haiku; lịch và ghi chú được gửi tới api.anthropic.com. Bấm thẻ để hỏi tiếp.",
                                 "First time you open the Mac in the morning (5 to 12): today's calendar and notes Rái remembers that are coming due. Needs an API key, uses Haiku; calendar and notes are sent to api.anthropic.com. Click the card to follow up."),
                       divider: false, isOn: $nudges.brief)
            SToggleRow(icon: "person.2.wave.2", title: L("Sắp họp mà Claude Code còn chờ", "Meeting soon, Claude Code waiting"),
                       detail: L("5 phút trước cuộc họp, nếu Claude Code còn chờ bạn duyệt thì nhắc duyệt nốt. Không cần API key.",
                                 "5 minutes before a meeting, if Claude Code is still waiting on you, Rái reminds you. No API key needed."),
                       isOn: $nudges.meeting)
            SToggleRow(icon: "gauge.with.dots.needle.67percent", title: L("Mức dùng sắp chạm trần", "Usage near the limit"),
                       detail: L("Giới hạn 5 giờ qua 85% (tuần qua 90%) mà còn lâu mới đặt lại: báo một lần. Không cần API key.",
                                 "When the 5-hour limit passes 85% (weekly 90%) well before it resets: one heads-up. No API key needed."),
                       isOn: $nudges.usage)
        }
    }
}
