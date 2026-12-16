import AppKit
import SwiftUI

/// Live Activity cho Mac: script hoặc app khác (giao hàng, tỷ số, build CI…) giữ một hoạt động
/// trên cánh notch và cập nhật nó theo thời gian. Nhận qua socket của roost-hook (`roost live …`).
/// Giao thức và ví dụ: docs/LIVE-ACTIVITY.md.
struct LiveActivity: Identifiable, Equatable {
    let id: String
    var title: String
    /// Dòng trạng thái, ví dụ "Tài xế đang tới".
    var state: String = ""
    /// Chữ ngắn trên cánh notch, ví dụ "2-1" (nil: tự lấy từ ETA, tiến độ hoặc thời gian chạy).
    var value: String?
    /// 0...1
    var progress: Double?
    /// Đếm ngược tới mốc này (giao hàng, cuộc họp…).
    var eta: Date?
    /// Đếm lên từ mốc này (lệnh đang chạy).
    var since: Date?
    var symbol: String = "dot.radiowaves.left.and.right"
    var tone: NotchAlert.Tone = .blue
    var url: URL?
    /// Tên nguồn hiện nhỏ cạnh tiêu đề ("Grab", "GitHub").
    var app: String?
    var started = Date()
    var updated = Date()
    /// Không cập nhật quá hạn này thì tự kết thúc (script chết giữa chừng).
    var staleAt = Date().addingTimeInterval(LiveActivityCenter.defaultStale)
    /// Đã kết thúc: còn hiện tới `removeAt` rồi gỡ.
    var lap: RaceLap?
    var ended = false
    var removeAt: Date?

    /// Chữ trên cánh lúc `now`. Đổi theo phút, không theo giây.
    func compact(now: Date) -> String {
        if let value, !value.isEmpty { return value }
        if !ended, let eta { return Self.minutes(eta.timeIntervalSince(now), countdown: true) }
        if let progress { return "\(Int((progress * 100).rounded()))%" }
        if !ended, let since { return Self.minutes(now.timeIntervalSince(since), countdown: false) }
        return ""
    }

    static func minutes(_ seconds: TimeInterval, countdown: Bool) -> String {
        if countdown && seconds <= 30 { return L("Tới nơi", "Now") }
        let m = Int((max(seconds, 0) / 60).rounded(countdown ? .up : .down))
        if m < 60 { return L("\(m)p", "\(m)m") }
        return L("\(m / 60)g\(String(format: "%02d", m % 60))", "\(m / 60)h\(String(format: "%02d", m % 60))")
    }

    /// "3 phút 12 giây" / "3m 12s".
    static func duration(_ seconds: TimeInterval) -> String {
        let t = Int(max(seconds, 0).rounded())
        if t < 60 { return L("\(t) giây", "\(t)s") }
        if t < 3600 { return L("\(t / 60) phút \(t % 60) giây", "\(t / 60)m \(t % 60)s") }
        return L("\(t / 3600) giờ \(t % 3600 / 60) phút", "\(t / 3600)h \(t % 3600 / 60)m")
    }

    /// Có chữ phụ thuộc giờ (ETA, đếm lên): cánh vẽ lại mỗi phút.
    var ticks: Bool { (value ?? "").isEmpty && !ended && (eta != nil || (progress == nil && since != nil)) }
}

@MainActor
final class LiveActivityCenter: ObservableObject {
    static let shared = LiveActivityCenter()

    static let maxActivities = 6
    nonisolated static let defaultStale: TimeInterval = 4 * 3600
    static let maxStale: TimeInterval = 12 * 3600
    static let defaultLinger: TimeInterval = 8

    /// Thứ tự bắt đầu: phần tử cuối là hoạt động mới nhất, hiện trên cánh.
    @Published private(set) var activities: [LiveActivity] = [] {
        didSet { if activities != oldValue { save() } }
    }
    /// Bảng danh sách trong notch mở (bấm chip trên hàng tab).
    @Published var panelOpen = false

