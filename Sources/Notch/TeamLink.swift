import AppKit
import Network
import SwiftUI

// TeamLink: notch nói chuyện với notch qua server relay (server/team-link). Xem plans/team-link.md.
// Bước 2: chưa mã hoá, xác thực bằng token dev. Chỉ hiện thẻ, không chạy gì trên máy nhận.

struct TeamPeer: Identifiable, Equatable, Codable {
    let device: String
    let name: String
    var id: String { device }
}

struct TeamMessage: Identifiable, Equatable {
    let id: String
    let from: String
    let fromName: String
    let text: String
    let date: Date
    /// Mình gửi: danh sách máy đã nhận (nil = đang gửi).
    var delivered: [String]?
    var mine: Bool
}

@MainActor
final class TeamLink: ObservableObject {
    static let shared = TeamLink()
    static let tokenService = "io.github.letoan1.roost.team.dev"
    static let maxText = 2000

    enum State: Equatable { case off, connecting, online, offline(String) }

    @Published var enabled: Bool = UserDefaults.standard.bool(forKey: "team.enabled") {
        didSet { UserDefaults.standard.set(enabled, forKey: "team.enabled"); sync() }
    }
    @Published var server: String = UserDefaults.standard.string(forKey: "team.server") ?? "" {
        didSet { UserDefaults.standard.set(server, forKey: "team.server") }
    }
    @Published var teamID: String = UserDefaults.standard.string(forKey: "team.id") ?? "" {
        didSet { UserDefaults.standard.set(teamID, forKey: "team.id") }
    }
    @Published var displayName: String = UserDefaults.standard.string(forKey: "team.name") ?? (Host.current().localizedName ?? "Mac") {
        didSet { UserDefaults.standard.set(displayName, forKey: "team.name") }
    }

    @Published private(set) var state: State = .off
    /// Máy khác đang online (không gồm máy này).
    @Published private(set) var peers: [TeamPeer] = []
    @Published private(set) var messages: [TeamMessage] = []
    /// Màn TeamLink đang thay nội dung notch.
    @Published private(set) var panelOpen = false
    @Published var input = ""
    /// nil = cả team.
    @Published var target: String?
    @Published private(set) var focusToken = 0

    /// Mã máy cố định, tạo lần đầu.
    let device: String = {
        if let d = UserDefaults.standard.string(forKey: "team.device") { return d }
        let d = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(16)
        UserDefaults.standard.set(String(d), forKey: "team.device")
        return String(d)
    }()

    /// NotchController gắn vào: mở notch và hiện TeamLink (bấm thẻ tin).
    var showInNotch: (() -> Void)?

    private var socket: URLSessionWebSocketTask?
    private var session: URLSession?
    private var generation = 0
    private var retryDelay: TimeInterval = 2
    private var retry: DispatchWorkItem?
    private var ping: DispatchWorkItem?
    private var path: NWPathMonitor?
    private var lastPathOK = true
    /// Server từ chối (sai token, sai gói): không tự nối lại tới khi đổi cài đặt.
    private var refused = false

    private init() {}

    var configured: Bool { endpoint != nil && !(Keychain.read(Self.tokenService) ?? "").isEmpty }

    private var endpoint: URL? {
        let base = server.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let team = teamID.trimmingCharacters(in: .whitespaces).lowercased()
        guard team.range(of: "^[a-z0-9-]{3,64}$", options: .regularExpression) != nil,
              let url = URL(string: base + "/team/" + team),
              ["ws", "wss"].contains(url.scheme ?? "") else { return nil }
        return url
    }

    func setToken(_ value: String) {
        Keychain.write(Self.tokenService, value.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // MARK: Kết nối

    /// Bật/tắt theo cài đặt. Gọi lại sau khi đổi server, team hay token.
    func sync() {
        disconnect()
        refused = false
        retryDelay = 2
        guard enabled else { state = .off; stopPath(); return }
        startPath()
        connect()
    }

    private func connect() {
        retry?.cancel()
        guard enabled, socket == nil else { return }
        guard let url = endpoint, let token = Keychain.read(Self.tokenService), !token.isEmpty else {
            state = .offline(L("Chưa đủ cài đặt", "Not set up"))
            return
        }
        generation += 1
        let gen = generation
        state = .connecting
        let session = URLSession(configuration: .ephemeral)
        let task = session.webSocketTask(with: url)
        task.maximumMessageSize = 64 * 1024
        self.session = session
        socket = task
        task.resume()
        receive(task, gen: gen, token: token)
    }

    private func receive(_ task: URLSessionWebSocketTask, gen: Int, token: String) {
        task.receive { [weak self] result in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, gen == self.generation else { return }
                    switch result {
                    case .success(.string(let s)):
                        self.handle(s, token: token)
                        self.receive(task, gen: gen, token: token)
                    case .success:
                        self.receive(task, gen: gen, token: token)
                    case .failure:
                        self.dropped(code: task.closeCode.rawValue)
                    }
                }
            }
        }
    }

