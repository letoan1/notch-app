import AppKit
import Quartz

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: NotchController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        MainThreadWatchdog.startIfRequested()
        // Chirp (đồng bộ sau 6 s) / TeamLink (3 s) sẽ cần token: nạp kho trước ở luồng nền, khỏi chặn main lúc đó.
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "chirp.hasToken") || defaults.bool(forKey: "team.enabled") { Keychain.prewarm() }
        // App nền không có menu Edit → ⌘C / ⌘V / ⌘X / ⌘A không tới được ô nhập. Menu chính không hiện ra
        // (app không có thanh menu), chỉ để phím tắt có chỗ đi qua.
        NSApp.mainMenu = Self.editMenu()
        let controller = NotchController()
        self.controller = controller
        _ = AppUpdater.shared
        DesktopPet.shared.start(media: controller.media)
        // Chế độ chụp giao diện: không lời chào, không đồng bộ mạng; chụp xong tự thoát.
        if let dir = ProcessInfo.processInfo.environment["ROOST_SNAPSHOT_DIR"], !dir.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                MainActor.assumeIsolated { controller.runSnapshots(to: URL(fileURLWithPath: dir)) }
            }
            return
        }
        // Lời chào trên notch trước; nút "Bắt đầu" (hoặc thẻ tự thu) mới mở màn hướng dẫn lần đầu.
        if !controller.launchWelcome() { OnboardingWindowController.shared.showIfNeeded() }
        FocusTimer.shared.restoreAlarm()
        Stats.shared.start()
        // Lần mở sau một crash: hỏi có mở GitHub issue điền sẵn không (không tự gửi gì).
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { MainActor.assumeIsolated { CrashReport.checkOnLaunch() } }
        // Chirp: đồng bộ thẻ + hẹn 30 phút một lần (không làm gì nếu chưa có token).
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { MainActor.assumeIsolated { Task { await ChirpClient.shared.sync(force: true) } } }
        // TeamLink: mở WebSocket nếu đã bật (tắt thì không làm gì, không đọc Keychain).
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { MainActor.assumeIsolated { if TeamLink.shared.enabled { TeamLink.shared.sync() } } }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { TeamLink.shared.flushDrafts() }
    }

    private static func editMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        appItem.submenu = NSMenu()
        main.addItem(appItem)
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        for (title, action, key, mods) in [
            ("Undo", "undo:", "z", NSEvent.ModifierFlags.command), ("Redo", "redo:", "z", [.command, .shift]),
            ("Cut", "cut:", "x", .command), ("Copy", "copy:", "c", .command),
            ("Paste", "paste:", "v", .command), ("Select All", "selectAll:", "a", .command),
        ] {
            let item = NSMenuItem(title: title, action: Selector(action), keyEquivalent: key)
            item.keyEquivalentModifierMask = mods
            edit.addItem(item)
        }
        editItem.submenu = edit
        main.addItem(editItem)
        return main
    }

    // Quick Look của khay: panel tìm controller trong responder chain (kết thúc ở app delegate).
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated { TrayQuickLook.shared.attach(panel) }
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated { TrayQuickLook.shared.detach(panel) }
    }
}

// Dữ liệu bản cũ "Notch" → Roost, trước khi bất kỳ thứ gì đọc UserDefaults / Application Support
// (kể cả màn chào: cờ "onboarded" phải có trước).
// Roost --karaoke-selftest <file nhạc> <thư mục ra>: tự kiểm âm thanh karaoke rồi thoát (không mở giao diện).
#if DEBUG
if CommandLine.arguments.contains("--system-stats-selftest") {
    MainActor.assumeIsolated { SystemStats.selfTest() }
    exit(0)
}
if CommandLine.arguments.contains("--stats-selftest") {
    MainActor.assumeIsolated { Stats.selfTest() }
    exit(0)
}
if CommandLine.arguments.contains("--racing-selftest") {
    MainActor.assumeIsolated { RacingSelfTest.run() }
    exit(0)
}
#endif
KaraokeSelfTest.runIfRequested()
KaraokeSelfTest.runTapTestIfRequested()

let instanceLock: RoostInstanceLock? = {
    do {
        guard let lock = try RoostInstanceLock.acquireForCurrentUser() else { exit(EXIT_SUCCESS) }
        return lock
    } catch {
        NSLog("Roost could not acquire its instance lock: %@", error.localizedDescription)
        return nil
    }
}()

// NSLog của app không vào log hệ thống: ghi ra ~/Library/Logs/Roost.log (chỉ dòng chẩn đoán karaoke, mở lại app thì làm mới).
if !CommandLine.arguments.contains(where: { $0.hasSuffix("selftest") }) {
    freopen(NSHomeDirectory() + "/Library/Logs/Roost.log", "w", stderr)
}
RoostMigration.run()

// pkill / build.sh gửi SIGTERM: thoát qua NSApp.terminate để dọn tiến trình con (MediaRemote stream).
signal(SIGTERM, SIG_IGN)
let sigterm = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
sigterm.setEventHandler { NSApp.terminate(nil) }
sigterm.resume()

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
withExtendedLifetime(instanceLock) { app.run() }