    /// Một timer một lần tới hạn gần nhất (gỡ thẻ đã xong / hết hạn), không chạy liên tục.
    private var timer: Timer?
    /// Hoạt động do chính app tạo (vd. Claude chờ ở terminal): bấm vào chạy hành động này thay vì mở URL.
    private var actions: [String: () -> Void] = [:]

    private init() {
        activities = Self.load()
        reschedule()
    }

    /// Hoạt động đang hiện trên cánh: mới bắt đầu nhất, ưu tiên cái chưa kết thúc.
    var primary: LiveActivity? {
        activities.last(where: { !$0.ended }) ?? activities.last
    }

    /// Cánh có chữ (giá trị, ETA, tiến độ, thời gian chạy hoặc "+N"); không thì chỉ còn icon.
    var primaryHasText: Bool {
        guard let a = primary else { return false }
        return activities.count > 1 || !a.compact(now: Date()).isEmpty
    }

    // MARK: - Nhận lệnh

    func handle(_ obj: [String: Any]) {
        guard AlertSettings.shared.live else { return }
        let action = obj["action"] as? String ?? "update"
        let id = (obj["id"] as? String).map { String($0.prefix(80)) } ?? ""
        let quiet = obj["quiet"] as? Bool == true
        switch action {
        case "clear":
            if id.isEmpty { clearAll() } else { remove(id) }
        case "end":
            guard let i = activities.firstIndex(where: { $0.id == id }) else { return }
            var a = activities[i]
            let firstEnd = !a.ended
            apply(obj, to: &a)
            // `roost live run`: ghép dòng kết quả theo ngôn ngữ của app.
            if obj["state"] == nil, let code = obj["exit_code"] as? Int {
                let took = (obj["elapsed"] as? Double).map { " " + LiveActivity.duration($0) } ?? ""
                a.state = code == 0 ? L("Xong sau\(took)", "Done in\(took)") : L("Lỗi, mã \(code), sau\(took)", "Failed with code \(code) after\(took)")
                a.value = code == 0 ? L("Xong", "Done") : L("Lỗi", "Failed")
            }
            if obj["tone"] == nil {
                a.tone = (obj["exit_code"] as? Int ?? 0) == 0 ? .green : .red
            }
            if obj["icon"] == nil { a.symbol = a.tone == .red ? "xmark.circle.fill" : "checkmark.circle.fill" }
            if obj["progress"] == nil, a.progress != nil, a.tone != .red { a.progress = 1 }
            if firstEnd && Theme.isF1 && RaceOptions.active.ghost && a.tone == .green && (obj["exit_code"] as? Int ?? 0) == 0,
               let start = a.lap?.start {
                a.lap?.finish(seconds: (obj["elapsed"] as? Double) ?? a.updated.timeIntervalSince(start))
            }
            if firstEnd && Theme.isF1 && !quiet && a.tone == .green && (obj["exit_code"] as? Int ?? 0) == 0 {
                FocusTimer.shared.sectorEvent(1)
                if PitWall.shared.career {
                    Career.shared.record { day in
                        if obj["exit_code"] != nil { day.builds += 1 } else { day.tasks += 1 }
                    }
                }
            }
            if firstEnd && Theme.isF1 && !quiet && a.tone == .green && RaceOptions.active.pet { PetState.shared.react(.happy) }
            a.ended = true
            let linger = (obj["dismiss"] as? Double).map { min(max($0, 0), 3600) } ?? Self.defaultLinger
            a.removeAt = Date().addingTimeInterval(linger)
            activities[i] = a
            if !quiet { card(a, duration: 5) }
        default:   // start, update
            guard !id.isEmpty else { return }
            if let i = activities.firstIndex(where: { $0.id == id }), action != "start" || !activities[i].ended {
                var a = activities[i]
                apply(obj, to: &a)
                if Theme.isF1 && RaceOptions.active.ghost && !a.ended, obj["progress"] != nil {
                    a.lap?.mark(a.progress, now: a.updated)
                }
                if a.ended { a.lap = nil }
                a.ended = false
                a.removeAt = nil
                activities[i] = a
                if obj["alert"] as? Bool == true { card(a, duration: 5) }
            } else {
                // start, hoặc update mà app chưa biết ID (app vừa mở lại): tạo mới nếu có tiêu đề.
                activities.removeAll { $0.id == id }
                var a = LiveActivity(id: id, title: "")
                apply(obj, to: &a)
                guard !a.title.isEmpty else { return }
                if Theme.isF1 && RaceOptions.active.ghost && action == "start" && a.eta == nil {
                    a.lap = RaceLap(title:a.title, app:a.app, start:a.since ?? a.started)
                    a.lap?.mark(a.progress, now:a.updated)
                }
                activities.append(a)
                if activities.count > Self.maxActivities {
                    // Bỏ cái đã xong trước, rồi cái cũ nhất.
                    let drop = activities.firstIndex(where: \.ended) ?? 0
                    activities.remove(at: drop)
                }
                if !quiet { card(a, duration: 4) }
            }
        }
        reschedule()
    }

