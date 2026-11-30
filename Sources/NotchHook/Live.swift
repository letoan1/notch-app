import Foundation

// `roost live …`: Live Activity trên cánh notch. Gửi một dòng JSON {"notch_event": "Live", "action": …}
// qua cùng socket với hook Claude. Giao thức: docs/LIVE-ACTIVITY.md.

/// PID lệnh con của `roost live run`, để chuyển tiếp SIGTERM / SIGHUP.
var liveChild: pid_t = 0

func runLive(_ list: [String]) -> Never {
    let action = list.first ?? ""
    let rest = Array(list.dropFirst())
    switch action {
    case "start", "update", "end", "clear":
        var msg = parseLive(rest, action: action)
        var generated: String?
        if action == "start", msg["id"] == nil {
            generated = String(UUID().uuidString.prefix(8)).lowercased()
            msg["id"] = generated
        }
        guard sendLive(msg) else { fail() }
        // `ID=$(roost live start "…")`: chỉ in khi ID do lệnh tự tạo.
        if let generated { FileHandle.standardOutput.write(Data((generated + "\n").utf8)) }
        exit(0)
    case "run":
        runLiveCommand(rest)
    default:
        fail("không biết lệnh live \"\(action)\". Xem roost live --help")
    }
}

/// Đọc tham số giống `roost push`: chữ tự do là tiêu đề, cờ dạng `--x giá trị` hoặc `--x=giá trị`.
func parseLive(_ list: [String], action: String) -> [String: Any] {
    var out: [String: Any] = ["notch_event": "Live", "action": action]
    var words: [String] = []
    let valued: Set = ["id", "state", "value", "progress", "eta", "icon", "tone", "open", "app", "stale", "dismiss"]
    var i = 0
    while i < list.count {
        let arg = list[i]
        i += 1
        guard arg.hasPrefix("--"), arg.count > 2 else { words.append(arg); continue }
        var name = String(arg.dropFirst(2))
        var value: String?
        if let eq = name.firstIndex(of: "=") {
            value = String(name[name.index(after: eq)...])
            name = String(name[..<eq])
        }
        switch name {
        case "alert", "quiet":
            out[name] = true
        case _ where valued.contains(name):
            if value == nil {
                guard i < list.count else { fail("thiếu giá trị cho --\(name)") }
                value = list[i]
                i += 1
            }
            out[name] = value!
        default:
            fail("không biết tuỳ chọn --\(name). Xem roost live --help")
        }
    }
    if let text = out["progress"] as? String {
        if text.isEmpty || text == "none" {
            out["progress"] = -1.0
        } else {
            guard let n = Double(text.replacingOccurrences(of: "%", with: "")), n.isFinite else { fail("--progress phải là số 0-100") }
            out["progress"] = min(max(n, 0), 100)
        }
    }
    for key in ["stale", "dismiss"] {
        guard let text = out[key] as? String else { continue }
        guard let n = Double(text), n.isFinite, n >= 0 else { fail("--\(key) phải là số giây") }
        out[key] = n
    }
    if let text = out["eta"] as? String {
        guard let t = parseETA(text) else { fail("--eta không hiểu \"\(text)\". Ví dụ: 15m, 1h30m, 18:45") }
        out["eta"] = t
    }
    if let tone = out["tone"] as? String, !["red", "green", "yellow", "blue"].contains(tone) {
        fail("--tone chỉ nhận red, green, yellow, blue")
    }
    let title = words.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    if !title.isEmpty { out["title"] = title }
    switch action {
    case "start":
        guard !title.isEmpty else { fail("thiếu tiêu đề. Ví dụ: roost live start \"Đơn hàng\" --eta 20m") }
    case "update", "end":
        guard out["id"] != nil else { fail("\(action) cần --id") }
    default: break
    }
    return out
}

/// "15m", "90s", "1h30m", "2h", "18:45", Unix time, hoặc "none" (xoá) → Unix time (0 = xoá).
func parseETA(_ raw: String) -> Double? {
    let text = raw.trimmingCharacters(in: .whitespaces).lowercased()
    if text.isEmpty || text == "none" { return 0 }
    let now = Date()
    if let n = Double(text), n > 1_000_000_000 { return n }
    let clock = text.split(separator: ":")
    if clock.count == 2, let h = Int(clock[0]), let m = Int(clock[1]), (0..<24).contains(h), (0..<60).contains(m) {
        let cal = Calendar.current
        guard var date = cal.date(bySettingHour: h, minute: m, second: 0, of: now) else { return nil }
        if date < now.addingTimeInterval(-60) { date = cal.date(byAdding: .day, value: 1, to: date) ?? date }
        return date.timeIntervalSince1970
    }
    // Số trơn = phút.
    if let n = Double(text), n >= 0 { return now.addingTimeInterval(n * 60).timeIntervalSince1970 }
    var total: Double = 0
    var number = ""
    var matched = false
    for ch in text {
        if ch.isNumber || ch == "." { number.append(ch); continue }
        guard let n = Double(number) else { return nil }
        switch ch {
        case "h", "g": total += n * 3600
        case "m", "p": total += n * 60
        case "s": total += n
        default: return nil
        }
        number = ""
        matched = true
    }
    guard matched, number.isEmpty else { return nil }
    return now.addingTimeInterval(total).timeIntervalSince1970
}

