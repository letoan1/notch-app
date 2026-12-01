import AppKit
import SwiftUI

struct ChirpCard: Codable, Identifiable, Equatable {
    let cardId: Int
    let due: String?
    let lemma: String
    let ipa: String?
    let meaningVi: String
    let sentence: String?
    let stageLabel: String?
    let hard: Bool?
    var id: Int { cardId }
}

/// Một lần Nhớ/Quên chờ gửi (giữ `reviewedAt` để gửi muộn vẫn đúng giờ ôn).
struct ChirpResult: Codable, Equatable {
    let cardId: Int
    let remembered: Bool
    let reviewedAt: String
    let seconds: Int?
}

struct ChirpSummary: Codable, Equatable {
    var due: Int
    var streak: Int
}

/// Kết nối Chirp (ôn từ vựng): địa chỉ trong UserDefaults, token `chirp_…` trong Keychain.
/// Thẻ cần ôn + hàng đợi kết quả lưu ở Application Support/Roost/chirp.json để mất mạng vẫn ôn được.
@MainActor
final class ChirpClient: ObservableObject {
    static let shared = ChirpClient()
    static let tokenService = "io.github.letoan1.roost.chirp"
    static let defaultURL = "https://chirp-two-bay.vercel.app"
    static let syncEvery: TimeInterval = 30 * 60

    enum Status: Equatable { case unknown, checking, connected, failed(String) }

    @Published var baseURL: String = UserDefaults.standard.string(forKey: "chirp.url") ?? ChirpClient.defaultURL {
        didSet { UserDefaults.standard.set(baseURL, forKey: "chirp.url"); status = .unknown }
    }
    /// Cờ trong UserDefaults để lúc mở app không phải đọc Keychain (hộp thoại Keychain chặn main thread).
    @Published private(set) var hasToken: Bool = UserDefaults.standard.object(forKey: "chirp.hasToken") as? Bool
        ?? !(Keychain.read(ChirpClient.tokenService) ?? "").isEmpty
    @Published private(set) var status: Status = .unknown
    @Published private(set) var summary: ChirpSummary?
    @Published private(set) var cards: [ChirpCard] = []
    @Published private(set) var queue: [ChirpResult] = []
    /// Màn ôn thẻ đang thay nội dung notch (nút Chirp trong Bố cục notch).
    @Published var panelOpen = false

    private var tokenCache: String?
    private var timer: Timer?
    private var syncing = false
    @Published private(set) var lastSync: Date?

    private init() { load() }

    // MARK: Token

    func setToken(_ value: String) {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        Keychain.write(Self.tokenService, v)
        tokenCache = v
        setHasToken(!v.isEmpty)
        status = .unknown
    }

    func disconnect() {
        Keychain.write(Self.tokenService, "")
        tokenCache = ""
        setHasToken(false)
        status = .unknown
        summary = nil
        cards = []
        panelOpen = false
        timer?.invalidate()
        save()
    }

    private func setHasToken(_ v: Bool) {
        hasToken = v
        UserDefaults.standard.set(v, forKey: "chirp.hasToken")
    }

    func checkConnection() async {
        status = .checking
        await sync(force: true)
        if status == .checking { status = .unknown }   // đang đồng bộ dở từ trước
    }

    /// Lưu token rồi thử đồng bộ ngay. Không được thì bỏ token, giữ lời báo lỗi để hiện ra.
    func connect(_ value: String) async {
        setToken(value)
        await checkConnection()
        guard case .failed(let m) = status else { return }
        disconnect()
        status = .failed(m)
    }

    /// Ô vuông của logo sáng vàng khi có thẻ đến hạn.
    var dueDot: Color? { (summary?.due ?? 0) > 0 ? ChirpMark.yellow : nil }

    /// Trang lấy token trên Chirp.
    var settingsPage: URL? { Self.endpoint(baseURL, "/settings") }

    // MARK: Đồng bộ