    /// Gộp các trường có trong lệnh; trường không gửi thì giữ nguyên. Chuỗi rỗng = xoá trường đó.
    private func apply(_ obj: [String: Any], to a: inout LiveActivity) {
        func text(_ key: String, _ limit: Int) -> String? {
            (obj[key] as? String).map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(limit)) }
        }
        func date(_ key: String) -> Date?? {
            guard let raw = obj[key] else { return nil }
            guard let t = raw as? Double, t > 0 else { return .some(nil) }
            return .some(Date(timeIntervalSince1970: t))
        }
        if let t = text("title", 80), !t.isEmpty { a.title = t }
        if let t = text("state", 160) { a.state = t }
        if let t = text("value", 10) { a.value = t.isEmpty ? nil : t }
        if let t = text("app", 30) { a.app = t.isEmpty ? nil : t }
        if let p = obj["progress"] as? Double { a.progress = p < 0 ? nil : min(p, 100) / 100 }
        if let d = date("eta") { a.eta = d }
        if let d = date("since") { a.since = d }
        if let name = obj["icon"] as? String, NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil {
            a.symbol = name
        }
        if let tone = obj["tone"] as? String {
            a.tone = switch tone { case "red": .red; case "green": .green; case "yellow": .yellow; default: .blue }
        }
        if let raw = obj["open"] as? String {
            a.url = URL(string: raw).flatMap { $0.scheme == nil ? nil : $0 }
        }
        let stale = (obj["stale"] as? Double).map { min(max($0, 60), Self.maxStale) } ?? Self.defaultStale
        a.updated = Date()
        a.staleAt = a.updated.addingTimeInterval(stale)
    }

    /// Thẻ thả xuống lúc bắt đầu / kết thúc (dùng chung hàng đợi thông báo, cùng ID thì thay nhau).
    private func card(_ a: LiveActivity, duration: TimeInterval) {
        let compact = (Theme.isF1 && RaceOptions.active.ghost ? a.lap?.summary : nil) ?? a.compact(now: Date())
        AlertCenter.shared.post(NotchAlert(
            kind: .push, title: a.title,
            highlight: compact.isEmpty ? nil : compact,
            subtitle: a.state.isEmpty ? (a.app ?? "") : a.state,
            icon: .symbol(a.symbol), tone: a.tone, priority: 1,
            duration: duration, action: a.url.map { .open($0) } ?? .none,
            pushID: "live:" + a.id, progress: a.progress, liveEnded: a.ended,
            radio: RaceEngineer.on && a.lap?.fastest == true ? .fastest : nil,
            lightsAt: !a.ended && a.eta == nil && PitWall.shared.lights ? a.started : nil))
    }

    // MARK: - Lưu (mở lại app vẫn còn)

    private static let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Roost/live.json")
    private static let io = DispatchQueue(label: "roost.live.save", qos: .utility)

    /// Bỏ hoạt động do chính app tạo (có hành động riêng, app tự tạo lại khi cần).
    private func save() {
        let keep = activities.filter { actions[$0.id] == nil }.map(Stored.init)
        let data = try? JSONEncoder().encode(keep)
        Self.io.async {
            guard let data else { return }
            try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: Self.file, options: .atomic)
        }
    }

    /// Chỉ nạp cái còn hạn; cái đã xong thì bỏ (thẻ "xong" chỉ đáng xem lúc vừa xong).
    private static func load() -> [LiveActivity] {
        guard let data = try? Data(contentsOf: file),
              let stored = try? JSONDecoder().decode([Stored].self, from: data) else { return [] }
        let now = Date()
        return stored.map(\.activity).filter { !$0.ended && $0.staleAt > now }
    }

    private struct Stored: Codable {
        var id, title, state, symbol, tone: String
        var value, app, url: String?
        var progress: Double?
        var eta, since: Date?
        var started, updated, staleAt: Date
        var ended: Bool

        init(_ a: LiveActivity) {
            id = a.id; title = a.title; state = a.state; symbol = a.symbol
            tone = switch a.tone { case .red: "red"; case .green: "green"; case .yellow: "yellow"; default: "blue" }
            value = a.value; app = a.app; url = a.url?.absoluteString
            progress = a.progress; eta = a.eta; since = a.since
            started = a.started; updated = a.updated; staleAt = a.staleAt; ended = a.ended
        }

        var activity: LiveActivity {
            var a = LiveActivity(id: id, title: title)
            a.state = state; a.symbol = symbol
            a.tone = switch tone { case "red": .red; case "green": .green; case "yellow": .yellow; default: .blue }
            a.value = value; a.app = app; a.url = url.flatMap(URL.init(string:))
            a.progress = progress; a.eta = eta; a.since = since
            a.started = started; a.updated = updated; a.staleAt = staleAt; a.ended = ended
            return a
        }
    }

    // MARK: - Gỡ

    func setAction(_ id: String, _ action: @escaping () -> Void) { actions[id] = action; save() }
    func hasAction(_ id: String) -> Bool { actions[id] != nil }

    func remove(_ id: String) {
        actions[id] = nil
        activities.removeAll { $0.id == id }
        AlertCenter.shared.dismiss(key: "push:live:" + id)
        if activities.isEmpty { panelOpen = false }
        reschedule()
    }

    func clearAll() {
        for a in activities { AlertCenter.shared.dismiss(key: "push:live:" + a.id) }
        activities.removeAll()
        actions.removeAll()
        panelOpen = false
        reschedule()
    }

    func open(_ a: LiveActivity) {
        if let action = actions[a.id] { action() } else if let url = a.url { NSWorkspace.shared.open(url) }
    }

    private func reschedule() {
        timer?.invalidate()
        timer = nil
        let next = activities.map { $0.removeAt ?? $0.staleAt }.min()
        guard let next else { return }
        timer = Timer.scheduledTimer(withTimeInterval: max(next.timeIntervalSinceNow, 0.05), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.sweep() }
        }
    }

    /// Gỡ thẻ đã xong quá hạn; hoạt động không ai cập nhật quá lâu thì gỡ luôn (script đã chết).
    private func sweep() {
        let now = Date()
        activities.removeAll { ($0.removeAt ?? $0.staleAt) <= now.addingTimeInterval(0.05) }
        actions = actions.filter { entry in activities.contains { $0.id == entry.key } }
        if activities.isEmpty { panelOpen = false }
        reschedule()
    }
}

