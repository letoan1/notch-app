import Foundation

/// Máy có dùng Claude Code (có phiên trong ~/.claude/projects 14 ngày gần đây) mà chưa có hook của Roost:
/// thả một thẻ có nút Cài. Chỉ kiểm tra lúc mở app, tối đa 2 lần, cách nhau ít nhất 2 ngày.
/// Người dùng từng gỡ hook (ClaudeHookInstaller.uninstall) thì không nhắc nữa.
@MainActor
enum ClaudeHookNudge {
    static let countKey = "claudeHookNudge.count"
    private static let lastKey = "claudeHookNudge.last"
    private static let maxTimes = 2

    /// Gọi lúc mở app: đợi màn chào / lời chào xong rồi mới xét.
    static func scheduleCheck(after seconds: TimeInterval = 40) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated { check() } }
    }

    private static func check() {
        let d = UserDefaults.standard
        guard d.integer(forKey: countKey) < maxTimes else { return }
        if let last = d.object(forKey: lastKey) as? Date, Date().timeIntervalSince(last) < 2 * 86400 { return }
        // Màn chào lần đầu đã có mục cài hook: không nhắc trùng.
        let onboarding = OnboardingWindowController.shared
        guard !onboarding.needsOnboarding, !onboarding.isOpen else { return }
        let projects = ClaudeActivity.shared.projects
        DispatchQueue.global(qos: .utility).async {
            guard usesClaudeCode(), !hasHook(projects) else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let d = UserDefaults.standard
                    d.set(d.integer(forKey: countKey) + 1, forKey: countKey)
                    d.set(Date(), forKey: lastKey)
                    post()
                }
            }
        }
    }

    private static func post() {
        AlertCenter.shared.post(NotchAlert(
            kind: .claudeHook, title: L("Duyệt Claude Code trên notch", "Approve Claude Code on the notch"),
            subtitle: L("Bạn có dùng Claude Code nhưng chưa cài hook của Roost.", "You use Claude Code, but Roost's hook isn't set up yet."),
            icon: .symbol("hand.raised.fill"), tone: .blue, priority: 1, duration: 20,
            action: .claudeSettings,
            button: L("Cài hook", "Install"), buttonAction: .installClaudeHook))
    }

    /// Nút Cài trên thẻ: gộp hook vào ~/.claude/settings.json rồi báo kết quả.
    static func install() {
        UserDefaults.standard.set(maxTimes, forKey: countKey)
        switch ClaudeHookInstaller.install() {
        case .installed, .alreadyThere:
            AlertCenter.shared.post(NotchAlert(
                kind: .claudeHook, title: L("Đã cài hook", "Hook installed"),
                subtitle: L("Mở phiên Claude Code mới, lần sau xin quyền sẽ hiện ngay trên notch.",
                            "Start a new Claude Code session and its permission requests will show up here."),
                icon: .symbol("checkmark.circle.fill"), tone: .green, priority: 1, duration: 8,
                action: .claudeSettings))
        case let .failed(why):
            AlertCenter.shared.post(NotchAlert(
                kind: .claudeHook, title: L("Chưa cài được hook", "Couldn't install the hook"),
                subtitle: why, icon: .symbol("exclamationmark.triangle.fill"), tone: .red, priority: 1, duration: 12,
                action: .claudeSettings))
        }
    }

    /// Có file phiên Claude Code nào sửa trong 14 ngày qua. Chỉ xem ngày sửa, không đọc nội dung.
    nonisolated private static func usesClaudeCode() -> Bool {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: NSHomeDirectory() + "/.claude/projects")
        let since = Date().addingTimeInterval(-14 * 86400)
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        guard let dirs = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: keys, options: .skipsHiddenFiles) else { return false }
        for dir in dirs {
            let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys, options: .skipsHiddenFiles)) ?? []
            for f in files where f.pathExtension == "jsonl" {
                if let m = try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, m > since { return true }
            }
        }
        return false
    }

    nonisolated private static func hasHook(_ projects: [String]) -> Bool {
        ClaudeHookDetector.scan(projects: projects).contains { $0.events.contains("PermissionRequest") && $0.file != CodexHooks.file }
    }
}
