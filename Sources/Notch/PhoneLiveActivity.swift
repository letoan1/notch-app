import AppKit

/// Live Activity của iPhone (Grab, Shopee…) mà macOS nhận qua Continuity, đưa lên cánh notch.
/// macOS không cho app ngoài đọc nội dung (ETA, tài xế): chỉ biết app nào, lúc bắt đầu, cập nhật,
/// kết thúc, đọc từ log của `liveactivitiesd` bằng `/usr/bin/log stream` (không cần sudo).
/// `log stream` chặn chờ sự kiện nên CPU khi rảnh ~0%. Xem docs/LIVE-ACTIVITY.md.
final class PhoneLiveActivities: @unchecked Sendable {   // trạng thái chỉ đổi trên `queue`
    static let shared = PhoneLiveActivities()

    /// Chuỗi đánh dấu trong predicate để dọn tiến trình `log` mồ côi (app bị kill -9).
    private static let marker = "roost-iphone-live"
    private static let predicate = """
        process == "liveactivitiesd" AND subsystem == "com.apple.activitykit" \
        AND (category == "activityManager" OR category == "replicatorParticipant" \
        OR category == "dismissParticipant" OR category == "outputParticipant") \
        AND NOT eventMessage == "\(marker)"
        """
    /// Không có cập nhật quá lâu thì tự gỡ (lỡ mất dòng kết thúc).
    private static let stale: TimeInterval = 3 * 3600
    private static let mirroringURL = "file:///System/Applications/iPhone%20Mirroring.app"

    private let queue = DispatchQueue(label: "roost.iphone-live")
    private var process: Process?
    private var buffer = Data()
    private var generation = 0
    private var restartDelay: TimeInterval = 5
    /// UUID activity iPhone đang hiện (để nhận dòng kết thúc / cập nhật chỉ có UUID).
    private var known: Set<String> = []

