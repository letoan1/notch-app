import AppKit

/// Canh PR của người dùng trong một org GitHub: PR mở vào nhánh nền khác nhánh quy định (mặc định
/// AntBuddy-Jsc → saas-k8s) thì báo một lần trên notch, kèm nút đổi base. Dùng `gh` đã đăng nhập trên máy,
/// không lưu token. Kiểm tra theo lịch của hệ thống (NSBackgroundActivityScheduler, ~5 phút) và lúc máy thức dậy.
@MainActor
final class PRBaseWatch: ObservableObject {
    static let shared = PRBaseWatch()

    struct PR: Identifiable, Equatable {
        let repo: String      // owner/name
        let number: Int
        let title: String
        let url: URL
        let base: String
        var id: String { "\(repo)#\(number)" }
        var shortRepo: String { repo.split(separator: "/").last.map(String.init) ?? repo }
    }

    @Published var enabled: Bool { didSet { save(enabled, "prBase.enabled"); enabled ? start() : stop() } }
    @Published var org: String { didSet { save(org, "prBase.org"); orgChanged() } }
    @Published var base: String { didSet { save(base, "prBase.base"); orgChanged() } }

    /// PR mở đang sai nhánh (lần kiểm tra gần nhất).
    @Published private(set) var wrong: [PR] = []
    @Published private(set) var openCount = 0
    @Published private(set) var lastCheck: Date?
    /// Lỗi lần gần nhất (không có gh, chưa đăng nhập, gh không thấy org…).
    @Published private(set) var problem: String?
    @Published private(set) var checking = false
    @Published private(set) var retargeting: Set<String> = []

    private var scheduler: NSBackgroundActivityScheduler?
    private var wakeObserver: NSObjectProtocol?
    /// "repo#số@base" đã báo: không báo lại cùng PR với cùng nhánh sai.
    private var warned: Set<String>

    private init() {
        let d = UserDefaults.standard
        enabled = d.object(forKey: "prBase.enabled") as? Bool ?? true
        org = d.string(forKey: "prBase.org") ?? "AntBuddy-Jsc"
        base = d.string(forKey: "prBase.base") ?? "saas-k8s"
        warned = Set(d.stringArray(forKey: "prBase.warned") ?? [])
    }

    private func save(_ value: Any, _ key: String) { UserDefaults.standard.set(value, forKey: key) }

