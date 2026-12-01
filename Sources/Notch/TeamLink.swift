import AppKit
import CryptoKit
import Network
import SwiftUI

// TeamLink: notch nói chuyện với notch qua server relay (server/team-link). Xem docs/TEAM-LINK.md.
// Tin mã hoá đầu cuối; server chỉ chuyển gói. Máy nhận chỉ hiện thẻ, không chạy gì.

struct TeamPeer: Identifiable, Equatable {
    let device: String
    let name: String
    var id: String { device }
}

struct TeamMessage: Identifiable, Equatable {
    let id: String
    let from: String
    let fromName: String
    var text: String
    let date: Date
    /// Mình gửi: danh sách máy đã nhận (nil = đang gửi).
    var delivered: [String]?
    /// Mình gửi: máy đang offline, server giữ tin tới khi họ vào lại.
    var queued: [String] = []
    var mine: Bool
    var knock = false
    /// Tin file: tên file, và chỗ đã lưu (nhận) hoặc trạng thái tải.
    var fileName: String?
    var fileURL: URL?
    var fileState: FileState?

    enum FileState: Equatable { case uploading, sent, downloading, saved, failed(String) }
}

@MainActor
final class TeamLink: ObservableObject {
    static let shared = TeamLink()
    static let maxText = 2000
    /// File gốc tối đa 90 MB (sau khi mã hoá vẫn dưới giới hạn 95 MB của server).
    static let maxFile = 90 * 1024 * 1024
    static let quickReplies = [L("Đang bận, lát nữa nhé", "Busy, later please"), L("5 phút nữa", "In 5 minutes"), L("Tới liền", "Coming")]

    enum State: Equatable { case off, connecting, online, waiting, offline(String) }

    @Published var enabled: Bool = UserDefaults.standard.bool(forKey: "team.enabled") {
        didSet { UserDefaults.standard.set(enabled, forKey: "team.enabled"); sync() }
    }
    @Published private(set) var server: String = UserDefaults.standard.string(forKey: "team.server") ?? "" {
        didSet { UserDefaults.standard.set(server, forKey: "team.server") }
    }
    @Published private(set) var teamID: String = UserDefaults.standard.string(forKey: "team.id") ?? "" {
        didSet { UserDefaults.standard.set(teamID, forKey: "team.id") }
    }
    @Published var displayName: String = UserDefaults.standard.string(forKey: "team.name") ?? (Host.current().localizedName ?? "Mac") {
        didSet { UserDefaults.standard.set(displayName, forKey: "team.name") }
    }
    /// Mã máy admin (người tạo team), ghim từ lúc tạo hoặc từ mã mời. Mọi bản ghi thành viên phải do máy này ký.
    @Published private(set) var root: String = UserDefaults.standard.string(forKey: "team.root") ?? "" {
        didSet { UserDefaults.standard.set(root, forKey: "team.root") }
    }

    @Published private(set) var state: State = .off
    @Published private(set) var members: [TeamMember] = []
    /// Máy khác đang online (không gồm máy này).
    @Published private(set) var peers: [TeamPeer] = []
    @Published private(set) var messages: [TeamMessage] = []
    /// Admin: yêu cầu vào team đang chờ duyệt.
    @Published private(set) var joinRequests: [TeamJoinRequest] = []
    /// Admin: mã mời vừa tạo (chỉ hiện một lần).
    @Published private(set) var lastInvite: String?
    @Published private(set) var panelOpen = false
    @Published var input = ""
    /// nil = cả team.
    @Published var target: String?
    @Published private(set) var focusToken = 0
    /// Hộp chọn file đang mở: notch mất bàn phím cũng không đóng màn TeamLink.
    private(set) var pickingFile = false
    /// Notch đã thu mà màn TeamLink chưa tắt (tắt lúc notch mở lại, để không có gì đổi trên màn hình ngay sau khi thu).
    var parked = false
    /// NotchController gắn vào: thu notch (cất màn TeamLink) trước khi mở hộp chọn file.
    var collapseNotch: (() -> Void)?
    /// NotchController gắn vào: tính lại chiều cao notch ngay (cùng lượt vẽ với việc bật/tắt màn này).
    var syncLayout: (() -> Void)?