// MARK: - Giao diện

/// Icon hoạt động trong vòng tiến độ (có tiến độ) hoặc đứng riêng.
struct LiveGlyph: View {
    let activity: LiveActivity
    let size: CGFloat

    var body: some View {
        let color = AlertCard.color(activity.tone)
        ZStack {
            if Theme.isF1 && activity.ended {
                RaceControlGlyph(flag: activity.tone == .red ? .stopped : activity.tone == .yellow ? .caution : .finish,
                                 side: size)
            } else if Theme.isF1, let p = activity.progress {
                VStack(spacing: 2) {
                    RacingSymbol(symbol: activity.symbol, side: size * 0.55)
                        .font(.system(size: size * 0.53, weight: .bold)).foregroundStyle(color)
                    RacingMeter(value: p, count: 6, tint: color).frame(height: 4)
                }
            } else if let p = activity.progress {
                Circle().stroke(color.opacity(0.22), lineWidth: max(1.6, size * 0.11))
                Circle().trim(from: 0, to: CGFloat(min(max(p, 0), 1)))
                    .stroke(color, style: StrokeStyle(lineWidth: max(1.6, size * 0.11), lineCap: Theme.isPixel ? .butt : .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: activity.symbol)
                    .font(.system(size: size * 0.46, weight: .bold))
                    .foregroundStyle(color)
            } else {
                RacingSymbol(symbol: activity.symbol, side: size * 0.7)
                    .font(.system(size: size * 0.7, weight: .semibold))
                    .foregroundStyle(color)
            }
        }
        .frame(width: size, height: size)
        .animation(.easeOut(duration: 0.35), value: activity.progress)
    }
}

/// Chữ ngắn của hoạt động; chỉ có TimelineView theo phút khi chữ phụ thuộc giờ.
struct LiveCompactText: View {
    let activity: LiveActivity
    var font: Font = .ui(11.5, weight: .semibold).monospacedDigit()

