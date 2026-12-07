import AppKit
import SwiftUI

/// Thống kê ẩn danh: tối đa một ping mỗi ngày (UTC) lên Worker roost-stats. Chi tiết: docs/ANALYTICS.md.
/// Chỉ gồm mã cài đặt ngẫu nhiên, phiên bản, macOS, chip, ngôn ngữ, giao diện, tính năng đang bật,
/// số lần dùng và số lần crash. Không nội dung, tên, đường dẫn hay IP. Tắt ở Cài đặt › Chung.
/// Không timer: gửi lúc mở app, lúc máy thức dậy và lúc mở notch, nếu hôm nay chưa gửi.
@MainActor
final class Stats: ObservableObject {
    static let shared = Stats()

    static let endpoint = URL(string: ProcessInfo.processInfo.environment["ROOST_STATS_URL"]
                              ?? "https://roost-stats.toan-le.workers.dev/v1/ping")!

    enum Event: String {
        case notchOpen = "notch_open", permission, question, claudeTurn = "claude_turn", codexTurn = "codex_turn"
        case live, push, trayFile = "tray_file"
        case teamMessage = "team_message", teamKnock = "team_knock", teamFile = "team_file"
        case raiAsk = "rai_ask", raiLookup = "rai_lookup"
    }

    private enum Key {
        static let enabled = "stats.enabled", install = "stats.install", first = "stats.first"
        static let counts = "stats.counts", crashes = "stats.crashes", unclean = "stats.unclean"
        static let running = "stats.running", lastSent = "stats.lastSent"
    }

    @Published var enabled: Bool {
        didSet {
            d.set(enabled, forKey: Key.enabled)
            if enabled { start() } else { reset() }
        }
    }

    private let d = UserDefaults.standard
    private var inFlight = false
    private var lastAttempt: Date?
    private var started = false
    /// Chụp ảnh giao diện hoặc ROOST_NO_STATS=1: không đếm, không gửi.
    private let disabledByEnv: Bool = {
        let env = ProcessInfo.processInfo.environment
        return env["ROOST_SNAPSHOT_DIR"].map { !$0.isEmpty } ?? false || env["ROOST_NO_STATS"] == "1"
    }()

    private init() {
        enabled = UserDefaults.standard.object(forKey: Key.enabled) as? Bool ?? true
    }