    var showInNotch: (() -> Void)?
    /// NotchController gắn vào: Esc / bấm ra ngoài. Notch đang ghim thì thu notch trước rồi mới tắt màn này.
    var dismissInNotch: (() -> Void)?

    private var identity: TeamIdentity?
    private var socket: URLSessionWebSocketTask?
    private var session: URLSession?
    private var generation = 0
    private var retryDelay: TimeInterval = 2
    private var retry: DispatchWorkItem?
    private var ping: DispatchWorkItem?
    private var path: NWPathMonitor?
    private var lastPathOK = true
    private var refused = false
    private var online: Set<String> = []
    private var pendingCreate = false
    private var pendingInvite: (hash: String, secret: String)?
    /// Vé upload đang chờ, theo mã yêu cầu (server trả lại mã này trong vé).
    private var uploadWaiters: [String: CheckedContinuation<UploadTicket, Never>] = [:]
    enum UploadTicket { case ok(blob: String, token: String), refused(String), failed }
    static let maxRecipients = 200
    /// Máy đã bị gỡ → thời điểm gỡ (ms). Bản ghi thành viên mới hơn thời điểm này (được duyệt lại) thì vẫn nhận.
    private var revoked: [String: Int64] = (UserDefaults.standard.dictionary(forKey: "team.revoked") as? [String: Int64]) ?? [:]
    /// Đang xin vào team (đã gửi mã mời hoặc đang chờ duyệt).
    private var joining: Bool {
        get { UserDefaults.standard.bool(forKey: "team.joining") }
        set { UserDefaults.standard.set(newValue, forKey: "team.joining") }
    }
    private var inviteSecret: String? {
        get { UserDefaults.standard.string(forKey: "team.invite") }
        set { UserDefaults.standard.set(newValue, forKey: "team.invite") }
    }

    private init() {}

    var hasTeam: Bool { !teamID.isEmpty && !root.isEmpty }
    var device: String { identity?.device ?? "" }
    var isAdmin: Bool { hasTeam && identity?.device == root }
    var fingerprint: String { TeamCrypto.fingerprint(device) }

    private var endpoint: URL? {
        let base = server.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard teamID.range(of: "^[a-z0-9-]{3,64}$", options: .regularExpression) != nil,
              let url = URL(string: base + "/team/" + teamID), ["ws", "wss"].contains(url.scheme ?? "") else { return nil }
        return url
    }

    // MARK: Tạo / vào / rời team

    /// Tạo team mới, máy này là admin. Trả lỗi để hiện ngay nếu nhập sai.
    func createTeam(server: String, team: String) -> String? {
        let t = team.trimmingCharacters(in: .whitespaces).lowercased()
        let s = server.trimmingCharacters(in: .whitespaces)
        guard t.range(of: "^[a-z0-9-]{3,64}$", options: .regularExpression) != nil else {
            return L("Mã team: chữ thường, số và gạch nối, 3 đến 64 ký tự.", "Team: lowercase letters, digits and dashes, 3 to 64 characters.")
        }
        guard let u = URL(string: s), ["ws", "wss"].contains(u.scheme ?? "") else {
            return L("Server phải bắt đầu bằng wss:// hoặc ws://.", "The server must start with wss:// or ws://.")
        }
        let me = loadIdentity()
        resetTeam()
        self.server = s
        teamID = t
        root = me.device
        pendingCreate = true
        if enabled { sync() } else { enabled = true }
        return nil
    }