    var body: some View {
        if activity.ticks {
            TimelineView(.everyMinute) { ctx in label(activity.compact(now: ctx.date)) }
        } else {
            label(activity.compact(now: Date()))
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(font)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(AlertCard.color(activity.tone))
            .contentTransition(.numericText())
    }
}

/// Cánh notch thu gọn. `.icon` bên trái, `.value` bên phải; `.both` gói cả hai vào một bên (bên kia đang bận).
struct LiveWing: View {
    enum Part { case icon, value, both }
    @ObservedObject var center = LiveActivityCenter.shared
    let part: Part
    let height: CGFloat

    var body: some View {
        if let a = center.primary {
            let glyph = max(12, height - 14)
            HStack(spacing: 5) {
                if part != .value { LiveGlyph(activity: a, size: glyph) }
                if part != .icon { LiveCompactText(activity: a) }
                if part != .icon, center.activities.count > 1 {
                    Text("+\(center.activities.count - 1)")
                        .font(.ui(9, weight: .bold).monospacedDigit())
                        .foregroundStyle(Theme.isVanGogh ? VG.muted : .white.opacity(0.45))
                }
            }
            .id(a.id)
            .transition(.opacity)
        }
    }
}

/// Chip trên hàng tab của notch mở: icon hoạt động mới nhất + số hoạt động. Bấm để mở bảng.
struct LiveHeaderChip: View {
    @ObservedObject var center = LiveActivityCenter.shared