    /// Gửi hàng đợi, lấy status + thẻ, hẹn lần sau. Chỉ chạy khi có token.
    func sync(force: Bool = false) async {
        guard hasToken, !syncing else { return }
        if !force, let lastSync, Date().timeIntervalSince(lastSync) < 120 { return }
        syncing = true
        defer { syncing = false; scheduleNext() }
        await flush()
        do {
            summary = try JSONDecoder().decode(ChirpSummary.self, from: try await send("GET", "/api/roost/status"))
            struct Cards: Decodable { let cards: [ChirpCard] }
            let fresh = try JSONDecoder().decode(Cards.self, from: try await send("GET", "/api/roost/cards?limit=20")).cards
            let pending = Set(queue.map(\.cardId))
            cards = fresh.filter { !pending.contains($0.cardId) }
            lastSync = Date()
            status = .connected
            save()
        } catch {
            status = .failed(Self.message(error))
        }
    }

    /// Mạng vừa có lại: gửi các kết quả còn đợi.
    func networkBack() {
        guard hasToken else { return }
        Task { await sync(force: !queue.isEmpty) }
    }

    /// Một hẹn giờ 30 phút (không chạy liên tục), chỉ khi có token.
    private func scheduleNext() {
        timer?.invalidate()
        guard hasToken else { return }
        let t = Timer(timeInterval: Self.syncEvery, repeats: false) { _ in
            MainActor.assumeIsolated { Task { await ChirpClient.shared.sync(force: true) } }
        }
        t.tolerance = 120
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func answer(_ card: ChirpCard, remembered: Bool, seconds: Int?) {
        queue.append(ChirpResult(cardId: card.cardId, remembered: remembered,
                                 reviewedAt: ISO8601DateFormatter().string(from: Date()), seconds: seconds))
        cards.removeAll { $0.cardId == card.cardId }
        if var s = summary, s.due > 0 { s.due -= 1; summary = s }
        save()
        Task { await flush() }
    }

    /// Gửi tối đa 100 kết quả mỗi lần; chỉ bỏ khỏi hàng đợi những kết quả Chirp trả ok=true.
    private func flush() async {
        while !queue.isEmpty {
            let batch = Array(queue.prefix(100))
            struct Reply: Decodable { struct R: Decodable { let cardId: Int; let ok: Bool }; let results: [R] }
            guard let data = try? await send("POST", "/api/roost/review", json: ["results": batch.map(Self.json)]),
                  let reply = try? JSONDecoder().decode(Reply.self, from: data) else { return }
            let ok = Set(reply.results.filter(\.ok).map(\.cardId))
            let sent = batch.filter { ok.contains($0.cardId) }
            guard !sent.isEmpty else { return }   // không kết quả nào được nhận: đợi lần sau
            queue.removeAll { r in sent.contains(r) }
            save()
        }
    }

    private static func json(_ r: ChirpResult) -> [String: Any] {
        var d: [String: Any] = ["cardId": r.cardId, "remembered": r.remembered, "reviewedAt": r.reviewedAt]
        if let s = r.seconds { d["seconds"] = s }
        return d
    }

    // MARK: Lưu trên máy

    private struct Offline: Codable { var summary: ChirpSummary?; var cards: [ChirpCard]; var queue: [ChirpResult] }

    private static let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Roost/chirp.json")

    private func load() {
        guard let data = try? Data(contentsOf: Self.file),
              let o = try? JSONDecoder().decode(Offline.self, from: data) else { return }
        summary = o.summary
        cards = o.cards
        queue = o.queue
    }

    private func save() {
        let o = Offline(summary: summary, cards: cards, queue: queue)
        guard let data = try? JSONEncoder().encode(o) else { return }
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
    }

    // MARK: Gọi API

    struct ChirpError: Error { let message: String }

    private static func message(_ error: Error) -> String {
        (error as? ChirpError)?.message
            ?? L("Không kết nối được tới Chirp, kiểm tra địa chỉ và mạng.", "Couldn't reach Chirp, check the address and network.")
    }

    /// Gọi API Chirp với `Authorization: Bearer <token>`, trả về dữ liệu phản hồi.
    func send(_ method: String, _ path: String, json: Any? = nil) async throws -> Data {
        if tokenCache == nil { tokenCache = Keychain.read(Self.tokenService) ?? "" }
        guard let token = tokenCache, !token.isEmpty else {
            throw ChirpError(message: L("Chưa có token.", "No token yet."))
        }
        guard let url = Self.endpoint(baseURL, path) else {
            throw ChirpError(message: L("Địa chỉ phải bắt đầu bằng https://", "The address must start with https://"))
        }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let json {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: json)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 {
            throw ChirpError(message: L("Token không đúng hoặc đã bị thu hồi.", "The token is wrong or was revoked."))
        }
        guard (200..<300).contains(code) else {
            throw ChirpError(message: L("Chirp trả về lỗi \(code).", "Chirp returned error \(code)."))
        }
        return data
    }

    /// Chỉ https (http chỉ cho máy mình) để token không đi qua mạng dạng chữ thường.
    nonisolated static func endpoint(_ base: String, _ path: String) -> URL? {
        var b = base.trimmingCharacters(in: .whitespacesAndNewlines)
        while b.hasSuffix("/") { b.removeLast() }
        guard let url = URL(string: b + path), let host = url.host, !host.isEmpty else { return nil }
        let local = host == "localhost" || host == "127.0.0.1"
        return url.scheme == "https" || (url.scheme == "http" && local) ? url : nil
    }

    static func streakText(_ n: Int) -> String {
        switch n {
        case ..<1: return L("Bắt đầu chuỗi ngày", "Start your streak")
        case 1: return L("Ngày đầu tiên", "Day one")
        default: return L("\(n) ngày liền", "\(n)-day streak")
        }
    }

    func toggle() {
        withAnimation(.easeOut(duration: 0.2)) {
            panelOpen.toggle()
            if panelOpen { VietQRStore.shared.panelOpen = false; RaiAssistant.shared.close() }
        }
        if panelOpen { Task { await sync() } }
    }
}

// MARK: - Notch

/// Màn ôn thẻ trong notch: từ, phiên âm, câu ví dụ; bấm thẻ (hoặc Xem nghĩa) để lật rồi chọn Quên / Nhớ.
struct ChirpReviewPanel: View {
    @ObservedObject var chirp = ChirpClient.shared
    private var flipped = State(initialValue: false)
    private var shownAt = State(initialValue: Date())
    /// Số thẻ đã trả lời từ lúc mở màn này (cho thanh tiến độ).
    private var done = State(initialValue: 0)
    /// Rái phản ứng ngắn sau mỗi lần trả lời: .yay (Nhớ) hoặc .oops (Quên).
    private var reaction = State<RaiPose?>(initialValue: nil)