    /// Gọi một lần lúc mở app.
    func start() {
        guard enabled, !disabledByEnv, !started else { return }
        started = true
        // Lần chạy trước không tới được willTerminate: crash, Force Quit, mất điện.
        if d.bool(forKey: Key.running) { d.set(d.integer(forKey: Key.unclean) + 1, forKey: Key.unclean) }
        d.set(true, forKey: Key.running)
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            UserDefaults.standard.set(false, forKey: Key.running)
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Stats.shared.sendIfDue() }
        }
        // Sau CrashReport.checkOnLaunch (4 s) để ping đầu tiên có luôn crash vừa rồi.
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { MainActor.assumeIsolated { Stats.shared.sendIfDue() } }
    }

    func bump(_ event: Event) {
        guard enabled, !disabledByEnv else { return }
        var counts = d.dictionary(forKey: Key.counts) as? [String: Int] ?? [:]
        counts[event.rawValue, default: 0] += 1
        d.set(counts, forKey: Key.counts)
        if event == .notchOpen { sendIfDue() }
    }

    /// CrashReport thấy file crash mới của Roost.
    func crashed() {
        guard enabled, !disabledByEnv else { return }
        d.set(d.integer(forKey: Key.crashes) + 1, forKey: Key.crashes)
    }

    private func reset() {
        for k in [Key.counts, Key.crashes, Key.unclean, Key.lastSent] { d.removeObject(forKey: k) }
    }

    // MARK: - Gửi

    private static var today: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    func sendIfDue() {
        guard enabled, !disabledByEnv, !inFlight, d.string(forKey: Key.lastSent) != Self.today else { return }
        // Lỗi mạng: thử lại ở lần kích hoạt sau, nhưng không quá một lần mỗi giờ.
        if let last = lastAttempt, Date().timeIntervalSince(last) < 3600 { return }
        lastAttempt = Date()
        inFlight = true
        let payload = self.payload()
        let sentCounts = payload["counts"] as? [String: Int] ?? [:]
        let sentCrashes = payload["crashes"] as? Int ?? 0, sentUnclean = payload["unclean"] as? Int ?? 0
        let day = Self.today
        Task.detached(priority: .utility) {
            let ok = await Self.post(payload)
            await MainActor.run {
                let s = Stats.shared
                s.inFlight = false
                guard ok else { return }
                s.d.set(day, forKey: Key.lastSent)
                // Trừ đúng phần đã gửi: lượt dùng phát sinh trong lúc gửi để dành cho ping sau.
                var counts = s.d.dictionary(forKey: Key.counts) as? [String: Int] ?? [:]
                for (k, n) in sentCounts { counts[k] = max((counts[k] ?? 0) - n, 0) }
                s.d.set(counts.filter { $0.value > 0 }, forKey: Key.counts)
                s.d.set(max(s.d.integer(forKey: Key.crashes) - sentCrashes, 0), forKey: Key.crashes)
                s.d.set(max(s.d.integer(forKey: Key.unclean) - sentUnclean, 0), forKey: Key.unclean)
            }
        }
    }

    nonisolated private static func post(_ payload: [String: Any]) async -> Bool {
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return false }
        var req = URLRequest(url: endpoint, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (_, resp) = try? await session.data(for: req) else { return false }
        return ((resp as? HTTPURLResponse)?.statusCode ?? 0) / 100 == 2
    }

    /// Đúng những gì được gửi (Cài đặt › Chung › Xem dữ liệu gửi hiện nguyên văn).
    func payload() -> [String: Any] {
        let install = d.string(forKey: Key.install) ?? {
            let id = UUID().uuidString.lowercased()
            d.set(id, forKey: Key.install)
            return id
        }()
        let first = d.string(forKey: Key.first) ?? {
            let day = Self.today
            d.set(day, forKey: Key.first)
            return day
        }()
        let v = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        return [
            "v": 1, "install": install, "first": first,
            "ver": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0",
            "os": "\(v.majorVersion).\(v.minorVersion)", "arch": arch,
            "lang": Lang.isVietnamese ? "vi" : "en",
            "theme": Self.name(Theme.current.rawValue),
            "features": features(),
            "counts": (d.dictionary(forKey: Key.counts) as? [String: Int] ?? [:]).filter { $0.value > 0 },
            "crashes": min(d.integer(forKey: Key.crashes), 1000),
            "unclean": min(d.integer(forKey: Key.unclean), 1000),
        ]
    }

    /// Tính năng đang bật, chỉ tên (không giá trị cài đặt nào khác).
    private func features() -> [String] {
        let s = SettingsStore.shared
        func flag(_ key: String, _ fallback: Bool) -> Bool { d.object(forKey: key) as? Bool ?? fallback }
        var out = s.enabledTabs.map { "tab_" + Self.name($0.rawValue) }
        if flag("lyrics.enabled", true) { out.append("lyrics") }
        if s.showPet { out.append("notch_pet") }
        if flag("desktopPet.enabled", false) { out.append("desktop_pet") }
        if flag("alerts.live", true) { out.append("live_activity") }
        if flag("team.enabled", false) { out.append(TeamLink.shared.onTrialServer ? "teamlink_trial" : "teamlink_own") }
        if flag("portal.enabled", false) { out.append("portal") }
        if flag("chirp.hasToken", false) { out.append("chirp") }
        if flag("rai.hasKey", false) { out.append("rai") }
        if flag("prBase.enabled", false) { out.append("pr_watch") }
        if s.screenshotsToTray { out.append("screenshots_to_tray") }
        if ClaudeUsage.shared.hasData { out.append("claude_usage") }
        let home = FileManager.default.homeDirectoryForCurrentUser
        // Chỉ kiểm có dòng hook của Roost, không đọc hay gửi gì khác trong file.
        if let text = try? String(contentsOf: home.appendingPathComponent(".claude/settings.json"), encoding: .utf8),
           text.contains("roost-hook") || text.contains("notch-hook") { out.append("claude_hook") }
        if FileManager.default.fileExists(atPath: home.appendingPathComponent(".codex").path) { out.append("codex") }
        return out
    }

    /// Tên hợp lệ phía server: chữ thường, số, _ và . (tối đa 32 ký tự).
    private static func name(_ raw: String) -> String {
        let s = raw.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") }
        return String((s.first?.isLetter == true ? s : "x" + s).prefix(32))
    }
}

// MARK: - Cài đặt

/// Công tắc thống kê, dùng ở Cài đặt › Chung và màn hướng dẫn lần đầu.
struct StatsSection: View {
    @ObservedObject var stats = Stats.shared

    var body: some View {
        SSection(L("Thống kê ẩn danh", "Anonymous stats"),
                 note: L("Giúp biết có bao nhiêu người dùng, tính năng nào hay được dùng và bản nào hay lỗi. Không có nội dung, tên file, tên người hay địa chỉ IP. Mã nguồn công khai để bạn tự kiểm tra.",
                         "Shows how many people use Roost, which features get used and which versions crash. No content, file names, people's names or IP addresses. The source is public so you can check.")) {
            SToggleRow(icon: "chart.bar", title: L("Gửi thống kê ẩn danh", "Share anonymous stats"),
                       detail: L("Mỗi ngày một lần: phiên bản, macOS, giao diện, tính năng đang bật, số lần dùng và số lần crash.",
                                 "Once a day: version, macOS, theme, features turned on, usage counts and crash counts."),
                       divider: false, isOn: $stats.enabled)
            SRow("doc.text.magnifyingglass", L("Dữ liệu sẽ gửi", "What gets sent")) {
                Button(L("Xem", "Show")) { Self.showPayload() }.controlSize(.small)
            }
        }
    }

    @MainActor private static func showPayload() {
        let data = (try? JSONSerialization.data(withJSONObject: Stats.shared.payload(), options: [.prettyPrinted, .sortedKeys])) ?? Data()
        let alert = NSAlert()
        alert.messageText = L("Ping thống kê kế tiếp", "Next stats ping")
        alert.informativeText = L("Gửi tới \(Stats.endpoint.host ?? "") tối đa một lần mỗi ngày. \"install\" là mã ngẫu nhiên tạo trên máy này, không gắn với bạn.",
                                  "Sent to \(Stats.endpoint.host ?? "") at most once a day. \"install\" is a random ID made on this Mac, not tied to you.")
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 420, height: 260))
        text.string = String(decoding: data, as: UTF8.self)
        text.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        text.isEditable = false
        let scroll = NSScrollView(frame: text.frame)
        scroll.documentView = text
        scroll.hasVerticalScroller = true
        alert.accessoryView = scroll
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