    /// Vào team bằng mã mời. Máy admin duyệt xong mới thành thành viên.
    func join(code: String) -> String? {
        guard let inv = TeamInvite.parse(code) else { return L("Mã mời không hợp lệ.", "That invite code isn't valid.") }
        _ = loadIdentity()
        resetTeam()
        server = inv.s
        teamID = inv.t
        root = inv.r
        inviteSecret = inv.k
        joining = true
        if enabled { sync() } else { enabled = true }
        return nil
    }

    /// Rời team trên máy này (khoá của máy giữ nguyên). Admin rời thì team không còn ai duyệt.
    func leaveTeam() {
        resetTeam()
        enabled = false
    }

    private func resetTeam() {
        disconnect()
        teamID = ""; root = ""
        joining = false; inviteSecret = nil; pendingCreate = false; pendingInvite = nil
        revoked = [:]; UserDefaults.standard.removeObject(forKey: "team.revoked")
        members = []; messages = []; joinRequests = []; lastInvite = nil; target = nil
        state = .off
    }

    /// Cài đặt cần vân tay trước khi nối: đọc khoá lúc mở trang, không lúc khởi động.
    func prepareIdentity() { _ = loadIdentity(); objectWillChange.send() }

    private func loadIdentity() -> TeamIdentity {
        if let identity { return identity }
        let id = TeamIdentity.loadOrCreate()
        identity = id
        return id
    }