    private var cleanOrg: String { org.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanBase: String { base.trimmingCharacters(in: .whitespacesAndNewlines) }

    // MARK: Lịch kiểm tra

    func start() {
        guard enabled, scheduler == nil else { return }
        let s = NSBackgroundActivityScheduler(identifier: "io.github.letoan1.roost.prbase")
        s.repeats = true
        s.interval = 5 * 60
        s.tolerance = 2 * 60
        s.qualityOfService = .utility
        s.schedule { done in
            DispatchQueue.main.async { PRBaseWatch.shared.check(); done(.finished) }
        }
        scheduler = s
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in
            // Đợi mạng lên lại rồi mới hỏi GitHub.
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { MainActor.assumeIsolated { PRBaseWatch.shared.check() } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { MainActor.assumeIsolated { PRBaseWatch.shared.check() } }
    }

    func stop() {
        scheduler?.invalidate()
        scheduler = nil
        if let o = wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(o) }
        wakeObserver = nil
        wrong = []
    }

    private var orgTask: DispatchWorkItem?
    /// Đổi org / nhánh trong Cài đặt: gõ xong mới kiểm tra lại.
    private func orgChanged() {
        orgTask?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated { PRBaseWatch.shared.check() } }
        orgTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    // MARK: Kiểm tra

    func check() {
        guard enabled, !checking, !cleanOrg.isEmpty, !cleanBase.isEmpty else { return }
        guard let gh = Self.ghPath else {
            problem = L("Không tìm thấy lệnh gh. Cài bằng: brew install gh, rồi gh auth login.",
                        "The gh command was not found. Install it with brew install gh, then run gh auth login.")
            return
        }
        checking = true
        let org = cleanOrg, base = cleanBase
        let query = """
        query($q:String!,$org:String!){organization(login:$org){repositories(privacy:PRIVATE){totalCount}}\
        search(query:$q,type:ISSUE,first:100){nodes{... on PullRequest{number title url baseRefName repository{nameWithOwner}}}}}
        """
        let args = ["api", "graphql", "-f", "q=is:pr is:open author:@me org:\(org)", "-f", "org=\(org)", "-f", "query=\(query)"]
        Self.run(gh, args) { status, out, err in
            MainActor.assumeIsolated { self.finishCheck(status: status, out: out, err: err, org: org, base: base) }
        }
    }

    private func finishCheck(status: Int32, out: Data, err: String, org: String, base: String) {
        checking = false
        lastCheck = Date()
        guard org == cleanOrg, base == cleanBase else { return }
        let json = try? JSONSerialization.jsonObject(with: out) as? [String: Any]
        let data = json?["data"] as? [String: Any]
        guard status == 0 || data != nil, let data else {
            problem = err.contains("auth login") || err.contains("not logged")
                ? L("gh chưa đăng nhập. Chạy gh auth login trong Terminal.", "gh is not signed in. Run gh auth login in Terminal.")
                : L("Không hỏi được GitHub: ", "Couldn't reach GitHub: ") + String(err.prefix(140))
            return
        }
        let orgInfo = data["organization"] as? [String: Any]
        let nodes = ((data["search"] as? [String: Any])?["nodes"] as? [[String: Any]]) ?? []
        let prs: [PR] = nodes.compactMap { n in
            guard let number = n["number"] as? Int, let url = (n["url"] as? String).flatMap(URL.init(string:)),
                  let repo = (n["repository"] as? [String: Any])?["nameWithOwner"] as? String else { return nil }
            return PR(repo: repo, number: number, title: n["title"] as? String ?? "", url: url,
                      base: n["baseRefName"] as? String ?? "")
        }
        openCount = prs.count
        if orgInfo == nil {
            problem = L("Không thấy org \(org) trên GitHub.", "Organization \(org) was not found on GitHub.")
        } else if ((orgInfo?["repositories"] as? [String: Any])?["totalCount"] as? Int ?? 0) == 0, prs.isEmpty {
            // Không thấy repo riêng nào của org: token của gh không phủ org này.
            problem = L("Tài khoản gh đang dùng chưa có quyền vào \(org) (token có thể chỉ cấp cho repo cá nhân). Chạy gh auth login lại và chọn quyền cho org.",
                        "The signed-in gh account can't see \(org) (the token may only cover personal repos). Run gh auth login again and grant org access.")
        } else {
            problem = nil
        }
        wrong = prs.filter { $0.base != base }
        // Bỏ dấu đã báo của PR đã đóng hoặc đã sửa, để lần sau sai lại vẫn báo.
        let live = Set(wrong.map { "\($0.id)@\($0.base)" })
        let fresh = wrong.filter { !warned.contains("\($0.id)@\($0.base)") }
        warned = warned.intersection(live).union(fresh.map { "\($0.id)@\($0.base)" })
        save(Array(warned), "prBase.warned")
        for pr in fresh.prefix(3) { post(pr, base: base) }
    }

    private func post(_ pr: PR, base: String) {
        AlertCenter.shared.post(NotchAlert(
            kind: .prBase, title: L("PR vào nhầm nhánh", "PR on the wrong base"),
            highlight: pr.base,
            subtitle: "\(pr.shortRepo) #\(pr.number) \(pr.title)",
            icon: .symbol("arrow.triangle.branch"), tone: .yellow, priority: 1, duration: 20,
            action: .open(pr.url), pushID: pr.id,
            button: L("Đổi sang \(base)", "Move to \(base)"),
            buttonAction: .retargetPR(repo: pr.repo, number: pr.number, base: base)))
    }

    // MARK: Đổi base

    func retarget(repo: String, number: Int, to base: String) {
        let id = "\(repo)#\(number)"
        guard let gh = Self.ghPath, !retargeting.contains(id) else { return }
        retargeting.insert(id)
        Self.run(gh, ["api", "-X", "PATCH", "repos/\(repo)/pulls/\(number)", "-f", "base=\(base)", "--jq", ".base.ref"]) { status, out, err in
            MainActor.assumeIsolated {
                self.retargeting.remove(id)
                let ok = status == 0 && String(decoding: out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == base
                let short = repo.split(separator: "/").last.map(String.init) ?? repo
                if ok { self.wrong.removeAll { $0.id == id } }
                AlertCenter.shared.post(NotchAlert(
                    kind: .prBase, title: ok ? L("Đã đổi base sang", "Base moved to") : L("Chưa đổi được base", "Couldn't move the base"),
                    highlight: ok ? base : nil,
                    subtitle: ok ? "\(short) #\(number)" : String(err.prefix(140)),
                    icon: .symbol(ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"),
                    tone: ok ? .green : .red, priority: 1, duration: ok ? 4 : 8, action: .none, pushID: id))
            }
        }
    }

    // MARK: gh

    static var ghPath: String? {
        ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Chạy gh ngoài luồng chính, gọi lại trên main queue.
    private static func run(_ path: String, _ args: [String],
                            done: @escaping @Sendable (Int32, Data, String) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = args
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
            env["GH_PROMPT_DISABLED"] = "1"
            env["NO_COLOR"] = "1"
            p.environment = env
            let out = Pipe(), err = Pipe()
            p.standardOutput = out
            p.standardError = err
            p.standardInput = FileHandle.nullDevice
            do { try p.run() } catch {
                DispatchQueue.main.async { done(-1, Data(), error.localizedDescription) }
                return
            }
            let o = out.fileHandleForReading.readDataToEndOfFile()
            let e = err.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            let status = p.terminationStatus
            DispatchQueue.main.async { done(status, o, String(decoding: e, as: UTF8.self)) }
        }
    }
}