    private static let forgot = Color(red: 1, green: 0.45, blue: 0.4)
    private static let remembered = Color(red: 0.35, green: 0.85, blue: 0.5)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if !chirp.hasToken {
                empty(L("Chưa kết nối Chirp.", "Chirp isn't connected."), pose: .sleep, setup: true)
            } else if let card = chirp.cards.first {
                cardView(card)
            } else {
                empty(chirp.queue.isEmpty ? L("Hết thẻ cần ôn. Giỏi lắm!", "No cards due. Nice work!")
                      : L("Hết thẻ. \(chirp.queue.count) kết quả sẽ gửi khi có mạng.",
                          "All done. \(chirp.queue.count) results will be sent when you're online."),
                      pose: .yay, setup: false)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: chirp.cards.first?.cardId) { _, _ in
            flipped.wrappedValue = false
            shownAt.wrappedValue = Date()
        }
    }

    private var header: some View {
        HStack(spacing: 7) {
            ChirpMark(dot: ChirpMark.yellow).frame(width: 15, height: 11).foregroundStyle(.white)
            Text(L("Ôn từ", "Review")).font(.ui(12, weight: .semibold)).foregroundStyle(.white)
            if chirp.hasToken, !chirp.cards.isEmpty {
                progress.frame(width: 70)
                Text(L("còn \(chirp.cards.count)", "\(chirp.cards.count) left"))
                    .font(.ui(10.5).monospacedDigit()).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            if let s = chirp.summary, s.streak > 0 {
                Label(ChirpClient.streakText(s.streak), systemImage: "flame.fill")
                    .font(.ui(10.5, weight: .medium)).foregroundStyle(.orange.opacity(0.9))
            }
        }
    }

    private var progress: some View {
        let total = max(1, done.wrappedValue + chirp.cards.count)
        let f = CGFloat(done.wrappedValue) / CGFloat(total)
        return Capsule().fill(.white.opacity(0.12)).frame(height: 4)
            .overlay(alignment: .leading) {
                GeometryReader { g in
                    Capsule().fill(ChirpMark.yellow).frame(width: max(4, g.size.width * f))
                }
            }
            .animation(.easeOut(duration: 0.25), value: done.wrappedValue)
    }

    private func cardView(_ card: ChirpCard) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RaiView(pose: reaction.wrappedValue ?? (flipped.wrappedValue ? .card : .think), size: 46, word: card.lemma)
                .padding(.top, 4)
            VStack(spacing: 8) {
                face(card)
                actions(card)
            }
        }
    }

    /// Mặt thẻ: từ + phiên âm, câu ví dụ; lật ra thì thêm nghĩa dưới đường kẻ.
    private func face(_ card: ChirpCard) -> some View {
        Button(action: flip) {
            VStack(spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(card.lemma).font(.ui(20, weight: .bold)).foregroundStyle(.white)
                    if let ipa = card.ipa, !ipa.isEmpty {
                        Text(ipa).font(.ui(11.5)).foregroundStyle(.white.opacity(0.55))
                    }
                }
                if let s = card.sentence, !s.isEmpty {
                    Text(s).font(.ui(11).italic()).foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center).lineLimit(2)
                }
                if flipped.wrappedValue {
                    Rectangle().fill(.white.opacity(0.1)).frame(height: 1).padding(.horizontal, 24)
                    Text(card.meaningVi).font(.ui(13.5, weight: .semibold)).foregroundStyle(ChirpMark.yellow)
                        .multilineTextAlignment(.center)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10).padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.08)))
            .overlay(alignment: .topTrailing) { tags(card).padding(7) }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func tags(_ card: ChirpCard) -> some View {
        HStack(spacing: 4) {
            if card.hard == true { tag(L("Khó", "Hard"), Self.forgot) }
            if let st = card.stageLabel, !st.isEmpty { tag(st, .white) }
        }
    }

    private func tag(_ text: String, _ color: Color) -> some View {
        Text(text).font(.ui(9, weight: .semibold)).foregroundStyle(color.opacity(0.8))
            .padding(.horizontal, 5).padding(.vertical, 1.5)
            .background(Capsule().fill(color.opacity(0.12)))
    }

    /// Hàng nút cao cố định: Xem nghĩa, lật xong thì Quên / Nhớ (thẻ không nhảy).
    @ViewBuilder private func actions(_ card: ChirpCard) -> some View {
        HStack(spacing: 8) {
            if flipped.wrappedValue {
                choice(L("Quên", "Forgot"), "arrow.counterclockwise", Self.forgot) { answer(card, false) }
                choice(L("Nhớ", "Remembered"), "checkmark", Self.remembered) { answer(card, true) }
            } else {
                choice(L("Xem nghĩa", "Show meaning"), "eye", .white, action: flip)
            }
        }
        .frame(height: 26)
    }

    private func flip() { withAnimation(.easeOut(duration: 0.18)) { flipped.wrappedValue.toggle() } }

    private func answer(_ card: ChirpCard, _ remembered: Bool) {
        let seconds = Int(Date().timeIntervalSince(shownAt.wrappedValue))
        let pose: RaiPose = remembered ? .yay : .oops
        reaction.wrappedValue = pose
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [reaction] in
            if reaction.wrappedValue == pose { reaction.wrappedValue = nil }
        }
        done.wrappedValue += 1
        withAnimation(.easeOut(duration: 0.18)) { chirp.answer(card, remembered: remembered, seconds: seconds) }
    }

    private func choice(_ title: String, _ symbol: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.ui(11.5, weight: .semibold)).foregroundStyle(color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Capsule().fill(color.opacity(0.14)))
                .overlay(Capsule().strokeBorder(color.opacity(0.25)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func empty(_ text: String, pose: RaiPose, setup: Bool) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                RaiView(pose: pose, size: 44)
                Text(text).font(.ui(12)).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.leading)
            }
            if setup {
                Button { SettingsWindowController.shared.show(pane: "chirp") } label: {
                    Text(L("Kết nối Chirp", "Connect Chirp")).font(.ui(11, weight: .bold)).foregroundStyle(.black)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Capsule().fill(.white))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity).padding(.top, 14)
    }
}