    var body: some View {
        if let a = center.primary {
            let p = HeaderPalette.current
            Button { withAnimation(.easeOut(duration: 0.18)) { center.panelOpen.toggle() } } label: {
                HStack(spacing: 4) {
                    LiveGlyph(activity: a, size: 14)
                    LiveCompactText(activity: a, font: .ui(10, weight: .semibold).monospacedDigit())
                    if center.activities.count > 1 {
                        Text("\(center.activities.count)")
                            .font(.ui(9, weight: .bold).monospacedDigit())
                            .foregroundStyle(p.secondary)
                    }
                }
                .padding(.horizontal, 7)
                .frame(height: 22)
                .background(RoundedRectangle(cornerRadius: p.radius).fill(center.panelOpen ? p.track : p.fill))
                .overlay(RoundedRectangle(cornerRadius: p.radius).stroke(p.border, lineWidth: Theme.isPixel ? 2 : 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("Hoạt động trực tiếp", "Live activities"))
        }
    }
}

/// Bảng danh sách hoạt động, thay cho nội dung tab khi mở từ chip.
struct LivePanel: View {
    @ObservedObject var center = LiveActivityCenter.shared
    private var ink: Color { Theme.isVanGogh ? VG.cream : .white }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                RacingSymbol(symbol: "dot.radiowaves.left.and.right", side: 13)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(AlertCard.color(.blue))
                Text(Theme.isF1 ? "LIVE TIMING" : L("Hoạt động trực tiếp", "Live activities"))
                    .font(.ui(11.5, weight: .semibold)).foregroundStyle(ink)
                Spacer()
                if !center.activities.isEmpty {
                    Button(L("Gỡ hết", "Clear all")) { withAnimation { center.clearAll() } }
                        .buttonStyle(.plain)
                        .font(.ui(10.5, weight: .medium))
                        .foregroundStyle(ink.opacity(0.5))
                }
            }
            if center.activities.isEmpty {
                Text(L("Chưa có hoạt động nào. Thử: roost live start \"Đơn hàng\" --eta 15m",
                       "Nothing live. Try: roost live start \"Order\" --eta 15m"))
                    .font(.ui(12)).foregroundStyle(ink.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(Array(center.activities.reversed().enumerated()), id: \.element.id) { index, activity in
                            row(activity, position: index + 1)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { if Theme.isVanGogh { VGScrim(strength: 0.6).padding(-6) } }
    }

    private func row(_ a: LiveActivity, position: Int) -> some View {
        HStack(spacing: 10) {
            if Theme.isF1 {
                Text(String(format: "%02d", position)).font(.system(size: 14, weight: .black).italic())
                    .foregroundStyle(Racing.silver)
            }
            LiveGlyph(activity: a, size: 26)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(a.title).font(.ui(12.5, weight: .semibold)).foregroundStyle(ink).lineLimit(1)
                    if let app = a.app {
                        Text(app).font(.ui(10)).foregroundStyle(ink.opacity(0.45)).lineLimit(1)
                    }
                }
                if !a.state.isEmpty {
                    Text(a.state).font(.ui(11)).foregroundStyle(ink.opacity(0.62)).lineLimit(1)
                }
                if Theme.isF1, RaceOptions.active.ghost, let lap = a.lap, lap.previous != nil || lap.result != nil || !lap.marks.isEmpty {
                    GhostDisplay(lap:lap,progress:a.progress)
                }
            }
            Spacer(minLength: 6)
            if Theme.isF1, let progress = a.progress, a.lap?.marks.isEmpty != false || !RaceOptions.active.ghost {
                RacingSectorStrip(progress: progress).fixedSize()
            }
            if Theme.isF1, let eta = a.eta, !a.ended, a.value == nil {
                TimelineView(.periodic(from: .now, by: 1)) { tick in
                    Text(eta > tick.date ? RacingResetClock.clock(eta, now: tick.date) : L("Tới nơi", "Now"))
                        .font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(Racing.accent)
                }
            } else {
                LiveCompactText(activity: a, font: .ui(13, weight: .bold).monospacedDigit())
            }
            if a.url != nil || center.hasAction(a.id) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(ink.opacity(0.35))
            }
            Button { withAnimation { center.remove(a.id) } } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(ink.opacity(0.4))
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("Gỡ khỏi notch", "Remove from notch"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: Theme.isF1 ? 4 : Theme.isPixel ? 0 : 10)
            .fill(Theme.isF1 ? Racing.graphite : ink.opacity(0.06)))
        .overlay(alignment: .leading) {
            if Theme.isF1 { Rectangle().fill(AlertCard.color(a.tone)).frame(width: 3).padding(.vertical, 6) }
        }
        .opacity(a.ended ? 0.75 : 1)
        .contentShape(Rectangle())
        .onTapGesture { center.open(a) }
    }
}