/// Gửi một dòng JSON tới app, không chờ trả lời. Tối đa ~2 giây.
@discardableResult
func sendLive(_ message: [String: Any]) -> Bool {
    guard var line = try? JSONSerialization.data(withJSONObject: message) else { return false }
    line.append(0x0A)
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return false }
    defer { close(fd) }
    var one: Int32 = 1
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
    _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(socketPath.utf8)
    guard pathBytes.count < MemoryLayout.size(ofValue: addr.sun_path) else { return false }
    withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: pathBytes) }
    let rc = withUnsafePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    if rc != 0 {
        guard errno == EINPROGRESS || errno == EAGAIN else { return false }
        var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        guard poll(&pfd, 1, 2000) == 1, pfd.revents & Int16(POLLOUT) != 0 else { return false }
        var err: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        guard getsockopt(fd, SOL_SOCKET, SO_ERROR, &err, &len) == 0, err == 0 else { return false }
    }
    let deadline = Date().addingTimeInterval(2)
    return line.withUnsafeBytes { buf -> Bool in
        var offset = 0
        while offset < buf.count {
            let n = write(fd, buf.baseAddress! + offset, buf.count - offset)
            if n > 0 { offset += n; continue }
            guard n < 0, errno == EAGAIN || errno == EINTR else { return false }
            var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            let ms = Int32(max(0, deadline.timeIntervalSinceNow * 1000))
            if ms <= 0 || poll(&pfd, 1, ms) <= 0 { return false }
        }
        return true
    }
}

/// `roost live run "Tiêu đề" [tuỳ chọn] -- lệnh …`: notch báo lệnh đang chạy (đếm thời gian), xong thì
/// xanh, lỗi thì đỏ. Thoát đúng mã của lệnh. Roost tắt cũng không sao: lệnh vẫn chạy bình thường.
/// Lệnh con có `ROOST_LIVE_ID` để tự gửi `roost live update --id "$ROOST_LIVE_ID" --progress …`.
func runLiveCommand(_ list: [String]) -> Never {
    guard let sep = list.firstIndex(of: "--"), sep + 1 < list.count else {
        fail("thiếu lệnh sau --. Ví dụ: roost live run \"Build\" -- make")
    }
    let command = Array(list[(sep + 1)...])
    var opts = Array(list[..<sep])
    let display = command.joined(separator: " ")
    // Không có tiêu đề: dùng tên lệnh.
    if parseLiveTitleMissing(opts) { opts.insert((command[0] as NSString).lastPathComponent, at: 0) }
    var msg = parseLive(opts, action: "start")
    let id = msg["id"] as? String ?? "run-\(getpid())"
    msg["id"] = id
    msg["since"] = Date().timeIntervalSince1970
    if msg["icon"] == nil { msg["icon"] = "terminal.fill" }
    if msg["state"] == nil { msg["state"] = String(display.prefix(160)) }
    if msg["stale"] == nil { msg["stale"] = 12 * 3600.0 }
    sendLive(msg)

    // Lệnh có thể chạy lâu: tắt watchdog của hook.
    alarm(0)
    signal(SIGALRM, SIG_DFL)
    // Ctrl-C tới cả nhóm tiến trình: lệnh con tự nhận, ở đây chỉ chờ để báo kết quả.
    // Handler (không phải SIG_IGN) để lệnh con không thừa hưởng trạng thái bỏ qua tín hiệu.
    signal(SIGINT) { _ in }
    signal(SIGTERM) { sig in if liveChild > 0 { _ = kill(liveChild, sig) } }
    signal(SIGHUP) { sig in if liveChild > 0 { _ = kill(liveChild, sig) } }

    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = command
    var environment = ProcessInfo.processInfo.environment
    environment["ROOST_LIVE_ID"] = id
    process.environment = environment
    let started = Date()
    do {
        try process.run()
    } catch {
        sendLive(["notch_event": "Live", "action": "end", "id": id, "exit_code": 127, "tone": "red"])
        FileHandle.standardError.write(Data("roost: không chạy được \(command[0]): \(error.localizedDescription)\n".utf8))
        exit(127)
    }
    liveChild = process.processIdentifier
    process.waitUntilExit()
    let signaled = process.terminationReason == .uncaughtSignal
    let code = Int(process.terminationStatus)
    let status = signaled ? 128 + code : code
    var end: [String: Any] = ["notch_event": "Live", "action": "end", "id": id, "exit_code": status,
                              "elapsed": Date().timeIntervalSince(started)]
    end["tone"] = status == 0 ? "green" : "red"
    sendLive(end)
    exit(Int32(truncatingIfNeeded: status))
}

/// Phần trước `--` không có chữ tự do (chỉ cờ và giá trị của cờ).
private func parseLiveTitleMissing(_ opts: [String]) -> Bool {
    let flags: Set = ["alert", "quiet"]
    var i = 0
    while i < opts.count {
        let arg = opts[i]
        i += 1
        guard arg.hasPrefix("--"), arg.count > 2 else { return false }
        let name = String(arg.dropFirst(2))
        if name.contains("=") || flags.contains(name) { continue }
        i += 1   // bỏ qua giá trị của cờ
    }
    return true
}