/// Cánh notch: số thẻ đến hạn + chuỗi ngày.
struct ChirpWing: View {
    @ObservedObject var chirp = ChirpClient.shared

    var body: some View {
        if let s = chirp.summary {
            ChirpWingContent(due: s.due, streak: s.streak)
                .help(L("Chirp: \(s.due) thẻ đến hạn, \(ChirpClient.streakText(s.streak).lowercased())",
                        "Chirp: \(s.due) cards due, \(ChirpClient.streakText(s.streak).lowercased())"))
        }
    }
}

/// Phần vẽ của cánh (dùng chung với ô xem trước trong Cài đặt): logo + số thẻ, lửa + chuỗi ngày.
struct ChirpWingContent: View {
    let due: Int
    let streak: Int

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 3) {
                ChirpMark(dot: due > 0 ? ChirpMark.yellow : nil).frame(width: 12, height: 9)
                Text("\(due)").font(.ui(11, weight: .semibold).monospacedDigit())
            }
            .foregroundStyle(.white.opacity(due > 0 ? 0.95 : 0.6))
            if streak > 0 {
                HStack(spacing: 2) {
                    Image(systemName: "flame.fill").font(.system(size: 8.5, weight: .semibold))
                    Text("\(streak)").font(.ui(11, weight: .semibold).monospacedDigit())
                }
                .foregroundStyle(.orange)
            }
        }
    }
}

