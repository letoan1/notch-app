import Foundation

// Số token Claude Code và Codex đã dùng, đọc từ file phiên trên máy (không gọi mạng):
// - Claude Code: ~/.claude/projects/**/*.jsonl, dòng "assistant" có message.usage (gộp theo message.id vì một tin được ghi nhiều lần).
// - Codex: ~/.codex/sessions/**/rollout-*.jsonl, sự kiện token_count (lấy phần tăng của total_token_usage).
// Chỉ đọc khi bảng Tokens / Chi phí đang mở; nhớ kết quả từng file theo (kích thước, giờ sửa) nên lần sau gần như tức thì.
@MainActor
final class AITokenStats: ObservableObject {
    static let shared = AITokenStats()

    struct Tokens: Equatable, Sendable {
        var input = 0, output = 0, cacheWrite = 0, cacheRead = 0
        var total: Int { input + output + cacheWrite + cacheRead }
        static func + (a: Tokens, b: Tokens) -> Tokens {
            Tokens(input: a.input + b.input, output: a.output + b.output, cacheWrite: a.cacheWrite + b.cacheWrite, cacheRead: a.cacheRead + b.cacheRead)
        }
    }

    struct Summary: Equatable, Sendable {
        var today = Tokens(), week = Tokens()
        /// Chi phí ước tính theo giá API (USD); nil khi không có bảng giá cho model nào.
        var costToday: Double?, costWeek: Double?
        /// Có model không biết giá (chi phí chỉ tính phần biết giá).
        var partialCost = false
    }

    @Published private(set) var claude = Summary()
    @Published private(set) var codex = Summary()
    @Published private(set) var loading = false
    @Published private(set) var updatedAt: Date?

    private init() {}

    func refresh() {
        guard !loading else { return }
        loading = true
        DispatchQueue.global(qos: .utility).async {
            let c = Self.scan(tool: .claude), x = Self.scan(tool: .codex)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.loading = false
                    self.updatedAt = Date()
                    if self.claude != c { self.claude = c }
                    if self.codex != x { self.codex = x }
                }
            }
        }
    }

    // MARK: - Quét (ngoài main thread)

    enum Tool: Sendable { case claude, codex }

    /// day ("yyyy-MM-dd" giờ máy) + model → tokens.
    typealias Buckets = [String: [String: Tokens]]
    private struct Cached { var size: Int; var mtime: Date; var buckets: Buckets }
    nonisolated(unsafe) private static var cache: [String: Cached] = [:]
    nonisolated private static let lock = NSLock()

    nonisolated private static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    nonisolated private static func scan(tool: Tool) -> Summary {
        let fm = FileManager.default
        let root = tool == .claude ? NSHomeDirectory() + "/.claude/projects" : CodexUsage.home + "/sessions"
        let since = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-6 * 86400)
        guard let walker = fm.enumerator(at: URL(fileURLWithPath: root), includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
                                         options: [.skipsHiddenFiles]) else { return Summary() }
        var merged: Buckets = [:]
        var seen = Set<String>()
        for case let url as URL in walker where url.pathExtension == "jsonl" {
            guard let v = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                  let mtime = v.contentModificationDate, mtime >= since else { continue }
            let size = v.fileSize ?? 0
            seen.insert(url.path)
            lock.lock(); let hit = cache[url.path]; lock.unlock()
            let buckets: Buckets
            if let hit, hit.size == size, hit.mtime == mtime {
                buckets = hit.buckets
            } else {
                buckets = tool == .claude ? parseClaude(url) : parseCodex(url)
                lock.lock(); cache[url.path] = Cached(size: size, mtime: mtime, buckets: buckets); lock.unlock()
            }
            for (day, models) in buckets {
                var dayMap = merged[day] ?? [:]
                for (m, t) in models { dayMap[m] = (dayMap[m] ?? Tokens()) + t }
                merged[day] = dayMap
            }
        }
        lock.lock(); cache = cache.filter { seen.contains($0.key) || !$0.key.hasPrefix(root) }; lock.unlock()

        let today = dayKey(Date())
        let weekDays = Set((0..<7).map { dayKey(Date().addingTimeInterval(-Double($0) * 86400)) })
        var s = Summary()
        var costToday = 0.0, costWeek = 0.0, priced = false
        for (day, models) in merged where weekDays.contains(day) {
            for (model, t) in models {
                s.week = s.week + t
                if day == today { s.today = s.today + t }
                if tool == .claude, let p = ClaudePrice.find(model) {
                    let c = p.cost(t)
                    costWeek += c
                    if day == today { costToday += c }
                    priced = true
                } else if t.total > 0 {
                    s.partialCost = true
                }
            }
        }
        if priced { s.costToday = costToday; s.costWeek = costWeek }
        return s
    }

    /// Duyệt từng dòng ở mức byte (memchr / memmem), chỉ trả về dòng chứa một trong các chuỗi cần tìm.
    /// Nhanh hơn nhiều so với đổi cả file thành String rồi split (file phiên có thể hàng trăm MB).
    nonisolated private static func forEachLine(_ url: URL, containing needles: [String], _ body: (Data) -> Void) {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), !data.isEmpty else { return }
        let keys = needles.map { Array($0.utf8) }
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.baseAddress else { return }
            let end = base + raw.count
            var start = base
            while start < end {
                let nl = memchr(start, 0x0A, end - start).map { UnsafeRawPointer($0) } ?? end
                let len = nl - start
                if len > 0, keys.contains(where: { k in k.withUnsafeBytes { memmem(start, len, $0.baseAddress, k.count) != nil } }) {
                    body(Data(bytes: start, count: len))
                }
                start = nl + 1
            }
        }
    }

    nonisolated private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    nonisolated private static let isoPlain = ISO8601DateFormatter()
    nonisolated private static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        return iso.date(from: s) ?? isoPlain.date(from: s)
    }

    nonisolated private static func int(_ any: Any?) -> Int { (any as? NSNumber)?.intValue ?? 0 }

    nonisolated private static func parseClaude(_ url: URL) -> Buckets {
        // message.id → (ngày, model, tokens): bản ghi sau cùng thắng.
        var byID: [String: (String, String, Tokens)] = [:]
        var anon = 0
        forEachLine(url, containing: ["\"usage\""]) { line in
            guard let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  obj["type"] as? String == "assistant",
                  let msg = obj["message"] as? [String: Any], let u = msg["usage"] as? [String: Any],
                  let at = date(obj["timestamp"] as? String) else { return }
            let model = msg["model"] as? String ?? "?"
            guard model != "<synthetic>" else { return }
            let t = Tokens(input: int(u["input_tokens"]), output: int(u["output_tokens"]),
                           cacheWrite: int(u["cache_creation_input_tokens"]), cacheRead: int(u["cache_read_input_tokens"]))
            let id = (msg["id"] as? String).map { $0 + ((obj["requestId"] as? String) ?? "") } ?? { anon += 1; return "anon\(anon)" }()
            byID[id] = (dayKey(at), model, t)
        }
        var out: Buckets = [:]
        for (day, model, t) in byID.values { out[day, default: [:]][model] = (out[day]?[model] ?? Tokens()) + t }
        return out
    }

    nonisolated private static func parseCodex(_ url: URL) -> Buckets {
        var out: Buckets = [:]
        var model = "gpt"
        var prev = Tokens()
        forEachLine(url, containing: ["\"turn_context\"", "\"total_token_usage\""]) { line in
            guard let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let payload = obj["payload"] as? [String: Any] else { return }
            if obj["type"] as? String == "turn_context" { model = payload["model"] as? String ?? model; return }
            guard let info = payload["info"] as? [String: Any], let u = info["total_token_usage"] as? [String: Any],
                  let at = date(obj["timestamp"] as? String) else { return }
            // input_tokens của OpenAI đã gồm phần cache.
            let cached = int(u["cached_input_tokens"])
            let now = Tokens(input: max(0, int(u["input_tokens"]) - cached), output: int(u["output_tokens"]), cacheWrite: 0, cacheRead: cached)
            let d = Tokens(input: max(0, now.input - prev.input), output: max(0, now.output - prev.output),
                           cacheWrite: 0, cacheRead: max(0, now.cacheRead - prev.cacheRead))
            prev = now
            guard d.total > 0 else { return }
            out[dayKey(at), default: [:]][model] = (out[dayKey(at)]?[model] ?? Tokens()) + d
        }
        return out
    }
}

