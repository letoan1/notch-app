import CoreServices
import Foundation
import SwiftUI

// Mức dùng Codex (CLI hoặc Codex trong ChatGPT.app). Codex ghi `rate_limits` vào sự kiện token_count của file phiên
// ~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl sau mỗi lượt. Roost chỉ đọc đuôi file mới nhất: không gọi mạng,
// không đọc auth.json. Chỉ theo dõi (FSEvents) khi có chỗ đang hiện số liệu.
@MainActor
final class CodexUsage: ObservableObject {
    static let shared = CodexUsage()

    typealias Limit = ClaudeUsage.Limit

    @Published private(set) var fiveHour: Limit?
    @Published private(set) var weekly: Limit?
    /// "plus", "pro"…
    @Published private(set) var plan: String?
    /// Lúc Codex ghi số liệu (giờ của dòng trong file phiên).
    @Published private(set) var updatedAt: Date?

    var hasData: Bool { fiveHour != nil || weekly != nil }

    nonisolated static var home: String {
        ProcessInfo.processInfo.environment["CODEX_HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? NSHomeDirectory() + "/.codex"
    }
    /// Máy có dùng Codex không (để ẩn hẳn phần Codex nếu không).
    static var installed: Bool { FileManager.default.fileExists(atPath: home + "/sessions") }

    private var demand = 0
    private var stream: FSEventStreamRef?
    private var pending = false

    private init() {}

    func retain() {
        demand += 1
        if demand == 1 { reload(); watch() }
    }

    func release() {
        demand = max(0, demand - 1)
        if demand == 0 { unwatch() }
    }

    func reload() {
        guard !pending else { return }
        pending = true
        DispatchQueue.global(qos: .utility).async {
            let snap = Self.latest()
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.pending = false; if let snap { self.apply(snap) } }
            }
        }
    }

    private func apply(_ s: Snapshot) {
        let now = Date()
        // Mốc đặt lại đã qua: coi như về 0.
        func fresh(_ l: Limit?) -> Limit? { l.map { $0.resetsAt <= now ? Limit(usedPercent: 0, resetsAt: $0.resetsAt) : $0 } }
        RaceStrategy.shared.observe("Codex", five:s.fiveHour, week:s.weekly, at:s.at ?? now)
        if fiveHour != fresh(s.fiveHour) { fiveHour = fresh(s.fiveHour) }
        if weekly != fresh(s.weekly) { weekly = fresh(s.weekly) }
        if plan != s.plan { plan = s.plan }
        if updatedAt != s.at { updatedAt = s.at }
    }

    // MARK: - FSEvents

    private func watch() {
        guard stream == nil, Self.installed else { return }
        var ctx = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let cb: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            let me = Unmanaged<CodexUsage>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { me.reload() }
        }
        guard let s = FSEventStreamCreate(nil, cb, &ctx, [Self.home + "/sessions"] as CFArray,
                                          FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 3,
                                          FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone)) else { return }
        FSEventStreamSetDispatchQueue(s, .main)
        FSEventStreamStart(s)
        stream = s
    }

    private func unwatch() {
        guard let s = stream else { return }
        FSEventStreamStop(s)
        FSEventStreamInvalidate(s)
        FSEventStreamRelease(s)
        stream = nil
    }

    // MARK: - Đọc file phiên (ngoài main thread)

    struct Snapshot: Sendable { var fiveHour: Limit?; var weekly: Limit?; var plan: String?; var at: Date? }

    /// File phiên mới nhất: đi theo thư mục năm / tháng / ngày lớn nhất, lấy file sửa gần nhất.
    nonisolated static func newestRollouts() -> [URL] {
        let fm = FileManager.default
        func children(_ url: URL) -> [URL] {
            ((try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? [])
        }
        let dir = URL(fileURLWithPath: home + "/sessions")
        // Hai ngày gần nhất là đủ (phiên qua nửa đêm vẫn ghi vào file của ngày bắt đầu).
        var days: [URL] = []
        let years = children(dir).filter(\.hasDirectoryPath).sorted { $0.lastPathComponent > $1.lastPathComponent }
        outer: for y in years {
            for m in children(y).filter(\.hasDirectoryPath).sorted(by: { $0.lastPathComponent > $1.lastPathComponent }) {
                for d in children(m).filter(\.hasDirectoryPath).sorted(by: { $0.lastPathComponent > $1.lastPathComponent }) {
                    days.append(d)
                    if days.count >= 2 { break outer }
                }
            }
        }
        func modified(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        return days.flatMap { children($0).filter { $0.pathExtension == "jsonl" } }
            .sorted { modified($0) > modified($1) }
    }

    nonisolated static func latest() -> Snapshot? {
        for url in newestRollouts().prefix(4) {
            if let s = lastRateLimits(in: url) { return s }
        }
        return nil
    }

    /// Đọc tối đa 512 KB cuối file, tìm dòng token_count cuối cùng có rate_limits.
    nonisolated static func lastRateLimits(in url: URL) -> Snapshot? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        let chunk: UInt64 = 512 * 1024
        try? h.seek(toOffset: size > chunk ? size - chunk : 0)
        guard let data = try? h.readToEnd(), let text = String(data: data, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n").reversed() where line.contains("\"rate_limits\"") {
            guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
            let payload = obj["payload"] as? [String: Any] ?? obj
            guard let rl = payload["rate_limits"] as? [String: Any] else { continue }
            let at = (obj["timestamp"] as? String).flatMap(parseDate)
            var snap = Snapshot(plan: rl["plan_type"] as? String, at: at)
            for key in ["primary", "secondary"] {
                guard let w = rl[key] as? [String: Any],
                      let used = (w["used_percent"] as? NSNumber)?.doubleValue else { continue }
                var reset: Date?
                if let r = (w["resets_at"] as? NSNumber)?.doubleValue { reset = Date(timeIntervalSince1970: r) }
                else if let r = (w["resets_in_seconds"] as? NSNumber)?.doubleValue { reset = (at ?? Date()).addingTimeInterval(r) }
                guard let reset else { continue }
                let limit = Limit(usedPercent: min(max(used, 0), 100), resetsAt: reset)
                let minutes = (w["window_minutes"] as? NSNumber)?.intValue ?? (key == "primary" ? 300 : 10080)
                if minutes <= 24 * 60 { snap.fiveHour = limit } else { snap.weekly = limit }
            }
            if snap.fiveHour != nil || snap.weekly != nil { return snap }
        }
        return nil
    }

    nonisolated private static func parseDate(_ s: String) -> Date? {
        let trimmed = s.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        return ISO8601DateFormatter().date(from: trimmed)
    }
}