// MARK: - Cài đặt

/// Cài đặt › Chirp. Chưa kết nối: chỉ một ô dán token + nút Kết nối. Đã kết nối: trạng thái, đồng bộ, ngắt.
/// Sau đó là chỗ hiện trên notch (nút, cánh) và địa chỉ máy chủ ẩn trong mục Nâng cao.
struct ChirpPane: View {
    @ObservedObject var chirp = ChirpClient.shared
    @ObservedObject var layout = NotchLayoutStore.shared
    private var url = State(initialValue: ChirpClient.shared.baseURL)
    private var draft = State(initialValue: "")

    var body: some View {
        SPage {
            SSection(L("Tài khoản", "Account"),
                     note: L("Roost lấy thẻ đến hạn mỗi 30 phút và lưu sẵn trên máy, mất mạng vẫn ôn được; kết quả Nhớ/Quên gửi về khi có mạng. Token nằm trong Keychain, chỉ gửi tới máy chủ Chirp.",
                             "Roost fetches due cards every 30 minutes and keeps them on this Mac, so you can review offline; Remembered/Forgot results are sent when you're back online. The token stays in the Keychain and only goes to the Chirp server.")) {
                if chirp.hasToken { connected } else { connectForm }
            }
            if chirp.hasToken {
                SSection(L("Trên notch", "On the notch"),
                         note: L("Có thể kéo nút sang chỗ khác ở Giao diện › Bố cục notch, đổi bên ở Giao diện › Hai bên notch khi thu gọn.",
                                 "Move the button in Appearance › Notch layout, and pick the side in Appearance › Beside the closed notch.")) {
                    SToggleRow(icon: "rectangle.on.rectangle.angled", title: L("Nút Ôn từ", "Review button"),
                               detail: L("Bấm để ôn thẻ ngay trong notch đang mở.", "Opens card review inside the open notch."),
                               divider: false, isOn: buttonOn)
                    SWingToggleRow(item: .chirp, icon: "number", title: L("Số thẻ khi notch thu gọn", "Card count on the closed notch"),
                                   detail: L("Số thẻ đến hạn và chuỗi ngày, ở cạnh phải notch.", "Cards due and your streak, right of the notch."))
                }
            }
            SSection(nil) {
                SBlock(divider: false) {
                    DisclosureGroup(L("Nâng cao", "Advanced")) { advanced.padding(.top, 8) }
                        .font(.system(size: 12.5))
                        .tint(SUI.accent)
                }
            }
        }
    }

    // MARK: Chưa kết nối