    private init() {
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.sync { self?.process?.terminate() }
        }
    }

    @MainActor func sync() {
        let on = AlertSettings.shared.live && AlertSettings.shared.iphoneLive
        queue.async { on ? self.start() : self.stop() }
    }

    func stop() {
        generation += 1
        process?.terminate()
        process = nil
        let ids = known
        known.removeAll()
        DispatchQueue.main.async {
            for id in ids { LiveActivityCenter.shared.remove("iphone:" + id) }
        }
    }

    private func start() {
        guard process == nil else { return }
        killOrphans()
        // Bắt lại activity đã bắt đầu trước khi Roost mở (đơn đang giao lúc khởi động lại).
        replay()
        launch()
    }

    private func killOrphans() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        p.arguments = ["-f", Self.marker]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
        p.waitUntilExit()
    }

    private func replay() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        p.arguments = ["show", "--last", "4h", "--style", "ndjson", "--predicate", Self.predicate]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        for line in data.split(separator: UInt8(ascii: "\n")) { handle(line: Data(line), quiet: true) }
    }

    private func launch() {
        generation += 1
        let gen = generation
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        p.arguments = ["stream", "--style", "ndjson", "--predicate", Self.predicate]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        buffer.removeAll()
        let started = Date()
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            if data.isEmpty { h.readabilityHandler = nil; return }
            self?.queue.async { self?.consume(data, gen: gen) }
        }
        p.terminationHandler = { [weak self] _ in
            self?.queue.async {
                guard let self, self.generation == gen else { return }
                self.process = nil
                // Chết sớm liên tục (máy không cho đọc log): giãn dần, tối đa 10 phút.
                self.restartDelay = Date().timeIntervalSince(started) > 60 ? 5 : min(self.restartDelay * 2, 600)
                self.queue.asyncAfter(deadline: .now() + self.restartDelay) {
                    guard self.generation == gen, self.process == nil else { return }
                    self.launch()
                }
            }
        }
        do { try p.run(); process = p } catch { process = nil }
    }

    private func consume(_ data: Data, gen: Int) {
        guard gen == generation else { return }
        buffer.append(data)
        while let nl = buffer.firstIndex(of: UInt8(ascii: "\n")) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            handle(line: Data(line), quiet: false)
        }
    }

    // MARK: - Đọc dòng log

    /// Dòng đầu `Filtering the log data…` không phải JSON: bỏ qua.
    private func handle(line: Data, quiet: Bool) {
        guard let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let msg = obj["eventMessage"] as? String,
              let event = Self.parse(msg) else { return }
        switch event {
        case let .start(id, bundle, started):
            known.insert(id)
            let (name, icon) = Self.appInfo(bundle)
            post(["action": "start", "id": "iphone:" + id, "title": name, "app": "iPhone",
                  "state": L("Đang diễn ra trên iPhone", "Live on your iPhone"),
                  "since": (started ?? Date()).timeIntervalSince1970, "icon": icon,
                  "open": Self.mirroringURL, "stale": Self.stale, "quiet": quiet])
        case let .update(id):
            guard known.contains(id) else { return }
            post(["action": "update", "id": "iphone:" + id, "stale": Self.stale])
        case let .end(id):
            guard known.remove(id) != nil else { return }
            post(["action": "end", "id": "iphone:" + id, "state": L("Đã kết thúc", "Finished"),
                  "quiet": quiet, "dismiss": quiet ? 0.0 : 8.0])
        }
    }

    private func post(_ obj: [String: Any]) {
        DispatchQueue.main.async { LiveActivityCenter.shared.handle(obj) }
    }

    enum Event: Equatable {
        case start(id: String, bundle: String, started: Date?)
        case update(id: String)
        case end(id: String)
    }

    private static let uuid = try! NSRegularExpression(pattern: "[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}")
    private static let topic = try! NSRegularExpression(pattern: "(?:topic: |process\\()([A-Za-z0-9._-]+)")
    private static let startedAt = try! NSRegularExpression(pattern: "started: (\\d{4}-\\d\\d-\\d\\d \\d\\d:\\d\\d:\\d\\d [+-]\\d{4})")
    /// Kết thúc thật (đơn Grab): `Stopping activity: <UUID>`, `Activity discarded: <UUID>`,
    /// `Ephemeral activity ended <UUID>`. Thêm vài động từ dự phòng cho bản macOS khác.
    private static let ending = try! NSRegularExpression(
        pattern: "\\b(stopping activity|discarded|ended|did end|end(ing)? activity|dismiss(ed|ing)?|remov(e|ed|ing)|delet(e|ed|ing))\\b",
        options: .caseInsensitive)

    static func parse(_ msg: String) -> Event? {
        func first(_ re: NSRegularExpression, group: Int = 0) -> String? {
            let r = NSRange(msg.startIndex..., in: msg)
            guard let m = re.firstMatch(in: msg, range: r), let g = Range(m.range(at: group), in: msg) else { return nil }
            return String(msg[g])
        }
        guard let id = first(uuid) else { return nil }
        if msg.hasPrefix("Starting activity:") {
            // Chỉ activity từ iPhone; activity của app trên chính máy Mac thì macOS tự hiện.
            guard msg.contains("remote("), let bundle = first(topic, group: 1) else { return nil }
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
            return .start(id: id, bundle: bundle, started: first(startedAt, group: 1).flatMap(f.date(from:)))
        }
        if msg.hasPrefix("Updating activity:") { return .update(id: id) }
        if msg.contains("did start") || msg.contains("creating activity") || msg.contains("updating activity") { return nil }
        let r = NSRange(msg.startIndex..., in: msg)
        if ending.firstMatch(in: msg, range: r) != nil { return .end(id: id) }
        return nil
    }

    /// Tên hiện trên notch và SF Symbol theo bundle ID của app iPhone.
    static func appInfo(_ bundle: String) -> (String, String) {
        let b = bundle.lowercased()
        if b.contains("grab") { return ("Grab", "takeoutbag.and.cup.and.straw.fill") }
        if b.contains("shopee") { return ("Shopee", "shippingbox.fill") }
        if b.contains("xanhsm") || b.contains("gsm") { return ("Xanh SM", "car.fill") }
        if b.hasPrefix("com.apple.") {
            if b.contains("maps") { return (L("Bản đồ", "Maps"), "map.fill") }
            if b.contains("clock") || b.contains("timer") { return (L("Hẹn giờ", "Timer"), "timer") }
        }
        let name = bundle.split(separator: ".").last.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? bundle
        return (String(name.prefix(30)), "iphone.radiowaves.left.and.right")
    }
}
