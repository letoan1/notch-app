import Foundation
import os

/// Chỉ bật khi chạy với ROOST_WATCHDOG=1: ghi log mỗi lần main thread bận quá 50 ms, để tìm chỗ giật
/// khi không có Instruments. Tắt mặc định nên không tốn gì với người dùng.
///   ROOST_WATCHDOG=1 /Applications/Roost.app/Contents/MacOS/Roost
///   /usr/bin/log stream --predicate 'subsystem == "io.github.letoan1.roost" && category == "watchdog"'
enum MainThreadWatchdog {
    private static let threshold: TimeInterval = 0.05

    static func startIfRequested() {
        guard ProcessInfo.processInfo.environment["ROOST_WATCHDOG"] == "1" else { return }
        let thread = Thread { run() }
        thread.name = "roost.watchdog"
        thread.qualityOfService = .utility
        thread.start()
    }

    /// Gửi một khối rỗng sang main rồi chờ; main không chạy kịp trong 50 ms thì đợi tới khi chạy và ghi thời lượng.
    private static func run() {
        let log = Logger(subsystem: "io.github.letoan1.roost", category: "watchdog")
        log.notice("watchdog on, threshold \(Int(threshold * 1000)) ms")
        while true {
            let sent = ProcessInfo.processInfo.systemUptime
            let done = DispatchSemaphore(value: 0)
            DispatchQueue.main.async { done.signal() }
            if done.wait(timeout: .now() + threshold) == .timedOut {
                done.wait()
                let ms = Int((ProcessInfo.processInfo.systemUptime - sent) * 1000)
                log.fault("main thread blocked \(ms) ms")
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
    }
}