    private var connectForm: some View {
        Group {
            SRow("key", L("Dán token", "Paste token"),
                 detail: L("Lấy ở Chirp › Cài đặt › Kết nối Roost, dạng chirp_…", "Get it in Chirp › Settings › Connect Roost, it looks like chirp_…"),
                 divider: false) {
                HStack(spacing: 8) {
                    STextField("chirp_…", text: draft.projectedValue, secure: true, width: 200)
                        .onSubmit(connect)
                    Button(L("Kết nối", "Connect"), action: connect)
                        .buttonStyle(SButtonStyle(.primary))
                        .disabled(trimmed.isEmpty || chirp.status == .checking)
                }
            }
            SRow("safari", L("Chưa có token?", "No token yet?"), detail: footnote) {
                Button(L("Mở Chirp", "Open Chirp")) { if let u = chirp.settingsPage { NSWorkspace.shared.open(u) } }
                    .buttonStyle(SButtonStyle(.secondary))
                    .disabled(chirp.settingsPage == nil)
            }
        }
    }

    private var trimmed: String { draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Lỗi lần kết nối vừa rồi, hoặc lời nhắc cách lấy token.
    private var footnote: String {
        switch chirp.status {
        case .checking: return L("Đang kết nối…", "Connecting…")
        case .failed(let m): return m
        default: return L("Đăng nhập Chirp trên web, bấm Tạo token rồi chép về đây.", "Sign in to Chirp on the web, press Create token and copy it here.")
        }
    }

    private func connect() {
        guard !trimmed.isEmpty, chirp.status != .checking else { return }
        let v = trimmed
        Task {
            await chirp.connect(v)
            if chirp.hasToken { draft.wrappedValue = "" }
        }
    }

    // MARK: Đã kết nối

    private var connected: some View {
        SRow(statusIcon, statusTitle, detail: statusDetail, divider: false) {
            HStack(spacing: 8) {
                Button(L("Ngắt kết nối", "Disconnect"), role: .destructive) { chirp.disconnect() }
                    .buttonStyle(SButtonStyle(.secondary))
                Button(L("Đồng bộ ngay", "Sync now")) { Task { await chirp.checkConnection() } }
                    .buttonStyle(SButtonStyle(.primary))
                    .disabled(chirp.status == .checking)
            }
        }
    }

    private var statusIcon: String {
        switch chirp.status {
        case .failed: return "exclamationmark.triangle"
        case .checking: return "arrow.triangle.2.circlepath"
        default: return "checkmark.circle"
        }
    }

    private var statusTitle: String {
        switch chirp.status {
        case .failed: return L("Chưa đồng bộ được", "Couldn't sync")
        case .checking: return L("Đang đồng bộ…", "Syncing…")
        default: return L("Đã kết nối", "Connected")
        }
    }

    private var statusDetail: String {
        if case .failed(let m) = chirp.status { return m }
        var parts: [String] = []
        if let s = chirp.summary {
            parts.append(L("\(s.due) thẻ đến hạn, \(ChirpClient.streakText(s.streak).lowercased())",
                           "\(s.due) cards due, \(ChirpClient.streakText(s.streak).lowercased())"))
        }
        if !chirp.queue.isEmpty {
            parts.append(L("\(chirp.queue.count) kết quả chờ gửi", "\(chirp.queue.count) results waiting to send"))
        }
        if let t = chirp.lastSync {
            parts.append(L("đồng bộ lúc ", "synced at ") + t.formatted(date: .omitted, time: .shortened))
        }
        guard !parts.isEmpty else { return L("Chưa đồng bộ lần nào.", "Not synced yet.") }
        let text = parts.joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst() + "."
    }

    // MARK: Trên notch

    private var buttonOn: Binding<Bool> {
        Binding(get: { layout.layout.slot(of: .chirp) != .unused },
                set: { layout.move(.chirp, to: $0 ? .toolbar : .unused) })
    }

    // MARK: Nâng cao

    private var advanced: some View {
        HStack(spacing: 10) {
            Text(L("Máy chủ Chirp", "Chirp server")).font(.system(size: 12.5))
            Spacer()
            STextField(ChirpClient.defaultURL, text: url.projectedValue, width: 260)
                .onSubmit { chirp.baseURL = url.wrappedValue }
                .onChange(of: url.wrappedValue) { _, v in chirp.baseURL = v }
            if url.wrappedValue != ChirpClient.defaultURL {
                Button(L("Mặc định", "Default")) { url.wrappedValue = ChirpClient.defaultURL }
                    .buttonStyle(SButtonStyle(.link))
            }
        }
    }
}