    private func handle(_ raw: String, token: String) {
        guard raw != "pong",
              let obj = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any],
              obj["v"] as? Int == 1, let type = obj["type"] as? String else { return }
        switch type {
        case "challenge":
            send(["type": "hello", "device": device, "name": String(displayName.prefix(40)), "token": token])
        case "welcome":
            state = .online
            retryDelay = 2
            schedulePing()
        case "presence":
            let list = (obj["peers"] as? [[String: Any]] ?? []).compactMap { p -> TeamPeer? in
                guard let d = p["device"] as? String, let n = p["name"] as? String else { return nil }
                return TeamPeer(device: d, name: n)
            }
            peers = list.filter { $0.device != device }.sorted { $0.name < $1.name }
            if let t = target, !peers.contains(where: { $0.device == t }) { target = nil }
        case "msg":
            guard let id = obj["id"] as? String, let from = obj["from"] as? String,
                  let body = obj["body"] as? [String: Any], let text = body["text"] as? String else { return }
            let clean = String(text.prefix(Self.maxText))
            guard !clean.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let name = peers.first { $0.device == from }?.name ?? String(from.prefix(6))
            let ts = (obj["ts"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date()
            append(TeamMessage(id: id, from: from, fromName: name, text: clean, date: ts, delivered: nil, mine: false))
            postAlert(id: id, name: name, text: clean)
        case "sent":
            guard let id = obj["id"] as? String, let i = messages.firstIndex(where: { $0.id == id }) else { return }
            messages[i].delivered = obj["delivered"] as? [String] ?? []
        case "error":
            refused = true
            let code = obj["code"] as? String ?? "?"
            state = .offline(code == "unauthorized" ? L("Sai token", "Wrong token") : L("Server từ chối: \(code)", "Server refused: \(code)"))
        default:
            break
        }
    }

    private func send(_ obj: [String: Any]) {
        var o = obj
        o["v"] = 1
        guard let data = try? JSONSerialization.data(withJSONObject: o), let s = String(data: data, encoding: .utf8) else { return }
        socket?.send(.string(s)) { _ in }
    }

    /// Ping thưa để giữ kết nối qua NAT; server trả "pong" mà không thức dậy.
    private func schedulePing() {
        ping?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.state == .online else { return }
                self.socket?.send(.string("ping")) { _ in }
                self.schedulePing()
            }
        }
        ping = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 300, execute: item)
    }

    private func dropped(code: Int) {
        disconnect()
        guard enabled else { state = .off; return }
        if case .offline = state, refused { return }
        if code == 4001 { state = .offline(L("Máy này vừa nối từ chỗ khác", "Connected from elsewhere")); return }
        state = .offline(L("Mất kết nối", "Disconnected"))
        guard lastPathOK else { return }
        let item = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.connect() } }
        retry = item
        DispatchQueue.main.asyncAfter(deadline: .now() + retryDelay, execute: item)
        retryDelay = min(retryDelay * 2, 300)
    }

    private func disconnect() {
        generation += 1
        retry?.cancel(); retry = nil
        ping?.cancel(); ping = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        session?.invalidateAndCancel()
        session = nil
        peers = []
    }

    /// Có mạng lại thì nối ngay, không chờ hết backoff.
    private func startPath() {
        guard path == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] p in
            let ok = p.status == .satisfied
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, ok != self.lastPathOK else { return }
                    self.lastPathOK = ok
                    if ok, self.enabled, self.socket == nil, !self.refused {
                        self.retryDelay = 2
                        self.connect()
                    }
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "roost.team.path"))
        path = monitor
    }

    private func stopPath() {
        path?.cancel()
        path = nil
    }

    // MARK: Tin nhắn

    var canSend: Bool {
        state == .online && !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func sendInput() {
        guard canSend else { return }
        let text = String(input.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxText))
        let id = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12))
        var frame: [String: Any] = ["type": "msg", "id": id, "body": ["text": text]]
        if let t = target { frame["to"] = [t] }
        send(frame)
        append(TeamMessage(id: id, from: device, fromName: displayName, text: text, date: Date(), delivered: nil, mine: true))
        input = ""
    }

    func name(of device: String) -> String {
        peers.first { $0.device == device }?.name ?? String(device.prefix(6))
    }

    private func append(_ m: TeamMessage) {
        messages.append(m)
        if messages.count > 50 { messages.removeFirst(messages.count - 50) }
    }

    private func postAlert(id: String, name: String, text: String) {
        // Đang mở màn TeamLink thì tin hiện ngay trong đó, không cần thẻ.
        if panelOpen { return }
        AlertCenter.shared.post(NotchAlert(
            kind: .team, title: name, highlight: nil,
            subtitle: text.replacingOccurrences(of: "\n", with: " "),
            icon: .symbol("person.2.fill"), tone: .blue,
            priority: 1, duration: 8, action: .teamMessage(id), pushID: id))
    }

    // MARK: Mở / đóng

    func toggle() {
        if panelOpen { close() } else { show() }
    }

    func present() {
        if !panelOpen { show() }
    }

    private func show() {
        withAnimation(.easeOut(duration: 0.2)) {
            panelOpen = true
            VietQRStore.shared.panelOpen = false
            ChirpClient.shared.panelOpen = false
        }
        RaiAssistant.shared.close()
        focusToken += 1
    }

    func close() {
        guard panelOpen else { return }
        withAnimation(.easeOut(duration: 0.2)) { panelOpen = false }
    }
}