/// Giá API Claude (USD / 1 triệu token) để ước tính chi phí. Ghi cache = 1,25 lần giá vào.
struct ClaudePrice: Sendable {
    let input: Double, output: Double, cacheRead: Double

    func cost(_ t: AITokenStats.Tokens) -> Double {
        (Double(t.input) * input + Double(t.output) * output + Double(t.cacheWrite) * input * 1.25 + Double(t.cacheRead) * cacheRead) / 1_000_000
    }

    /// Khớp theo đoạn trong tên model, đoạn cụ thể đứng trước.
    private static let table: [(String, ClaudePrice)] = [
        ("fable-5-2", .init(input: 8, output: 40, cacheRead: 0.2)),
        ("mythos-5-2", .init(input: 8, output: 40, cacheRead: 0.2)),
        ("fable", .init(input: 10, output: 50, cacheRead: 1)),
        ("mythos", .init(input: 10, output: 50, cacheRead: 1)),
        ("opus-5-5", .init(input: 4, output: 20, cacheRead: 0.2)),
        ("opus-5", .init(input: 5, output: 25, cacheRead: 0.5)),
        ("opus-4-8", .init(input: 5, output: 25, cacheRead: 0.5)),
        ("opus-4-7", .init(input: 5, output: 25, cacheRead: 0.5)),
        ("opus-4-6", .init(input: 5, output: 25, cacheRead: 0.5)),
        ("opus-4-5", .init(input: 5, output: 25, cacheRead: 0.5)),
        ("opus-4", .init(input: 15, output: 75, cacheRead: 1.5)),
        ("sonnet-5-5", .init(input: 2, output: 10, cacheRead: 0.1)),
        ("sonnet-5", .init(input: 2, output: 10, cacheRead: 0.2)),
        ("sonnet-4", .init(input: 3, output: 15, cacheRead: 0.3)),
        ("haiku-5-5", .init(input: 0.1, output: 0.5, cacheRead: 0.01)),
        ("haiku-4-5", .init(input: 1, output: 5, cacheRead: 0.1)),
        ("haiku-3-5", .init(input: 0.8, output: 4, cacheRead: 0.08)),
    ]

    static func find(_ model: String) -> ClaudePrice? {
        let m = model.lowercased()
        return table.first { m.contains($0.0) }?.1
    }
}