/// Cài đặt › Mức dùng: các hạn mức Codex, cùng kiểu với Claude.
struct CodexUsageRows: View {
    @ObservedObject var codex = CodexUsage.shared
    @ObservedObject var extras = ClaudeExtras.shared

    var body: some View {
        Group {
            if codex.hasData {
                ForEach(rows, id: \.0) { title, l in
                    HStack(spacing: 10) {
                        UsageGauge(limit: l, style: extras.usageStyle, show: extras.usageShow, size: 20, lineWidth: 3,
                                   track: Color.secondary.opacity(0.25))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(title).font(.callout.weight(.medium))
                            Text(ClaudeUsage.resetText(l.resetsAt)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        let pct = Int((ClaudeUsage.fraction(l, show: extras.usageShow) * 100).rounded())
                        Text(extras.usageShow == .used ? L("đã dùng \(pct)%", "\(pct)% used") : L("còn \(pct)%", "\(pct)% left"))
                            .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                if let at = codex.updatedAt {
                    let plan = codex.plan.map { " (\($0.capitalized))" } ?? ""
                    Text(L("Codex ghi lúc \(at.formatted(date: .abbreviated, time: .shortened))\(plan)", "Written by Codex \(at.formatted(date: .abbreviated, time: .shortened))\(plan)"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text(L("Chưa có số liệu. Gửi một tin nhắn trong Codex rồi quay lại đây.", "No data yet. Send one message in Codex, then come back."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear { codex.retain() }
        .onDisappear { codex.release() }
    }

    private var rows: [(String, ClaudeUsage.Limit)] {
        [(L("Giới hạn 5 giờ", "5-hour limit"), codex.fiveHour), (L("Giới hạn tuần", "Weekly limit"), codex.weekly)]
            .compactMap { t, l in l.map { (t, $0) } }
    }
}