    // MARK: Kết nối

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
        guard hasTeam, let url = endpoint else { state = .offline(L("Chưa có team", "No team yet")); return }
        _ = loadIdentity()
        generation += 1
        let gen = generation
        state = .connecting
        let session = URLSession(configuration: .ephemeral)
        let task = session.webSocketTask(with: url)
        task.maximumMessageSize = 64 * 1024
        self.session = session
        socket = task
        task.resume()
        receive(task, gen: gen)
    }

    private func receive(_ task: URLSessionWebSocketTask, gen: Int) {
        task.receive { [weak self] result in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, gen == self.generation else { return }
                    switch result {
                    case .success(.string(let s)):
                        self.handle(s)
                        self.receive(task, gen: gen)
                    case .success:
                        self.receive(task, gen: gen)
                    case .failure:
                        self.dropped(code: task.closeCode.rawValue)
                    }
                }
            }
        }
    }

    private func handle(_ raw: String) {
        guard raw != "pong", let me = identity,
              let obj = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any],
              obj["v"] as? Int == 1, let type = obj["type"] as? String else { return }
        switch type {
        case "challenge":
            guard let nonce = obj["nonce"] as? String else { return }
            var f: [String: Any] = ["type": "hello", "device": me.device, "sign": me.signPub,
                                    "sig": me.sign(TeamCrypto.helloText(team: teamID, nonce: nonce))]
            if pendingCreate {
                let rec = TeamCrypto.memberRecord(team: teamID, device: me.device, name: cleanName, sign: me.signPub,
                                                  agree: me.agreePub, admin: me)
                f["create"] = Self.dict(rec)
            }
            if joining {
                if let s = inviteSecret { f["invite"] = s }
                f["join"] = ["name": cleanName, "agree": me.agreePub]
            }
            send(f)
        case "welcome":
            pendingCreate = false
            joining = false
            inviteSecret = nil
            state = .online
            retryDelay = 2
            schedulePing()
        case "pending":
            // Mã mời đã dùng; lần nối sau chỉ cần chờ duyệt.
            inviteSecret = nil
            state = .waiting
        case "members":
            guard let data = try? JSONSerialization.data(withJSONObject: obj["members"] ?? []),
                  let list = try? JSONDecoder().decode([TeamMember].self, from: data) else { return }
            members = TeamCrypto.verifiedMembers(list, team: teamID, root: root, revoked: revoked)
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            joinRequests.removeAll { r in members.contains { $0.device == r.device } }
            refreshPeers()
        case "presence":
            online = Set(obj["online"] as? [String] ?? [])
            refreshPeers()
        case "msg":
            guard let env = obj["env"] as? [String: Any], let id = env["id"] as? String else { return }
            // Báo server đã nhận (xoá khỏi hàng đợi offline), kể cả tin không mở được, để khỏi nhận lại mãi.
            send(["type": "ack", "id": id])
            guard !messages.contains(where: { $0.id == id }), let from = env["from"] as? String,
                  let sender = members.first(where: { $0.device == from }),
                  let plain = try? TeamCrypto.open(env, team: teamID, me: me, sender: sender),
                  let body = try? JSONSerialization.jsonObject(with: plain) as? [String: Any] else { return }
            let ts = (env["ts"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) } ?? Date()
            if let file = body["file"] as? [String: Any] {
                receiveFile(file, id: id, sender: sender, date: ts)
                return
            }
            guard let text = body["text"] as? String else { return }
            let clean = String(text.prefix(Self.maxText))
            guard !clean.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let knock = body["knock"] as? Bool == true
            append(TeamMessage(id: id, from: from, fromName: sender.name, text: clean, date: ts, delivered: nil, mine: false, knock: knock))
            if knock {
                postAlert(key: "knock:" + from, title: L("\(sender.name) gõ cửa", "\(sender.name) is knocking"),
                          text: clean.replacingOccurrences(of: "\n", with: " "), duration: 20, urgent: true)
            } else {
                // Một thẻ cho mỗi người gửi: tin mới thay tin cũ (vào lại sau khi offline lâu không bị cả trăm thẻ).
                postAlert(key: "msg:" + from, title: sender.name, text: clean.replacingOccurrences(of: "\n", with: " "), duration: 8)
            }
        case "sent":
            guard let id = obj["id"] as? String, let i = messages.firstIndex(where: { $0.id == id }) else { return }
            messages[i].delivered = obj["delivered"] as? [String] ?? []
            messages[i].queued = obj["queued"] as? [String] ?? []
        case "join.request":
            guard isAdmin, let d = obj["device"] as? String, let n = obj["name"] as? String,
                  let s = obj["sign"] as? String, let a = obj["agree"] as? String,
                  TeamCrypto.deviceID(Data(base64Encoded: s) ?? Data()) == d,
                  !members.contains(where: { $0.device == d }) else { return }
            let req = TeamJoinRequest(device: d, name: String(n.prefix(40)), sign: s, agree: a)
            if !joinRequests.contains(req) { joinRequests.append(req) }
            postAlert(key: "join:" + d, title: L("\(req.name) muốn vào team", "\(req.name) wants to join"),
                      text: L("Vân tay \(TeamCrypto.fingerprint(d)). Bấm để duyệt.", "Fingerprint \(TeamCrypto.fingerprint(d)). Click to review."),
                      duration: 30)
        case "upload.ticket":
            guard let b = obj["blob"] as? String, let t = obj["token"] as? String,
                  let rid = obj["rid"] as? String, let w = uploadWaiters.removeValue(forKey: rid) else { return }
            w.resume(returning: .ok(blob: b, token: t))
        case "join.closed":
            joinRequests.removeAll { $0.device == obj["device"] as? String }
        case "invite.ok":
            guard let p = pendingInvite, obj["hash"] as? String == p.hash else { return }
            lastInvite = TeamInvite(s: server, t: teamID, k: p.secret, r: root).code
            pendingInvite = nil
        case "removed":
            guard let r = obj["removal"] as? [String: Any], let d = r["device"] as? String,
                  let ts = (r["ts"] as? NSNumber)?.int64Value, let sig = r["sig"] as? String,
                  let admin = members.first(where: { $0.device == root }),
                  TeamCrypto.verify(signPub: admin.sign, text: TeamCrypto.removalText(team: teamID, device: d, ts: ts), sig: sig)
            else { return }
            revoked[d] = max(revoked[d] ?? 0, ts)
            UserDefaults.standard.set(revoked, forKey: "team.revoked")
            members.removeAll { $0.device == d }
            refreshPeers()
            if d == me.device {
                refused = true
                state = .offline(L("Bạn đã bị gỡ khỏi team", "You were removed from the team"))
            }
        case "error":
            let code = obj["code"] as? String ?? "?"
            // Hết hạn mức tải file: báo cho đúng lần gửi đó, vẫn online.
            if code.hasPrefix("quota") {
                if let rid = obj["rid"] as? String, let w = uploadWaiters.removeValue(forKey: rid) {
                    w.resume(returning: .refused(code == "quota_team"
                        ? L("Team đã hết hạn mức tải file hôm nay", "The team reached today's file limit")
                        : L("Server đã hết hạn mức tải file hôm nay", "The server reached today's file limit")))
                }
                return
            }
            // Lỗi không đóng kết nối (duyệt trùng, bản gỡ hỏng…): bỏ qua, vẫn online.
            if ["bad_member", "bad_removal"].contains(code) { return }
            refused = true
            state = .offline(Self.errorText(code))
        default:
            break
        }
    }

    private static func errorText(_ code: String) -> String {
        switch code {
        case "team_exists": return L("Mã team này đã có người dùng", "That team name is taken")
        case "invite_invalid": return L("Mã mời đã dùng hoặc hết hạn", "The invite was used or expired")
        case "denied": return L("Admin đã từ chối", "The admin declined")
        case "no_team": return L("Team chưa được tạo", "The team doesn't exist")
        case "unauthorized": return L("Máy này không có trong team", "This Mac isn't in the team")
        default: return L("Server từ chối: \(code)", "Server refused: \(code)")
        }
    }

    /// Server đếm độ dài theo UTF-16 (tối đa 40) và không nhận xuống dòng.
    private var cleanName: String {
        var n = displayName.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespaces)
        if n.isEmpty { n = "Mac" }
        while n.utf16.count > 40 { n.removeLast() }
        return n
    }

    private func refreshPeers() {
        peers = members.filter { $0.device != device && online.contains($0.device) }
            .map { TeamPeer(device: $0.device, name: $0.name) }
        if let t = target, !members.contains(where: { $0.device == t }) { target = nil }
    }

    private static func dict(_ m: TeamMember) -> [String: Any] {
        ["device": m.device, "name": m.name, "sign": m.sign, "agree": m.agree, "by": m.by, "ts": m.ts, "sig": m.sig]
    }

    private func send(_ obj: [String: Any]) {
        var o = obj
        o["v"] = 1
        guard let data = try? JSONSerialization.data(withJSONObject: o), let s = String(data: data, encoding: .utf8) else { return }
        socket?.send(.string(s)) { _ in }
    }

    private func schedulePing() {
        ping?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.state == .online || self.state == .waiting else { return }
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
        if refused { return }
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
        online = []
        peers = []
    }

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

    // MARK: Admin

    /// Tạo mã mời dùng một lần, hết hạn sau 24 giờ.
    func makeInvite() {
        guard isAdmin, state == .online else { return }
        let secret = TeamInvite.newSecret()
        let hash = TeamInvite.hash(secret)
        pendingInvite = (hash, secret)
        lastInvite = nil
        send(["type": "invite.create", "hash": hash, "exp": Int64(Date().timeIntervalSince1970 * 1000) + 24 * 3600 * 1000])
    }

    func approve(_ req: TeamJoinRequest) {
        guard isAdmin, let me = identity else { return }
        let rec = TeamCrypto.memberRecord(team: teamID, device: req.device, name: req.name, sign: req.sign, agree: req.agree, admin: me)
        send(["type": "member.add", "member": Self.dict(rec)])
        AlertCenter.shared.dismiss(key: "team:join:" + req.device)
    }

    func deny(_ req: TeamJoinRequest) {
        guard isAdmin else { return }
        send(["type": "join.deny", "device": req.device])
        joinRequests.removeAll { $0.device == req.device }
        AlertCenter.shared.dismiss(key: "team:join:" + req.device)
    }

    func remove(_ m: TeamMember) {
        guard isAdmin, let me = identity, m.device != me.device else { return }
        let ts = Int64(Date().timeIntervalSince1970 * 1000)
        let sig = me.sign(TeamCrypto.removalText(team: teamID, device: m.device, ts: ts))
        send(["type": "member.remove", "removal": ["device": m.device, "ts": ts, "sig": sig]])
    }

    // MARK: Tin nhắn

    private var recipients: [TeamMember] {
        if let t = target { return members.filter { $0.device == t } }
        return members.filter { $0.device != device }
    }

    var canSend: Bool {
        state == .online && !recipients.isEmpty && recipients.count <= Self.maxRecipients
            && !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func sendInput() {
        guard canSend else { return }
        let text = String(input.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxText))
        if post(["text": text], to: recipients, message: { TeamMessage(id: $0, from: self.device, fromName: self.cleanName, text: text, date: Date(), mine: true) }) {
            input = ""
        }
    }

    /// Gõ cửa người đang chọn: thẻ nổi hơn, ở lâu hơn, có nút trả lời nhanh.
    var canKnock: Bool { state == .online && target != nil && !recipients.isEmpty }

    func knock() {
        guard canKnock else { return }
        let t = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = String((t.isEmpty ? L("Rảnh không?", "Got a minute?") : t).prefix(Self.maxText))
        if post(["text": text, "knock": true], to: recipients, message: { TeamMessage(id: $0, from: self.device, fromName: self.cleanName, text: text, date: Date(), mine: true, knock: true) }) {
            input = ""
        }
    }

    /// Trả lời nhanh cho người vừa gõ cửa.
    func quickReply(_ text: String, to device: String) {
        let to = members.filter { $0.device == device }
        guard state == .online, !to.isEmpty else { return }
        _ = post(["text": text], to: to, message: { TeamMessage(id: $0, from: self.device, fromName: self.cleanName, text: text, date: Date(), mine: true) })
    }

    @discardableResult
    private func post(_ body: [String: Any], to: [TeamMember], message: (String) -> TeamMessage) -> Bool {
        // Mất kết nối giữa chừng (ví dụ lúc đang tải file lên): báo lỗi thay vì hiện như đã gửi.
        guard let me = identity, !to.isEmpty, to.count <= Self.maxRecipients, state == .online, socket != nil else { return false }
        let id = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12))
        guard let plain = try? JSONSerialization.data(withJSONObject: body),
              let env = try? TeamCrypto.seal(plain, team: teamID, id: id, me: me, to: to) else { return false }
        send(["type": "msg", "env": env])
        append(message(id))
        return true
    }

    // MARK: File

    private var httpBase: String {
        var base = server.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if base.hasPrefix("wss://") { base = "https://" + base.dropFirst(6) }
        else if base.hasPrefix("ws://") { base = "http://" + base.dropFirst(5) }
        return base
    }

    var canSendFile: Bool { state == .online && !recipients.isEmpty && recipients.count <= Self.maxRecipients }

    func chooseFile() {
        guard canSendFile else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = target.map { L("Gửi file cho \(name(of: $0))", "Send a file to \(name(of: $0))") } ?? L("Gửi file cho cả team", "Send a file to the team")
        // Thu notch trước: cửa sổ notch mở phủ lên hộp chọn file. Hộp không chặn (begin) để thẻ khác
        // (Claude Code hỏi quyền…) vẫn bấm được trong lúc chọn.
        pickingFile = true
        collapseNotch?()
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pickingFile = false
                self.showInNotch?()
                guard response == .OK, let url = panel.url else { return }
                self.sendFile(url)
            }
        }
    }

    /// Mã hoá file bằng khoá riêng, tải bản mã lên server, rồi gửi khoá file trong tin đã mã hoá.
    func sendFile(_ url: URL) {
        let to = recipients
        let name = String(url.lastPathComponent.prefix(200))
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let localID = "f" + UUID().uuidString.prefix(8)
        var row = TeamMessage(id: localID, from: device, fromName: cleanName, text: "", date: Date(), mine: true)
        row.fileName = name
        guard size > 0, size <= Self.maxFile else {
            row.fileState = .failed(L("File phải nhỏ hơn 90 MB", "Files must be under 90 MB"))
            append(row)
            return
        }
        row.fileState = .uploading
        append(row)
        Task { @MainActor in
            let fail: (String) -> Void = { why in self.updateFile(localID) { $0.fileState = .failed(why) } }
            guard let data = try? Data(contentsOf: url) else { return fail(L("Không đọc được file", "Couldn't read the file")) }
            let key = SymmetricKey(size: .bits256)
            guard let sealed = try? ChaChaPoly.seal(data, using: key).combined else { return fail(L("Không mã hoá được", "Couldn't encrypt")) }
            let ticket: (blob: String, token: String)
            switch await self.requestUpload(size: sealed.count) {
            case .ok(let b, let t): ticket = (b, t)
            case .refused(let why): return fail(why)
            case .failed: return fail(L("Server không cấp vé tải lên", "The server didn't allow the upload"))
            }
            guard let put = URL(string: "\(self.httpBase)/blob/\(self.teamID)/\(ticket.blob)?t=\(ticket.token)") else { return fail("URL") }
            var req = URLRequest(url: put)
            req.httpMethod = "PUT"
            req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            let status = (try? await URLSession.shared.upload(for: req, from: sealed).1 as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 201 else { return fail(L("Tải lên lỗi (\(status))", "Upload failed (\(status))")) }
            let rawKey = key.withUnsafeBytes { Data($0) }.base64EncodedString()
            let body: [String: Any] = ["file": ["name": name, "size": size, "blob": ticket.blob, "key": rawKey]]
            if self.post(body, to: to, message: { id in
                var m = TeamMessage(id: id, from: self.device, fromName: self.cleanName, text: "", date: Date(), mine: true)
                m.fileName = name; m.fileState = .sent
                return m
            }) {
                self.messages.removeAll { $0.id == localID }
            } else {
                fail(L("Không gửi được", "Couldn't send"))
            }
        }
    }

    private func requestUpload(size: Int) async -> UploadTicket {
        let rid = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16))
        return await withCheckedContinuation { c in
            uploadWaiters[rid] = c
            send(["type": "upload.request", "size": size, "rid": rid])
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
                MainActor.assumeIsolated {
                    self?.uploadWaiters.removeValue(forKey: rid)?.resume(returning: .failed)
                }
            }
        }
    }

    /// Tin file đến: tải bản mã, giải mã, lưu vào thư mục của Portal (mặc định Downloads).
    private func receiveFile(_ f: [String: Any], id: String, sender: TeamMember, date: Date) {
        guard let rawName = f["name"] as? String, let blob = f["blob"] as? String,
              blob.range(of: "^[0-9a-f]{32}$", options: .regularExpression) != nil,
              let keyData = (f["key"] as? String).flatMap({ Data(base64Encoded: $0) }), keyData.count == 32 else { return }
        // Chỉ lấy tên, bỏ đường dẫn và ký tự lạ.
        let name = String(rawName.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". ")).prefix(200))
        var row = TeamMessage(id: id, from: sender.device, fromName: sender.name, text: "", date: date, mine: false)
        row.fileName = name.isEmpty ? "file" : name
        row.fileState = .downloading
        append(row)
        Task { @MainActor in
            let fail: (String) -> Void = { why in self.updateFile(id) { $0.fileState = .failed(why) } }
            guard let url = URL(string: "\(self.httpBase)/blob/\(self.teamID)/\(blob)"),
                  let (data, resp) = try? await URLSession.shared.data(from: url),
                  (resp as? HTTPURLResponse)?.statusCode == 200 else { return fail(L("Không tải được", "Couldn't download")) }
            guard let plain = try? ChaChaPoly.open(ChaChaPoly.SealedBox(combined: data), using: SymmetricKey(data: keyData))
            else { return fail(L("Không giải mã được", "Couldn't decrypt")) }
            let dest = PortalCenter.unique(PortalSettings.shared.folder.appendingPathComponent(row.fileName!))
            guard (try? plain.write(to: dest)) != nil else { return fail(L("Không lưu được", "Couldn't save")) }
            // Gắn cờ tải về như trình duyệt: mở file chạy được (.command, .app…) thì Gatekeeper hỏi trước.
            var q = URLResourceValues()
            q.quarantineProperties = [kLSQuarantineAgentNameKey as String: "Roost TeamLink",
                                      kLSQuarantineTypeKey as String: kLSQuarantineTypeOtherDownload as String]
            var marked = dest
            try? marked.setResourceValues(q)
            self.updateFile(id) { $0.fileState = .saved; $0.fileURL = dest }
            // Thẻ chỉ hiện file trong Finder, không tự mở.
            self.postAlert(key: "file:" + sender.device, title: L("\(sender.name) gửi file", "\(sender.name) sent a file"),
                           text: dest.lastPathComponent, duration: 10, reveal: dest)
        }
    }

    private func updateFile(_ id: String, _ change: (inout TeamMessage) -> Void) {
        guard let i = messages.firstIndex(where: { $0.id == id }) else { return }
        change(&messages[i])
    }

    /// Tin dài: nhờ Rái tóm tắt (gửi nội dung đã giải mã tới api.anthropic.com bằng key của người dùng, chỉ khi bấm).
    func summarize(_ m: TeamMessage) {
        close()
        RaiAssistant.shared.open(selection: m.text, app: "TeamLink", pid: nil)
        RaiAssistant.shared.send(.summarize)
    }

    func name(of device: String) -> String {
        members.first { $0.device == device }?.name ?? String(device.prefix(6))
    }

    private func append(_ m: TeamMessage) {
        messages.append(m)
        if messages.count > 50 { messages.removeFirst(messages.count - 50) }
    }

    private func postAlert(key: String, title: String, text: String, duration: TimeInterval, urgent: Bool = false, reveal: URL? = nil) {
        if panelOpen && !parked && reveal == nil { return }
        AlertCenter.shared.post(NotchAlert(
            kind: .team, title: title, highlight: nil, subtitle: text,
            icon: .symbol(reveal != nil ? "doc.fill" : urgent ? "hand.wave.fill" : "person.2.fill"), tone: urgent ? .yellow : .blue,
            priority: urgent ? 2 : 1, duration: duration, action: reveal.map { .reveal($0) } ?? .teamMessage(key), pushID: key))
    }

    // MARK: Mở / đóng

    func toggle() {
        if panelOpen { close() } else { show() }
    }

    func present() {
        if !panelOpen { show() }
    }

    private func show() {
        parked = false
        withAnimation(.easeOut(duration: 0.2)) {
            panelOpen = true
            VietQRStore.shared.panelOpen = false
            ChirpClient.shared.panelOpen = false
        }
        RaiAssistant.shared.close()
        syncLayout?()
        focusToken += 1
    }

    func close(animated: Bool = true, sync: Bool = true) {
        parked = false
        guard panelOpen else { return }
        if animated { withAnimation(.easeOut(duration: 0.2)) { panelOpen = false } } else { panelOpen = false }
        if sync { syncLayout?() }
    }

    /// Esc hoặc bấm ra ngoài.
    func dismiss() {
        if let d = dismissInNotch { d() } else { close() }
    }
}
