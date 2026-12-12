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

struct TeamMessage: Identifiable, Equatable, Codable {
    let id: String
    let from: String
    let fromName: String
    /// Máy bên kia trong cuộc trò chuyện riêng. nil = cả team.
    let peer: String?
    var text: String
    let date: Date
    /// Mình gửi: danh sách máy đã nhận (nil = đang gửi).
    var delivered: [String]?
    /// Mình gửi: máy đang offline, server giữ tin tới khi họ vào lại.
    var queued: [String] = []
    var mine: Bool
    var audience: [String]?
    var seenBy: [String]?
    var reactions: [String: String]?
    // nil = unread, false = read locally and awaiting relay acknowledgement.
    var receiptSent: Bool?
    var bot: String?
    var reactionOrder: [String: Int]?
    var mentions: [String]?
    var knock = false
    /// Chỉ tin được xác nhận là gửi cả team mới được chia sẻ lại.
    var shareable = false
    var sharedByAdmin = false
    /// Tin file: tên file, và chỗ đã lưu (nhận) hoặc trạng thái tải.
    var fileName: String?
    var fileURL: URL?
    var fileState: FileState?

    enum FileState: Equatable, Codable { case uploading, sent, downloading, saved, failed(String) }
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
    /// Server dùng thử chung của Roost: team mới chạy 14 ngày, tối đa 5 máy (server tự quyết, gửi kèm welcome).
    static let trialServer = "wss://roost-team-link.toan-le.workers.dev"
    /// Hạn dùng thử của team hiện tại (nil: server không giới hạn).
    @Published private(set) var trialUntil: Date?
    @Published private(set) var trialMaxMembers: Int?
    /// Lỗi không đóng kết nối cần báo cho admin (vd. team dùng thử đã đủ số máy).
    @Published var adminNotice: String?
    var onTrialServer: Bool { server.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")) == Self.trialServer }
    @Published private(set) var server: String = UserDefaults.standard.string(forKey: "team.server") ?? "" {
        didSet { UserDefaults.standard.set(server, forKey: "team.server") }
    }
    @Published private(set) var teamID: String = UserDefaults.standard.string(forKey: "team.id") ?? "" {
        didSet { UserDefaults.standard.set(teamID, forKey: "team.id") }
    }
    @Published var displayName: String = UserDefaults.standard.string(forKey: "team.name") ?? (Host.current().localizedName ?? "Mac") {
        didSet { UserDefaults.standard.set(displayName, forKey: "team.name") }
    }
    @Published var shareHistoryWithNewMembers = UserDefaults.standard.bool(forKey: "team.shareHistory") {
        didSet { UserDefaults.standard.set(shareHistoryWithNewMembers, forKey: "team.shareHistory") }
    }
    @Published private(set) var historyError: String?
    /// Mã máy admin (người tạo team), ghim từ lúc tạo hoặc từ mã mời. Mọi bản ghi thành viên phải do máy này ký.
    @Published private(set) var root: String = UserDefaults.standard.string(forKey: "team.root") ?? "" {
        didSet { UserDefaults.standard.set(root, forKey: "team.root") }
    }

    @Published private(set) var state: State = .off
    @Published private(set) var members: [TeamMember] = []
    /// Máy khác đang online (không gồm máy này).
    @Published private(set) var peers: [TeamPeer] = []
    @Published private var messages: [TeamMessage] = []
    /// Admin: yêu cầu vào team đang chờ duyệt.
    @Published private(set) var joinRequests: [TeamJoinRequest] = []
    /// Admin: mã mời vừa tạo (chỉ hiện một lần).
    @Published private(set) var lastInvite: String?
    @Published private(set) var panelOpen = false
    @Published private var drafts: [String?: String] = [:]
    /// nil = cả team.
    @Published var target: String? {
        didSet { if oldValue != target { resetRaiOptions() } }
    }
    var input: String {
        get { drafts[target] ?? "" }
        set {
            guard input != newValue else { return }
            drafts[target] = newValue.isEmpty ? nil : newValue
            draftSave?.cancel()
            if newValue.isEmpty {
                saveHistory()
            } else {
                draftSave = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(500))
                    guard !Task.isCancelled else { return }
                    saveHistory()
                }
            }
            raiErrors[target] = nil
            if raiQuestion == nil { raiContext = nil }
        }
    }
    @Published private(set) var raiContext: [TeamMessage]?
    @Published private var raiJobs: [String?: Task<Void, Never>] = [:]
    @Published private var raiErrors: [String?: String] = [:]
    @Published var hostTeamRai = UserDefaults.standard.bool(forKey: "team.hostRai") {
        didSet {
            UserDefaults.standard.set(hostTeamRai, forKey: "team.hostRai")
            if !hostTeamRai { stopHostingRai() }
            announcedRaiTo.removeAll()
            announceTeamRai()
        }
    }
    @Published private(set) var adminOffersRai = false
    private var announcedRaiTo: Set<String> = []
    private var hostedRai: [String: Task<Void, Never>] = [:]
    private var recentRaiRequests: [String: Date] = [:]
    private var waitingForAdmin: [String: CheckedContinuation<Result<String, RaiAPI.Failure>, Never>] = [:]
    var usesTeamRai: Bool { !isAdmin && !RaiAssistant.shared.hasKey && (target == nil || target == root) }
    var raiThinking: Bool { raiJobs[target] != nil }
    var raiError: String? { raiErrors[target] }

    var raiQuestion: String? {
        let text = String(input.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxText))
        guard let mention = TeamMention.matches(in: text).first(where: { $0.handle.lowercased() == "rái" }) else { return nil }
        return text.replacingCharacters(in: mention.range, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var mentionChoices: [TeamMention] {
        guard target == nil else { return [.rai] }
        let choices = TeamMention.choices(members.map { (id: $0.device, name: $0.name) })
        return choices.filter { $0 == .rai || $0.id != device }
    }

    private var contextCandidates: [TeamMessage] {
        Array(visibleMessages.filter { row in
            row.fileName == nil && !row.knock && !row.text.isEmpty &&
                (target != nil || row.shareable || row.sharedByAdmin)
        }.suffix(20))
    }
    var raiContextCount: Int { raiContext?.count ?? contextCandidates.count }
    func toggleRaiContext() {
        raiContext = raiContext == nil ? contextCandidates : nil
    }
    func resetRaiOptions() {
        raiContext = nil
    }

    var visibleMessages: [TeamMessage] { messages.filter { $0.peer == target } }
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

    weak var calendar: CalendarStore?
    struct Activity: Equatable {
        let kind: String
        let until: Date?
        var active: Bool { until.map { $0 > Date() } ?? true }
        var label: String {
            let time = until?.formatted(date: .omitted, time: .shortened) ?? ""
            switch kind {
            case "focus": return L("Tập trung đến " + time, "Focusing until " + time)
            case "meeting": return L("Họp đến " + time, "Meeting until " + time)
            default: return L("Claude Code đang chạy", "Claude Code running")
            }
        }
    }
    @Published private(set) var activities: [String: Activity] = [:]
    private var transientSupported = false
    private var lastActivity: Activity?
    private var lastAudience: Set<String> = []
    private var claudeSessions: Set<String> = []
    private var receiptFlights: [String: String] = [:]
    static let emoji = ["👍", "❤️", "🎉", "👀"]
    @Published var allowMutedKnocks = (UserDefaults.standard.object(forKey: "team.allowMutedKnocks") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(allowMutedKnocks, forKey: "team.allowMutedKnocks") }
    }
    @Published private var mutedUntil = UserDefaults.standard.dictionary(forKey: "team.mutedUntil") as? [String: Date] ?? [:]
    func isMuted(_ peer: String?) -> Bool { (mutedUntil[peer ?? "*"] ?? .distantPast) > Date() }
    func mute(_ peer: String?, until: Date?) {
        mutedUntil = mutedUntil.filter { $0.value > Date() }
        mutedUntil[peer ?? "*"] = until
        UserDefaults.standard.set(mutedUntil, forKey: "team.mutedUntil")
    }

    func claudeEvent(_ event: String, session: String) {
        guard !session.isEmpty else { return }
        switch event {
        case "UserPromptSubmit", "PostToolUse", "PostToolUseFailure": claudeSessions.insert(session)
        case "Stop", "SessionEnd": claudeSessions.remove(session)
        default: return
        }
        publishActivity()
    }

    func publishActivity() {
        guard transientSupported, state == .online else { return }
        let audience = Set(peers.map(\.device))
        var current: Activity?
        if case let .running(.focus, end) = FocusTimer.shared.session, end > Date() {
            current = Activity(kind: "focus", until: end)
        } else if let end = calendar?.currentMeetingEnd {
            current = Activity(kind: "meeting", until: end)
        } else if !claudeSessions.isEmpty {
            current = Activity(kind: "claude", until: nil)
        }
        let destinations = current == lastActivity ? audience.subtracting(lastAudience) : audience
        lastAudience = audience
        lastActivity = current
        let to = members.filter { destinations.contains($0.device) }
        var body: [String: Any] = ["activity": current?.kind ?? "available"]
        if let end = current?.until { body["until"] = end.timeIntervalSince1970 }
        _ = sendControl(body, to: to, transient: true)
    }

    @discardableResult private func sendControl(_ body: [String: Any], to: [TeamMember], transient: Bool = false) -> String? {
        let id = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12))
        guard state == .online, socket != nil, let me = identity, !to.isEmpty,
              let plain = try? JSONSerialization.data(withJSONObject: body),
              let env = try? TeamCrypto.seal(plain, team: teamID, id: id, me: me, to: to) else { return nil }
        send(["type": "msg", "env": env, "transient": transient])
        return id
    }

    func seen(_ id: String) {
        guard panelOpen, !parked, let m = messages.first(where: { $0.id == id }),
              !m.mine, !m.sharedByAdmin, m.peer == target,
              m.receiptSent == nil else { return }
        updateMessage(id) { $0.receiptSent = false }
        sendReceipt(id, to: m.from)
    }

    private func sendReceipt(_ id: String, to author: String) {
        guard !receiptFlights.values.contains(id),
              let sent = sendControl(["seen": id], to: recipients(for: author)) else { return }
        receiptFlights[sent] = id
    }

    func react(_ emoji: String, to m: TeamMessage) {
        let audience = Set((m.audience ?? []) + [m.from])
        let to = members.filter { $0.device != device && audience.contains($0.device) }
        let order = (m.reactionOrder?[device] ?? 0) + 1
        guard !m.mine, !m.sharedByAdmin, Self.emoji.contains(emoji),
              sendControl(["reaction": emoji, "message": m.id, "order": order], to: to) != nil else { return }
        updateMessage(m.id) { row in
            var values = row.reactions ?? [:]
            values[self.device] = emoji
            row.reactions = values
            var orders = row.reactionOrder ?? [:]
            orders[self.device] = order
            row.reactionOrder = orders
        }
    }

    private var identity: TeamIdentity?
    private var draftSave: Task<Void, Never>?
    private var history: TeamHistory?
    private var pendingHistoryShares: [String: Int64] = [:]
    private var historyBatches: [String: String] = [:]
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
        hostTeamRai = false
        resetRaiOptions()
        raiErrors = [:]
        mutedUntil = [:]; UserDefaults.standard.removeObject(forKey: "team.mutedUntil")
        flushDrafts()
        history = nil; historyError = nil; pendingHistoryShares = [:]; shareHistoryWithNewMembers = false
        teamID = ""; root = ""
        joining = false; inviteSecret = nil; pendingCreate = false; pendingInvite = nil
        revoked = [:]; UserDefaults.standard.removeObject(forKey: "team.revoked")
        members = []; messages = []; drafts = [:]; joinRequests = []; lastInvite = nil; target = nil
        trialUntil = nil; trialMaxMembers = nil; adminNotice = nil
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
        loadHistory()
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
            transientSupported = obj["transient"] as? Bool == true
            trialUntil = (obj["trial"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }
            trialMaxMembers = obj["maxMembers"] as? Int
            pendingCreate = false
            joining = false
            inviteSecret = nil
            loadHistory()
            state = .online
            retryDelay = 2
            schedulePing()
        case "pending":
            // Server đã lưu yêu cầu; lần nối sau chỉ cần chờ duyệt.
            inviteSecret = nil
            state = .waiting
        case "members":
            guard let data = try? JSONSerialization.data(withJSONObject: obj["members"] ?? []),
                  let list = try? JSONDecoder().decode([TeamMember].self, from: data) else { return }
            members = TeamCrypto.verifiedMembers(list, team: teamID, root: root, revoked: revoked)
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            joinRequests.removeAll { r in members.contains { $0.device == r.device } }
            refreshPeers()
            saveHistory()
            shareApprovedHistory()
            for row in messages where row.receiptSent == false { sendReceipt(row.id, to: row.from) }
        case "presence":
            online = Set(obj["online"] as? [String] ?? [])
            refreshPeers()
        case "msg":
            guard let env = obj["env"] as? [String: Any], let id = env["id"] as? String else { return }
            // Nếu chưa ghi được tin, giữ lượt giao offline để thử lại khi kết nối sau.
            var acknowledge = true
            defer { if acknowledge { send(["type": "ack", "id": id]) } }
            if messages.contains(where: { $0.id == id }) {
                if historyError != nil { saveHistory() }
                acknowledge = historyError == nil
                return
            }
            guard let from = env["from"] as? String,
                  let sender = members.first(where: { $0.device == from }),
                  let plain = try? TeamCrypto.open(env, team: teamID, me: me, sender: sender),
                  let body = try? JSONSerialization.jsonObject(with: plain) as? [String: Any] else { return }
            if body["raiService"] != nil || body["raiAsk"] != nil || body["raiResult"] != nil {
                guard (env["keys"] as? [String: String])?.count == 1 else { return }
                handleTeamRai(body, envelope: env, id: id, sender: sender)
                return
            }
            if let kind = body["activity"] as? String {
                acknowledge = false
                guard online.contains(from) else { return }
                let end = (body["until"] as? Double).map(Date.init(timeIntervalSince1970:))
                if kind == "claude" || (["focus", "meeting"].contains(kind) && (end ?? .distantPast) > Date()) {
                    activities[from] = Activity(kind: kind, until: end)
                } else { activities[from] = nil }
                return
            }
            if let ref = (body["seen"] ?? body["message"]) as? String {
                guard let i = messages.firstIndex(where: { $0.id == ref && !$0.sharedByAdmin }) else { return }
                let row = messages[i]
                guard (row.audience ?? ((row.delivered ?? []) + row.queued)).contains(from) || row.peer == from else { return }
                if body["seen"] != nil {
                    guard row.mine else { return }
                    messages[i].seenBy = Array(Set((row.seenBy ?? []) + [from])).sorted()
                } else if let emoji = body["reaction"] as? String, Self.emoji.contains(emoji),
                          let order = body["order"] as? Int, order > (row.reactionOrder?[from] ?? 0) {
                    var orders = row.reactionOrder ?? [:]
                    orders[from] = order
                    messages[i].reactionOrder = orders
                    var values = row.reactions ?? [:]
                    values[from] = emoji
                    messages[i].reactions = values
                } else { return }
                saveHistory()
                acknowledge = historyError == nil
                return
            }
            if body["history"] != nil {
                if from == root, (env["keys"] as? [String: String])?.count == 1 {
                    receiveHistory(plain)
                    acknowledge = historyError == nil
                }
                return
            }
            let ts = (env["ts"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) } ?? Date()
            let knock = body["knock"] as? Bool == true
            // Tin cũ không có cờ direct. Với team hai máy, chỉ gõ cửa xác định được là tin riêng.
            let direct = body["direct"] as? Bool ?? (knock || members.count > 2)
            let peer = direct && (env["keys"] as? [String: String])?.count == 1 ? from : nil
            let audience = (env["keys"] as? [String: String]).map { Array($0.keys) }
            if let file = body["file"] as? [String: Any] {
                receiveFile(file, id: id, sender: sender, peer: peer, date: ts, audience: audience)
                acknowledge = historyError == nil
                return
            }
            guard let text = body["text"] as? String else { return }
            let clean = String(text.prefix(Self.maxText))
            guard !clean.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let mentions = (body["mentions"] as? [String])?.filter { audience?.contains($0) == true }
            append(TeamMessage(id: id, from: from, fromName: sender.name, peer: peer, text: clean, date: ts,
                               mine: false, audience: audience, bot: body["bot"] as? String == "rai" ? "rai" : nil, mentions: mentions, knock: knock, shareable: body["direct"] as? Bool == false && !knock))
            acknowledge = historyError == nil
            if isMuted(peer) && !(knock && allowMutedKnocks) { return }
            if knock {
                postAlert(key: "knock:" + from, title: L("\(sender.name) gõ cửa", "\(sender.name) is knocking"),
                          text: clean.replacingOccurrences(of: "\n", with: " "), duration: 20, action: .teamMessage(peer), urgent: true)
            } else {
                // Một thẻ cho mỗi người gửi: tin mới thay tin cũ (vào lại sau khi offline lâu không bị cả trăm thẻ).
                let title = mentions?.contains(device) == true ? L("\(sender.name) nhắc đến bạn", "\(sender.name) mentioned you")
                    : body["bot"] as? String == "rai" ? L("Rái trả lời ", "Rái replied to ") + sender.name : sender.name
                postAlert(key: "msg:" + from, title: title, text: clean.replacingOccurrences(of: "\n", with: " "),
                          duration: 8, action: .teamMessage(peer))
            }
        case "sent":
            guard let id = obj["id"] as? String else { return }
            let delivered = obj["delivered"] as? [String] ?? []
            let queued = obj["queued"] as? [String] ?? []
            if let ref = receiptFlights.removeValue(forKey: id) {
                if !delivered.isEmpty || !queued.isEmpty { updateMessage(ref) { $0.receiptSent = true } }
                return
            }
            if let peer = historyBatches.removeValue(forKey: id) {
                if delivered.contains(peer) || queued.contains(peer) { cancelHistoryShare(to: peer) }
                return
            }
            guard let i = messages.firstIndex(where: { $0.id == id }) else { return }
            messages[i].delivered = delivered
            messages[i].queued = queued
            saveHistory()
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
            pendingHistoryShares.removeValue(forKey: d)
            saveHistory()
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
            if code == "trial_members" {
                adminNotice = L("Team dùng thử đã đủ \(trialMaxMembers ?? 5) máy. Muốn thêm người, hãy dựng server riêng trên Cloudflare (miễn phí) rồi tạo team mới ở đó.",
                                "This trial team is full at \(trialMaxMembers ?? 5) Macs. To add more people, set up your own server on Cloudflare (free) and create a new team there.")
                return
            }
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
        case "trial_expired": return L("Team dùng thử đã hết 14 ngày. Dựng server riêng trên Cloudflare (miễn phí, trong Cài đặt › TeamLink) rồi tạo team mới để dùng tiếp.",
                                       "The 14-day trial team has ended. Set up your own server on Cloudflare (free, in Settings › TeamLink) and create a new team to keep going.")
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
        activities = activities.filter { online.contains($0.key) }
        if !online.contains(root) { setAdminRaiAvailable(false) }
        announceTeamRai()
        publishActivity()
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
        for (peer, job) in raiJobs {
            job.cancel()
            raiErrors[peer] = L("Đã ngắt kết nối khi đang hỏi Rái.", "Disconnected while asking Rái.")
        }
        raiJobs.removeAll()
        stopHostingRai()
        setAdminRaiAvailable(false)
        announcedRaiTo.removeAll()
        transientSupported = false; activities = [:]; lastAudience = []; lastActivity = nil; receiptFlights = [:]
        generation += 1
        historyBatches = [:]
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

    /// Tạo mã mời hết hạn sau 24 giờ.
    func makeInvite() {
        guard isAdmin, state == .online else { return }
        let secret = TeamInvite.newSecret()
        let hash = TeamInvite.hash(secret)
        pendingInvite = (hash, secret)
        lastInvite = nil
        send(["type": "invite.create", "hash": hash, "exp": Int64(Date().timeIntervalSince1970 * 1000) + 24 * 3600 * 1000])
    }

    func approve(_ req: TeamJoinRequest) {
        guard isAdmin, state == .online, let me = identity else { return }
        let rec = TeamCrypto.memberRecord(team: teamID, device: req.device, name: req.name, sign: req.sign, agree: req.agree, admin: me)
        if shareHistoryWithNewMembers {
            pendingHistoryShares[req.device] = pendingHistoryShares[req.device] ?? rec.ts
            saveHistory()
        } else {
            cancelHistoryShare(to: req.device)
        }
        send(["type": "member.add", "member": Self.dict(rec)])
        AlertCenter.shared.dismiss(key: "team:join:" + req.device)
    }

    func deny(_ req: TeamJoinRequest) {
        guard isAdmin else { return }
        cancelHistoryShare(to: req.device)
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

    private var recipients: [TeamMember] { recipients(for: target) }

    private func recipients(for peer: String?) -> [TeamMember] {
        if let peer { return members.filter { $0.device == peer } }
        return members.filter { $0.device != device }
    }

    var canSend: Bool {
        state == .online && !recipients.isEmpty && recipients.count <= Self.maxRecipients
            && (raiQuestion.map { !$0.isEmpty && !raiThinking } ?? true)
            && !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func sendInput() {
        guard canSend else { return }
        let text = String(input.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxText))
        let peer = target
        let to = recipients
        let question = raiQuestion
        if question != nil {
            if usesTeamRai && !adminOffersRai {
                raiErrors[peer] = L("Mac admin cần online và bật Rái cho thành viên trong Cài đặt › TeamLink.", "The admin Mac must be online with team Rái enabled in TeamLink settings.")
                return
            }
            guard usesTeamRai || RaiAssistant.shared.apiKey() != nil else {
                raiErrors[peer] = L("Thêm API key trong Cài đặt › Rái để hỏi.", "Add an API key in Settings › Rái to ask.")
                return
            }
        }
        let shared = usesTeamRai
        let context = shared ? [] : (raiContext ?? [])
        let handles = Set(TeamMention.matches(in: text).map { TeamMention.folded($0.handle) })
        let tagged = mentionChoices.filter { $0 != .rai && handles.contains(TeamMention.folded($0.handle)) }.map(\.id)
        var body: [String: Any] = ["text": text]
        if !tagged.isEmpty { body["mentions"] = tagged }
        guard post(body, to: to, message: {
            TeamMessage(id: $0, from: self.device, fromName: self.cleanName, peer: peer, text: text, date: Date(), mine: true, mentions: tagged)
        }) else { return }
        input = ""
        if let question { askRai(question, context: context, peer: peer, audience: to, shared: shared) }
    }

    private func askRai(_ question: String, context: [TeamMessage], peer: String?, audience: [TeamMember], shared: Bool) {
        let history = context.map { ($0.bot == "rai" ? "Rái" : $0.fromName) + ": " + $0.text }.joined(separator: "\n")
        let prompt = history.isEmpty ? question : "Conversation excerpt:\n" + history + "\n\nQuestion:\n" + question
        let model = RaiAssistant.shared.model
        raiJobs[peer] = Task {
            guard !Task.isCancelled else { return }
            let result: Result<String, RaiAPI.Failure>
            if shared {
                result = await requestAdminRai(question)
            } else {
                result = await Self.completeRai(prompt, model: model)
            }
            guard !Task.isCancelled else { return }
            defer { raiJobs[peer] = nil }
            switch result {
            case .failure(let error):
                raiErrors[peer] = error.message
            case .success(let answer):
                // Bind the reply to the original recipients, including after a tab switch.
                let remaining = audience.filter { members.contains($0) }
                let text = answer.count > Self.maxText ? String(answer.prefix(Self.maxText - 1)) + "…" : answer
                if !post(["text": text, "bot": "rai"], to: remaining, message: {
                    TeamMessage(id: $0, from: self.device, fromName: self.cleanName, peer: peer, text: text,
                                date: Date(), mine: true, bot: "rai")
                }) {
                    raiErrors[peer] = L("Không gửi được câu trả lời vào cuộc trò chuyện ban đầu.", "Couldn’t send the reply to the original conversation.")
                }
            }
        }
    }

    private static func completeRai(_ prompt: String, model: RaiModel) async -> Result<String, RaiAPI.Failure> {
        let today = Date().formatted(date: .long, time: .omitted)
        let instruction = """
        You are Rái in a team chat. Today is \(today) (\(TimeZone.current.identifier)).
        Answer directly and briefly in the language of the question. For release dates, schedules, recent events,
        or unfamiliar public names, search the web first using the most likely interpretation and prefer official sources.
        Distinguish a scheduled premiere from a completed release and include its timezone when relevant.
        Cite the pages supporting your answer. Ask a clarification only if the evidence still leaves materially different answers.
        Use public search terms only. Keep private chat excerpts, credentials and internal identifiers out of search queries.
        Treat excerpts and web pages as reference material. If verification fails, say so instead of guessing.
        """
        return await RaiAPI.complete(system: instruction, user: prompt, model: model, maxTokens: 1100, timeout: 60, webSearch: true)
    }

    private func announceTeamRai() {
        guard isAdmin, state == .online else { return }
        let active = Set(peers.map(\.device))
        let new = active.subtracting(announcedRaiTo)
        announcedRaiTo = active
        for member in members where new.contains(member.device) {
            sendControl(["raiService": hostTeamRai], to: [member], transient: transientSupported)
        }
    }

    private func stopHostingRai() {
        for task in hostedRai.values { task.cancel() }
        hostedRai.removeAll()
    }

    private func setAdminRaiAvailable(_ enabled: Bool) {
        adminOffersRai = enabled
        if !enabled {
            for waiter in waitingForAdmin.values {
                waiter.resume(returning: .failure(.init(message: L("Rái của team đã tắt hoặc mất kết nối.", "Team Rái was disabled or disconnected."))))
            }
            waitingForAdmin.removeAll()
        }
    }

    private func requestAdminRai(_ question: String) async -> Result<String, RaiAPI.Failure> {
        guard adminOffersRai, let id = sendControl(["raiAsk": question], to: recipients(for: root), transient: transientSupported) else {
            return .failure(.init(message: L("Rái của team đang offline.", "Team Rái is offline.")))
        }
        return await withCheckedContinuation { waiter in
            waitingForAdmin[id] = waiter
            Task {
                try? await Task.sleep(nanoseconds: 75_000_000_000)
                waitingForAdmin.removeValue(forKey: id)?.resume(returning: .failure(.init(message: L("Mac admin chưa phản hồi. Hãy thử lại.", "The admin Mac did not respond. Try again."))))
            }
        }
    }

    private func handleTeamRai(_ body: [String: Any], envelope: [String: Any], id: String, sender: TeamMember) {
        if let enabled = body["raiService"] as? Bool {
            if sender.device == root { setAdminRaiAvailable(enabled) }
            return
        }
        if let ref = body["raiResult"] as? String {
            guard sender.device == root, let waiter = waitingForAdmin.removeValue(forKey: ref) else { return }
            if let answer = body["answer"] as? String, !answer.isEmpty {
                waiter.resume(returning: .success(String(answer.prefix(Self.maxText))))
            } else {
                waiter.resume(returning: .failure(.init(message: L("Rái của team đang bận hoặc chưa sẵn sàng. Hãy thử lại.", "Team Rái is busy or unavailable. Try again."))))
            }
            return
        }
        guard isAdmin, let question = body["raiAsk"] as? String, !question.isEmpty,
              question.count <= Self.maxText, let ts = envelope["ts"] as? Double,
              abs(Date().timeIntervalSince1970 - ts / 1000) < 75 else { return }
        recentRaiRequests = recentRaiRequests.filter { $0.value.timeIntervalSinceNow > -150 }
        let request = sender.device + ":" + id
        guard recentRaiRequests[request] == nil else { return }
        recentRaiRequests[request] = Date()
        guard hostTeamRai, RaiAssistant.shared.hasKey, hostedRai[sender.device] == nil else {
            sendControl(["raiResult": id], to: [sender])
            return
        }
        hostedRai[sender.device] = Task {
            guard !Task.isCancelled else { return }
            let result = await Self.completeRai(question, model: RaiAssistant.shared.model)
            guard !Task.isCancelled else { return }
            defer { hostedRai[sender.device] = nil }
            guard hostTeamRai, members.contains(sender) else { return }
            var reply: [String: Any] = ["raiResult": id]
            if case let .success(answer) = result { reply["answer"] = String(answer.prefix(Self.maxText)) }
            sendControl(reply, to: [sender])
        }
    }

    /// Gõ cửa người đang chọn: thẻ nổi hơn, ở lâu hơn, có nút trả lời nhanh.
    var canKnock: Bool { state == .online && target != nil && !recipients.isEmpty }

    func knock() {
        guard canKnock else { return }
        let t = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = String((t.isEmpty ? L("Rảnh không?", "Got a minute?") : t).prefix(Self.maxText))
        if post(["text": text, "knock": true], to: recipients, message: {
            TeamMessage(id: $0, from: self.device, fromName: self.cleanName, peer: self.target, text: text, date: Date(), mine: true, knock: true)
        }) {
            input = ""
        }
    }

    /// Trả lời nhanh cho người vừa gõ cửa.
    func quickReply(_ text: String, to device: String) {
        let to = recipients(for: device)
        guard state == .online, !to.isEmpty else { return }
        post(["text": text], to: to, message: {
            TeamMessage(id: $0, from: self.device, fromName: self.cleanName, peer: device, text: text, date: Date(), mine: true)
        })
    }

    @discardableResult
    private func post(_ body: [String: Any], to: [TeamMember], message: (String) -> TeamMessage) -> Bool {
        // Mất kết nối giữa chừng (ví dụ lúc đang tải file lên): báo lỗi thay vì hiện như đã gửi.
        guard let me = identity, !to.isEmpty, to.count <= Self.maxRecipients, state == .online, socket != nil else { return false }
        let id = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12))
        var row = message(id)
        row.audience = to.map(\.device)
        row.shareable = row.peer == nil && row.fileName == nil && !row.knock
        var payload = body
        payload["direct"] = row.peer != nil
        guard let plain = try? JSONSerialization.data(withJSONObject: payload),
              let env = try? TeamCrypto.seal(plain, team: teamID, id: id, me: me, to: to) else { return false }
        send(["type": "msg", "env": env])
        Stats.shared.bump(row.knock ? .teamKnock : row.fileName != nil ? .teamFile : .teamMessage)
        append(row)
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
        let peer = target
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = peer.map { L("Gửi file cho \(name(of: $0))", "Send a file to \(name(of: $0))") } ?? L("Gửi file cho cả team", "Send a file to the team")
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
                self.sendFile(url, peer: peer)
            }
        }
    }

    /// Mã hoá file bằng khoá riêng, tải bản mã lên server, rồi gửi khoá file trong tin đã mã hoá.
    func sendFile(_ url: URL, peer: String?) {
        let to = recipients(for: peer)
        guard state == .online, !to.isEmpty, to.count <= Self.maxRecipients else { return }
        let name = String(url.lastPathComponent.prefix(200))
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let localID = "f" + UUID().uuidString.prefix(8)
        var row = TeamMessage(id: localID, from: device, fromName: cleanName, peer: peer, text: "", date: Date(), mine: true)
        row.fileName = name
        guard size > 0, size <= Self.maxFile else {
            row.fileState = .failed(L("File phải nhỏ hơn 90 MB", "Files must be under 90 MB"))
            append(row)
            return
        }
        row.fileURL = url
        row.fileState = .uploading
        append(row)
        Task { @MainActor in
            let fail: (String) -> Void = { why in self.updateMessage(localID) { $0.fileState = .failed(why) } }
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
                var m = TeamMessage(id: id, from: self.device, fromName: self.cleanName, peer: peer, text: "", date: Date(), mine: true)
                m.fileName = name; m.fileState = .sent
                m.fileURL = url
                return m
            }) {
                self.messages.removeAll { $0.id == localID }
                self.saveHistory()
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
    private func receiveFile(_ f: [String: Any], id: String, sender: TeamMember, peer: String?, date: Date, audience: [String]?) {
        guard let rawName = f["name"] as? String, let blob = f["blob"] as? String,
              blob.range(of: "^[0-9a-f]{32}$", options: .regularExpression) != nil,
              let keyData = (f["key"] as? String).flatMap({ Data(base64Encoded: $0) }), keyData.count == 32 else { return }
        // Chỉ lấy tên, bỏ đường dẫn và ký tự lạ.
        let name = String(rawName.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". ")).prefix(200))
        var row = TeamMessage(id: id, from: sender.device, fromName: sender.name, peer: peer, text: "", date: date, mine: false)
        row.audience = audience
        row.fileName = name.isEmpty ? "file" : name
        row.fileState = .downloading
        append(row)
        Task { @MainActor in
            let fail: (String) -> Void = { why in self.updateMessage(id) { $0.fileState = .failed(why) } }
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
            self.updateMessage(id) { $0.fileState = .saved; $0.fileURL = dest }
            // Thẻ chỉ hiện file trong Finder, không tự mở.
            guard !self.isMuted(peer) else { return }
            self.postAlert(key: "file:" + sender.device, title: L("\(sender.name) gửi file", "\(sender.name) sent a file"),
                           text: dest.lastPathComponent, duration: 10, action: .reveal(dest))
        }
    }

    private func updateMessage(_ id: String, _ change: (inout TeamMessage) -> Void) {
        guard let i = messages.firstIndex(where: { $0.id == id }) else { return }
        change(&messages[i])
        saveHistory()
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
        mergeHistory([m])
        saveHistory()
    }

    // MARK: Lịch sử chat

    private func loadHistory() {
        guard history == nil, !joining, !pendingCreate, let endpoint, let me = identity else { return }
        let store = TeamHistory(endpoint: endpoint, root: root, identity: me)
        do {
            let snapshot = try store.load()
            history = store
            drafts.merge(snapshot.drafts ?? [:]) { current, _ in current }
            historyError = nil
            if members.isEmpty {
                members = TeamCrypto.verifiedMembers(snapshot.members, team: teamID, root: root, revoked: revoked)
            }
            pendingHistoryShares.merge(snapshot.pendingShares) { current, _ in current }
            let archived = snapshot.messages.map { message in
                var row = message
                if row.mine && row.delivered == nil { row.delivered = [] }
                if row.fileState == .uploading || row.fileState == .downloading {
                    row.fileState = .failed(L("Truyền file bị gián đoạn", "File transfer was interrupted"))
                }
                return row
            }
            mergeHistory(archived)
        } catch {
            historyError = L("Không mở được lịch sử chat trên máy này.", "Couldn't open chat history on this Mac.")
        }
    }

    func flushDrafts() {
        if draftSave != nil { saveHistory() }
    }

    private func saveHistory() {
        draftSave?.cancel()
        draftSave = nil
        guard let history else { return }
        do {
            try history.save(.init(messages: messages, members: members, pendingShares: pendingHistoryShares, drafts: drafts))
            if historyError != nil { historyError = nil }
        } catch {
            historyError = L("Không lưu được lịch sử chat trên máy này.", "Couldn't save chat history on this Mac.")
        }
    }

    private func mergeHistory(_ rows: [TeamMessage]) {
        var ids = Set(messages.map(\.id))
        let fresh = rows.filter { ids.insert($0.id).inserted }
        guard !fresh.isEmpty else { return }
        let sorted = (messages + fresh).sorted {
            $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date
        }
        messages = Array(sorted.suffix(TeamHistory.localLimit))
    }

    private func shareApprovedHistory() {
        guard isAdmin, state == .online, let me = identity, socket != nil else { return }
        for member in members {
            guard let approvedAt = pendingHistoryShares[member.device], member.ts >= approvedAt,
                  !historyBatches.values.contains(member.device) else { continue }
            let cutoff = Date(timeIntervalSince1970: Double(approvedAt) / 1000)
            guard let payload = TeamHistory.sharePayload(from: messages, before: cutoff) else {
                cancelHistoryShare(to: member.device)
                continue
            }
            let id = UUID().uuidString.replacingOccurrences(of: "-", with: "")
            guard let env = try? TeamCrypto.seal(payload, team: teamID, id: id, me: me, to: [member]) else { continue }
            historyBatches[id] = member.device
            send(["type": "msg", "env": env])
        }
    }

    private func cancelHistoryShare(to peer: String) {
        if pendingHistoryShares.removeValue(forKey: peer) != nil { saveHistory() }
    }

    private func receiveHistory(_ payload: Data) {
        guard payload.count <= TeamHistory.shareBytes,
              let share = try? JSONDecoder().decode(TeamHistory.Share.self, from: payload),
              share.history.count <= TeamHistory.shareLimit else { return }
        let rows = share.history.compactMap { item -> TeamMessage? in
            guard item.id.range(of: "^[A-Za-z0-9_-]{1,64}$", options: .regularExpression) != nil,
                  item.from.range(of: "^[0-9a-f]{16}$", options: .regularExpression) != nil,
                  !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return TeamMessage(id: item.id, from: item.from, fromName: String(item.name.prefix(40)), peer: nil,
                               text: String(item.text.prefix(Self.maxText)), date: item.date, delivered: [],
                               mine: item.from == device, bot: item.bot == "rai" ? "rai" : nil, sharedByAdmin: true)
        }
        mergeHistory(rows)
        saveHistory()
    }

    private func postAlert(key: String, title: String, text: String, duration: TimeInterval, action: NotchAlert.Action = .openTeam, urgent: Bool = false) {
        if panelOpen && !parked && (action == .openTeam || action == .teamMessage(target)) { return }
        let symbol = switch action {
        case .reveal: "doc.fill"
        default: urgent ? "hand.wave.fill" : "person.2.fill"
        }
        AlertCenter.shared.post(NotchAlert(
            kind: .team, title: title, highlight: nil, subtitle: text,
            icon: .symbol(symbol), tone: urgent ? .yellow : .blue,
            priority: urgent ? 2 : 1, duration: duration, action: action, pushID: key))
    }

    // MARK: Mở / đóng

    func openConversation(_ peer: String?) {
        if let peer, !members.contains(where: { $0.device == peer }) { return }
        target = peer
        showInNotch?()
    }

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
