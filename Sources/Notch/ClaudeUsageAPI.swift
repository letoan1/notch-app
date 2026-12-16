import AppKit
import Foundation
import Security
import SwiftUI

// Mức dùng Claude hỏi thẳng API (người dùng tự bật). Đọc access token Claude Code lưu trong Keychain,
// chỉ gửi tới api.anthropic.com. Không đụng refresh token, không ghi Keychain, không lưu hay in token.

private enum UsageFetch: Sendable {
    case success(five: ClaudeUsage.Limit?, seven: ClaudeUsage.Limit?, scoped: [ClaudeUsage.Scoped], account: ClaudeUsage.Account?)
    case needsLogin
    case denied
    case failed(String)
}

@MainActor
final class ClaudeUsageAPI: ObservableObject {
    static let shared = ClaudeUsageAPI()

    enum Status: Equatable { case off, idle, loading, ok, needsLogin, denied, failed(String) }

    @Published var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: Self.key)
            if enabled { status = .idle; interval = Self.base; kick(force: true) } else { stop(); status = .off; panelOpen = false }
        }
    }
    @Published private(set) var status: Status
    /// Bảng mức dùng đang mở dưới chip trên notch.
    @Published var panelOpen = false

    private static let key = "claude.usageAPI"
    private static let base: TimeInterval = 300
    private var demand = 0
    private var timer: Timer?
    private var interval = base
    private var inFlight = false
    private var lastFetch: Date?

    private init() {
        let on = UserDefaults.standard.bool(forKey: Self.key)
        enabled = on
        status = on ? .idle : .off
    }

    /// Có chỗ đang hiện mức dùng (chip, cánh notch, Cài đặt): chỉ hỏi API khi demand > 0.
    func retain() {
        demand += 1
        if demand == 1 { kick(force: false) }
    }

    func release() {
        demand = max(0, demand - 1)
        if demand == 0 { timer?.invalidate(); timer = nil }
    }

    func refreshNow() { kick(force: true) }

    private func kick(force: Bool) {
        guard enabled, demand > 0 || force else { return }
        let age = Date().timeIntervalSince(lastFetch ?? .distantPast)
        if force || age > Self.base { fetch() } else { scheduleNext(after: Self.base - age) }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func scheduleNext(after delay: TimeInterval? = nil) {
        timer?.invalidate()
        timer = nil
        guard enabled, demand > 0 else { return }
        let t = Timer(timeInterval: max(delay ?? interval, 30), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.fetch() }
        }
        t.tolerance = 30
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func fetch() {
        guard enabled, !inFlight else { return }
        inFlight = true
        if status != .ok { status = .loading }
        DispatchQueue.global(qos: .utility).async {
            Self.load { result in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.finish(result) }
                }
            }
        }
    }

    private func finish(_ result: UsageFetch) {
        inFlight = false
        lastFetch = Date()
        guard enabled else { return }
        switch result {
        case let .success(five, seven, scoped, account):
            ClaudeUsage.shared.apply(account: account)
            ClaudeUsage.shared.ingestAPI(fiveHour: five, sevenDay: seven, scoped: scoped)
            status = .ok
            interval = Self.base
        case .needsLogin:
            status = .needsLogin
            interval = 600
        case .denied:
            // Người dùng từ chối Keychain: không hỏi lại tự động, chờ bấm "Thử lại".
            status = .denied
            stop()
            return
        case let .failed(msg):
            status = .failed(msg)
            interval = min(interval * 2, 1800)
        }
        scheduleNext()
    }

    var statusText: String? {
        switch status {
        case .off, .idle, .ok: return nil
        case .loading: return L("Đang lấy số liệu…", "Fetching…")
        case .needsLogin: return L("Mở Claude Code để làm mới đăng nhập", "Open Claude Code to refresh the sign-in")
        case .denied: return L("Roost chưa được đọc Keychain. Bấm Thử lại rồi chọn Always Allow.", "Roost can't read the Keychain yet. Click Retry, then choose Always Allow.")
        case let .failed(msg): return msg
        }
    }

    // MARK: - Keychain + HTTP (chạy ngoài main thread)

    // Token giữ trong bộ nhớ tới khi hết hạn: không đọc Keychain mỗi lần lấy số liệu (mỗi lần đọc có thể hiện hộp thoại).
    nonisolated(unsafe) private static var cached: (token: String, exp: TimeInterval)?
    nonisolated private static let cacheLock = NSLock()

    private enum Read { case ok(Data), missing, denied }

    /// Đọc mục "Claude Code-credentials". Ưu tiên /usr/bin/security: Claude Code tạo mục này bằng chính công cụ đó nên
    /// nó nằm sẵn trong danh sách được phép, macOS không hỏi mật khẩu kể cả khi Roost vừa cập nhật (chữ ký ad-hoc đổi)
    /// hay Claude Code vừa ghi lại mục (danh sách "Always Allow" của Roost bị xoá). Lỗi lạ thì lùi về SecItem như cũ.
    nonisolated private static func readCredentials() -> Read {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-s", "Claude Code-credentials", "-w"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        if (try? p.run()) != nil {
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            switch p.terminationStatus {
            case 0 where !data.isEmpty: return .ok(data)
            case 44: return .missing  // errSecItemNotFound
            default: break
            }
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Claude Code-credentials",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let st = SecItemCopyMatching(query as CFDictionary, &item)
        if st == errSecUserCanceled || st == errSecAuthFailed || st == errSecInteractionNotAllowed { return .denied }
        guard st == errSecSuccess, let data = item as? Data else { return .missing }
        return .ok(data)
    }

    /// Token còn hạn ít nhất 60 giây: lấy từ bộ nhớ, hết thì đọc lại Keychain.
    nonisolated private static func token() -> (String?, denied: Bool) {
        let now = Date().timeIntervalSince1970
        cacheLock.lock()
        if let c = cached, c.exp > now + 60 { cacheLock.unlock(); return (c.token, false) }
        cached = nil
        cacheLock.unlock()
        switch readCredentials() {
        case .denied: return (nil, true)
        case .missing: return (nil, false)
        case let .ok(data):
            // security -w in ra chuỗi JSON kèm xuống dòng.
            guard let root = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [String: Any],
                  let oauth = root["claudeAiOauth"] as? [String: Any],
                  let t = oauth["accessToken"] as? String, !t.isEmpty else { return (nil, false) }
            let exp = ((oauth["expiresAt"] as? NSNumber)?.doubleValue ?? 0) / 1000
            guard exp == 0 || exp > now + 60 else { return (nil, false) }
            cacheLock.lock(); cached = (t, exp == 0 ? now + 3600 : exp); cacheLock.unlock()
            return (t, false)
        }
    }

    nonisolated private static func forgetToken() { cacheLock.lock(); cached = nil; cacheLock.unlock() }

    nonisolated(unsafe) private static var lastAccount: String?

    nonisolated private static func load(_ done: @escaping @Sendable (UsageFetch) -> Void) {
        // /login sang tài khoản khác: token trong bộ nhớ còn hạn nhưng là của tài khoản cũ, phải đọc lại Keychain.
        let account = ClaudeUsage.readAccount()
        cacheLock.lock()
        let switched = account != nil && lastAccount != nil && account?.uuid != lastAccount
        if account != nil { lastAccount = account?.uuid }
        if switched { cached = nil }
        cacheLock.unlock()
        let (tok, denied) = token()
        if denied { done(.denied); return }
        guard let token = tok else { done(.needsLogin); return }

        var req = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!, timeoutInterval: 15)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Roost", forHTTPHeaderField: "User-Agent")
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        let session = URLSession(configuration: config)
        session.dataTask(with: req) { body, response, error in
            defer { session.finishTasksAndInvalidate() }
            guard error == nil, let http = response as? HTTPURLResponse else {
                done(.failed(L("Không kết nối được", "Can't connect"))); return
            }
            switch http.statusCode {
            case 200: break
            case 401, 403:
                // Token trong bộ nhớ có thể đã bị Claude Code thay: lần sau đọc lại Keychain.
                forgetToken()
                done(.needsLogin); return
            case 429: done(.failed(L("Bị giới hạn tạm thời, thử lại sau", "Rate limited, will retry"))); return
            default: done(.failed(L("Lỗi máy chủ \(http.statusCode)", "Server error \(http.statusCode)"))); return
            }
            guard let body, let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
                done(.failed(L("Số liệu không đọc được", "Unreadable response"))); return
            }
            if case let .success(five, seven, scoped, _) = parse(json) {
                done(.success(five: five, seven: seven, scoped: scoped, account: account))
            } else {
                done(parse(json))
            }
        }.resume()
    }

    nonisolated private static func parse(_ json: [String: Any]) -> UsageFetch {
        func window(_ any: Any?) -> ClaudeUsage.Limit? {
            guard let d = any as? [String: Any],
                  let used = (d["utilization"] as? NSNumber)?.doubleValue,
                  let reset = date(d["resets_at"]) else { return nil }
            return ClaudeUsage.Limit(usedPercent: min(max(used, 0), 100), resetsAt: reset)
        }
        var scoped: [ClaudeUsage.Scoped] = []
        for l in json["limits"] as? [[String: Any]] ?? [] where l["kind"] as? String == "weekly_scoped" {
            guard let pct = (l["percent"] as? NSNumber)?.doubleValue, let reset = date(l["resets_at"]),
                  let scope = l["scope"] as? [String: Any], let model = scope["model"] as? [String: Any],
                  let name = model["display_name"] as? String else { continue }
            scoped.append(.init(name: name, limit: .init(usedPercent: min(max(pct, 0), 100), resetsAt: reset)))
        }
        let five = window(json["five_hour"]), seven = window(json["seven_day"])
        guard five != nil || seven != nil else { return .failed(L("Không có số liệu mức dùng", "No usage data")) }
        return .success(five: five, seven: seven, scoped: scoped, account: nil)
    }

    /// "2026-11-15T11:09:59.645831+00:00": bỏ phần lẻ của giây rồi đọc ISO 8601.
    nonisolated private static func date(_ any: Any?) -> Date? {
        guard let s = any as? String else { return nil }
        let trimmed = s.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        return ISO8601DateFormatter().date(from: trimmed)
    }
}

// MARK: - Notch: chip trên hàng tab + bảng mức dùng

/// Màu theo giao diện cho chip và bảng.
private struct UsageStyleSet {
    let bg: Color, border: Color, text: Color, secondary: Color, track: Color, radius: CGFloat

    static var current: UsageStyleSet { style(embedded: false) }

    /// embedded: bảng nằm thẳng trên thân notch tối (tab AI), không có nền giấy riêng.
    static func style(embedded: Bool) -> UsageStyleSet {
        switch Theme.current {
        case .cassette where embedded:
            return .init(bg: .clear, border: CassettePalette.line, text: CassettePalette.label,
                         secondary: CassettePalette.line, track: CassettePalette.label.opacity(0.15), radius: 6)
        case .pixel:
            return .init(bg: Color(red: 0.08, green: 0.06, blue: 0.16), border: PixelPalette.border, text: .white,
                         secondary: PixelPalette.border.opacity(0.65), track: PixelPalette.dim.opacity(0.6), radius: 0)
        case .cassette:
            return .init(bg: CassettePalette.label, border: CassettePalette.line, text: CassettePalette.ink,
                         secondary: CassettePalette.faded, track: CassettePalette.ink.opacity(0.15), radius: 6)
        case .vangogh:
            return .init(bg: VG.night, border: VG.yellow.opacity(0.85), text: VG.cream,
                         secondary: VG.muted, track: VG.cream.opacity(0.18), radius: 12)
        case .f1:
            return .init(bg: Racing.graphite, border: Racing.accent, text: .white,
                         secondary: Racing.silver, track: Racing.silver.opacity(0.22), radius: 4)
        case .standard, .beret:
            return .init(bg: Color(white: 0.1), border: .white.opacity(0.12), text: .white,
                         secondary: .white.opacity(0.55), track: .white.opacity(0.15), radius: 12)
        }
    }
}

/// Chỉ dựng bảng khi đang mở (để retain/release đúng lúc).
struct ClaudeUsagePanelHost: View {
    @ObservedObject var api = ClaudeUsageAPI.shared

    var body: some View {
        if api.panelOpen {
            ClaudeUsagePanel()
                .padding(.bottom, 8)
                .frame(maxHeight: .infinity, alignment: .top)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)))
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Bảng mức dùng thả xuống dưới hàng tab: Claude và Codex đặt cạnh nhau, ba tab Hạn mức / Token / Chi phí.
struct ClaudeUsagePanel: View {
    enum Tab: String, CaseIterable { case quota, tokens, cost
        var title: String {
            switch self {
            case .quota: return L("Hạn mức", "Quota")
            case .tokens: return "Tokens"
            case .cost: return L("Chi phí", "Cost")
            }
        }
    }

    @ObservedObject var api = ClaudeUsageAPI.shared
    @ObservedObject var usage = ClaudeUsage.shared
    @ObservedObject var extras = ClaudeExtras.shared
    @ObservedObject var codex = CodexUsage.shared
    @ObservedObject var stats = AITokenStats.shared
    @StateObject private var tabBox = TabBox()
    /// true: nằm trong tab Mức dùng AI (rộng hết notch, không viền nổi); false: bảng nhỏ thả xuống từ chip.
    var embedded = false

    private var showCodex: Bool { CodexUsage.installed }

    var body: some View {
        let s = UsageStyleSet.style(embedded: embedded)
        TimelineView(.everyMinute) { ctx in
            VStack(spacing: Theme.isF1 ? 6 : embedded ? 12 : 8) {
                if Theme.isF1 && tabBox.tab == .quota {
                    let claude = RacingQuota(brand: .claude, short: usage.fiveHour, week: usage.sevenDay)
                    let codexQuota = showCodex ? RacingQuota(brand: .codex, short: codex.fiveHour, week: codex.weekly) : nil
                    let resets = (claude.deadlines + (codexQuota?.deadlines ?? [])).sorted()
                    // Codex chỉ ghi lại hạn mức sau lượt trả lời. Cập nhật ngay khi qua mốc.
                    TimelineView(.explicit([ctx.date] + resets.filter { $0 > ctx.date })) { tick in
                        tower(now: max(ctx.date, tick.date), claude: claude, codexQuota: codexQuota)
                    }
                } else {
                    // Notch thấp: bỏ hạn mức riêng từng model trước để bảng không bị đáy notch cắt mất.
                    ViewThatFits(in: .vertical) {
                        columns(s, now: ctx.date, scoped: true, tall: true)
                        columns(s, now: ctx.date, scoped: false, tall: true)
                        columns(s, now: ctx.date, scoped: false, tall: false)
                    }
                }
                footer(s)
            }
        }
        .padding(embedded ? EdgeInsets(top: 4, leading: 22, bottom: 6, trailing: 22) : EdgeInsets(top: 10, leading: 12, bottom: 8, trailing: 12))
        .frame(width: embedded ? nil : (showCodex || Theme.isF1 ? 460 : 250))
        // Trong tab: khối nội dung nằm giữa theo chiều dọc, không để một khoảng trống lớn phía trên hàng tab.
        .frame(maxWidth: embedded ? .infinity : nil, maxHeight: embedded ? .infinity : nil, alignment: .center)
        .background { if !embedded { RoundedRectangle(cornerRadius: s.radius).fill(s.bg) } }
        .overlay { if !embedded { RoundedRectangle(cornerRadius: s.radius).stroke(s.border, lineWidth: Theme.isPixel ? 2 : 1) } }
        .shadow(color: .black.opacity(embedded ? 0 : 0.35), radius: 10, y: 4)
        .onAppear { api.retain(); codex.retain(); if tabBox.tab != .quota { stats.refresh() } }
        .onDisappear { api.release(); codex.release() }
    }

    private var towerHovered = State(initialValue: false)

    private func tower(now: Date, claude: RacingQuota, codexQuota: RacingQuota?) -> some View {
        let status = api.status == .loading ? L("Đang lấy…", "Loading…") :
            api.statusText ?? usage.updatedAt.map { Self.age($0, now: now) } ?? L("Chưa có dữ liệu", "No data")
        let quotas = [claude, codexQuota].compactMap { $0 }
        let board = RaceStrategy.standings(quotas, now: now)
        let ranked = RaceOptions.active.strategy && board.count == 2 && board.first?.1 != board.last?.1
        let rows = ranked && board.first?.0 == "Codex" ? Array(quotas.reversed()) : quotas
        return VStack(spacing: 4) {
            RacingResetClock(quotas: quotas)
            ForEach(rows, id: \.name) { q in
                let position = q.name == rows.first?.name ? 1 : 2
                if q.brand == .claude {
                    RacingQuotaRow(quota: q, position: position, show: extras.usageShow,
                                   detail: status, now: now, refresh: api.enabled ? { api.refreshNow() } : nil)
                        .help(api.enabled ? (api.statusText ?? usage.account?.email ?? status) :
                            L("Bật tự lấy số liệu trong Cài đặt › Claude Code.", "Enable automatic fetching in Settings › Claude Code."))
                } else {
                    RacingQuotaRow(quota: q, position: position, show: extras.usageShow,
                                   detail: codex.updatedAt.map { Self.age($0, now: now) } ?? L("Chưa có dữ liệu", "No data"), now: now)
                        .help(codex.hasData ? (codex.plan ?? "Codex") : L("Gửi một tin nhắn trong Codex.", "Send one message in Codex."))
                }
            }
            HStack(spacing: 10) {
                Text(extras.usageShow.title).foregroundStyle(Racing.silver)
                if RaceOptions.active.strategy && towerHovered.wrappedValue {
                    RaceStrategyStrip(quotas:[claude,codexQuota].compactMap { $0 },now:now)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                ForEach(usage.scoped) { item in
                    let pct = ClaudeUsage.fraction(item.limit, show: extras.usageShow)
                    Text("\(item.name) \(Int((100 * pct).rounded()))%").foregroundStyle(ClaudeUsage.color(item.limit))
                }
            }.font(.ui(10)).lineLimit(1)
        }.fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
        .onHover { towerHovered.wrappedValue = $0 }
        .onDisappear { towerHovered.wrappedValue = false }
    }

    /// tall: ô dọc (vòng ở trên, chữ ở dưới, đủ chỗ cho chữ); false: ô ngang thấp hơn, dùng khi notch không đủ cao.
    @ViewBuilder private func columns(_ s: UsageStyleSet, now: Date, scoped: Bool, tall: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            claudeColumn(s, now: now, scoped: scoped, tall: tall).frame(maxWidth: .infinity, alignment: .topLeading)
            if showCodex {
                Rectangle().fill(s.track.opacity(0.6)).frame(width: 1).padding(.horizontal, embedded ? 22 : 14)
                codexColumn(s, now: now, tall: tall).frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Cột

    @ViewBuilder private func claudeColumn(_ s: UsageStyleSet, now: Date, scoped: Bool, tall: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header(s, brand: .claude, name: "Claude", badge: nil,
                   help: usage.account?.email ?? "") {
                Button { tabBox.tab == .quota ? api.refreshNow() : stats.refresh() } label: {
                    ageCapsule(s, loading: tabBox.tab == .quota ? api.status == .loading : stats.loading,
                               at: tabBox.tab == .quota ? usage.updatedAt : stats.updatedAt, now: now)
                }
                .buttonStyle(.plain)
                .help(api.status == .denied ? L("Thử lại", "Retry") : L("Làm mới", "Refresh"))
            }
            switch tabBox.tab {
            case .quota:
                HStack(spacing: 8) {
                    ring(usage.fiveHour, label: L("5 giờ", "5 hours"), s, now: now, tall: tall)
                    ring(usage.sevenDay, label: L("7 ngày", "7 days"), s, now: now, tall: tall)
                }
                if scoped, !usage.scoped.isEmpty {
                    VStack(spacing: 4) { ForEach(usage.scoped) { sc in scopedRow(sc, s) } }
                }
                if scoped, api.status != .loading, let msg = api.statusText { note(msg, s) }
                if scoped, !api.enabled {
                    note(L("Bật \"Tự lấy số liệu\" trong Cài đặt › Claude Code để số liệu luôn mới.", "Turn on \"Fetch automatically\" in Settings › Claude Code to keep these numbers fresh."), s)
                }
            case .tokens: tokenRows(stats.claude, s)
            case .cost: costRows(stats.claude, s)
            }
        }
    }

    @ViewBuilder private func codexColumn(_ s: UsageStyleSet, now: Date, tall: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header(s, brand: .codex, name: "Codex",
                   badge: codex.plan.map { $0.capitalized }, help: "") {
                ageCapsule(s, loading: tabBox.tab != .quota && stats.loading,
                           at: tabBox.tab == .quota ? codex.updatedAt : stats.updatedAt, now: now)
                    .help(L("Codex ghi số liệu sau mỗi lượt trả lời", "Codex writes these numbers after each turn"))
            }
            switch tabBox.tab {
            case .quota:
                if codex.hasData {
                    HStack(spacing: 8) {
                        // Gói không có hạn mức 5 giờ (vd. Plus): vẫn giữ ô 5 giờ cho thẳng lưới với Claude.
                        ring(codex.fiveHour, label: L("5 giờ", "5 hours"), s, now: now, tall: tall,
                             empty: codex.fiveHour == nil ? L("không có", "none") : nil)
                        ring(codex.weekly, label: L("7 ngày", "7 days"), s, now: now, tall: tall)
                    }
                } else {
                    note(L("Chưa có số liệu. Gửi một tin nhắn trong Codex.", "No data yet. Send one message in Codex."), s)
                }
            case .tokens: tokenRows(stats.codex, s)
            case .cost:
                costRows(stats.codex, s, missing: L("Chưa có bảng giá cho model của Codex.", "No price table for Codex models yet."))
            }
        }
    }

    // MARK: Phần nhỏ

    private func header<Trailing: View>(_ s: UsageStyleSet, brand: AIBrandIcon.Brand, name: String, badge: String?,
                                        help: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            AIBrandIcon(brand: brand, size: 14).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2.5 }
            Text(name).font(.ui(12, weight: .semibold)).foregroundStyle(s.text).help(help)
            if let badge, !badge.isEmpty {
                Text(badge).font(.ui(11)).foregroundStyle(s.secondary)
            }
            Spacer(minLength: 4)
            trailing()
        }
    }

    /// Tuổi số liệu, chữ nhỏ không nền; bấm (ở cột Claude) để làm mới.
    private func ageCapsule(_ s: UsageStyleSet, loading: Bool, at: Date?, now: Date) -> some View {
        Group {
            if loading { Text(L("đang lấy…", "loading…")) }
            else if let at { Text(Self.age(at, now: now)) }
        }
        .font(.ui(11).monospacedDigit())
        .foregroundStyle(s.secondary)
    }

    /// Ô hạn mức: vòng có màu theo mức dùng (xanh, vàng, đỏ) với % ở giữa, tên và thời gian còn lại cùng một cỡ chữ.
    /// tall: chữ nằm dưới vòng, canh giữa ô, đủ rộng để không bị cắt.
    private func ring(_ l: ClaudeUsage.Limit?, label: String, _ s: UsageStyleSet, now: Date, tall: Bool,
                      empty: String? = nil) -> some View {
        let frac = l.map { ClaudeUsage.fraction($0, show: extras.usageShow) } ?? 0
        let fill: Color = l.map { ClaudeUsage.color($0) } ?? .clear
        let pct: String = l == nil ? "--" : "\(Int((frac * 100).rounded()))%"
        let sub: String = l.map { Self.until($0.resetsAt, now: now) } ?? (empty ?? "--")
        let size: CGFloat = tall ? 46 : 36
        let dial = ZStack {
            if Theme.isF1 {
                RoundedRectangle(cornerRadius: 4).fill(Racing.graphite)
                    .overlay(alignment: .bottom) {
                        RacingMeter(value: frac, count: 8, tint: fill).frame(height: 4).padding(3)
                    }
            } else {
                // Nền vòng: màu trung tính của giao diện + chút màu mức dùng, đủ sáng để thấy vòng đầy là bao nhiêu.
                Circle().stroke(s.track, lineWidth: 3)
                if empty == nil { Circle().stroke(fill.opacity(0.22), lineWidth: 3) }
                if l != nil {
                    Circle().trim(from: 0, to: max(0.005, frac))
                        .stroke(fill, style: StrokeStyle(lineWidth: 3, lineCap: Theme.isPixel ? .butt : .round))
                        .rotationEffect(.degrees(-90))
                }
            }
            Text(pct).font(.ui(tall ? 12 : 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(l == nil ? s.secondary : s.text)
                .minimumScaleFactor(0.7).lineLimit(1).padding(.horizontal, 4)
        }
        .frame(width: size, height: size)
        let name = Text(label).font(.ui(11.5, weight: .medium)).foregroundStyle(l == nil ? s.secondary : s.text).lineLimit(1)
        let detail = Text(tall ? sub : sub.replacingOccurrences(of: "còn ", with: "")).font(.ui(11).monospacedDigit()).foregroundStyle(s.secondary).lineLimit(1).minimumScaleFactor(0.75)
        return Group {
            if tall {
                VStack(spacing: 6) {
                    dial
                    VStack(spacing: 1) { name; detail }
                }
                .frame(maxWidth: .infinity)
            } else {
                HStack(spacing: 8) {
                    dial
                    VStack(alignment: .leading, spacing: 2) { name; detail }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .help(l.map { ClaudeUsage.resetText($0.resetsAt, now: now) } ?? "")
    }

    private func scopedRow(_ sc: ClaudeUsage.Scoped, _ s: UsageStyleSet) -> some View {
        let pct = Int((ClaudeUsage.fraction(sc.limit, show: extras.usageShow) * 100).rounded())
        return HStack(spacing: 6) {
            Text(L("Tuần, riêng \(sc.name)", "Weekly, \(sc.name) only")).font(.ui(11)).foregroundStyle(s.secondary).lineLimit(1)
            Spacer(minLength: 6)
            Text("\(pct)%").font(.ui(11, weight: .medium).monospacedDigit())
                .foregroundStyle(ClaudeUsage.color(sc.limit))
        }
    }

    private func note(_ text: String, _ s: UsageStyleSet) -> some View {
        Text(text).font(.ui(11)).foregroundStyle(s.secondary).multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statRow(_ title: String, value: String, detail: String?, _ s: UsageStyleSet) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.ui(11.5, weight: .medium)).foregroundStyle(s.text)
                Spacer(minLength: 4)
                Text(value).font(.ui(13, weight: .semibold).monospacedDigit()).foregroundStyle(s.text)
            }
            if let detail {
                Text(detail).font(.ui(11).monospacedDigit()).foregroundStyle(s.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }

    @ViewBuilder private func tokenRows(_ sum: AITokenStats.Summary, _ s: UsageStyleSet) -> some View {
        if sum.week.total == 0 {
            note(stats.loading ? L("Đang đọc file phiên…", "Reading session files…") : L("Chưa dùng trong 7 ngày qua.", "Not used in the last 7 days."), s)
        } else {
            statRow(L("Hôm nay", "Today"), value: Self.compact(sum.today.total), detail: Self.split(sum.today), s)
            statRow(L("7 ngày", "7 days"), value: Self.compact(sum.week.total), detail: Self.split(sum.week), s)
        }
    }

    @ViewBuilder private func costRows(_ sum: AITokenStats.Summary, _ s: UsageStyleSet, missing: String? = nil) -> some View {
        if let today = sum.costToday, let week = sum.costWeek {
            statRow(L("Hôm nay", "Today"), value: Self.money(today), detail: nil, s)
            statRow(L("7 ngày", "7 days"), value: Self.money(week), detail: nil, s)
            note(sum.partialCost ? L("Ước tính theo giá API, bỏ qua model chưa biết giá.", "API-price estimate, skipping models without a known price.")
                                 : L("Ước tính theo giá API, gói thuê bao không bị tính số này.", "API-price estimate; a subscription isn't billed this."), s)
        } else if stats.loading {
            note(L("Đang đọc file phiên…", "Reading session files…"), s)
        } else {
            note(sum.week.total == 0 ? L("Chưa dùng trong 7 ngày qua.", "Not used in the last 7 days.") : (missing ?? "--"), s)
        }
    }

    /// Ba tab chữ, tab đang chọn sáng hơn và có gạch nhỏ bên dưới.
    private func footer(_ s: UsageStyleSet) -> some View {
        HStack(spacing: 18) {
            ForEach(Tab.allCases, id: \.self) { t in
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { tabBox.tab = t }
                    if t != .quota { stats.refresh() }
                } label: {
                    VStack(spacing: 3) {
                        Text(t.title).font(.ui(11, weight: .medium))
                            .foregroundStyle(tabBox.tab == t ? s.text : s.secondary)
                        Capsule().fill(tabBox.tab == t ? s.text.opacity(0.7) : .clear).frame(width: 12, height: 1.5)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Định dạng

    /// 1234 → "1,2K", 3_400_000 → "3,4M".
    static func compact(_ n: Int) -> String {
        let d = Double(n)
        let f: (Double, String) -> String = { v, u in
            let t = v >= 100 ? String(format: "%.0f", v) : String(format: "%.1f", v)
            return (Lang.isVietnamese ? t.replacingOccurrences(of: ".", with: ",") : t) + u
        }
        if d >= 1_000_000_000 { return f(d / 1_000_000_000, "B") }
        if d >= 1_000_000 { return f(d / 1_000_000, "M") }
        if d >= 1_000 { return f(d / 1_000, "K") }
        return "\(n)"
    }

    static func split(_ t: AITokenStats.Tokens) -> String {
        L("vào \(compact(t.input)), ra \(compact(t.output)), cache \(compact(t.cacheRead + t.cacheWrite))",
          "in \(compact(t.input)), out \(compact(t.output)), cache \(compact(t.cacheRead + t.cacheWrite))")
    }

    static func money(_ v: Double) -> String { v >= 100 ? String(format: "$%.0f", v) : String(format: "$%.2f", v) }

    /// "1 giờ 46 phút" / "2 ngày 8 giờ" tới lúc đặt lại.
    static func until(_ date: Date, now: Date) -> String {
        let s = Int(date.timeIntervalSince(now))
        if s <= 0 { return L("đã đặt lại", "reset") }
        let d = s / 86400, h = (s % 86400) / 3600, m = (s % 3600) / 60
        if d > 0 { return L("còn \(d) ngày \(h) giờ", "\(d)d \(h)h left") }
        if h > 0 { return L("còn \(h) giờ \(m) phút", "\(h)h \(m)m left") }
        return L("còn \(max(m, 1)) phút", "\(max(m, 1))m left")
    }

    /// Tuổi số liệu: "vừa xong", "6 phút", "2 giờ".
    static func age(_ date: Date, now: Date) -> String {
        let m = max(0, Int(now.timeIntervalSince(date)) / 60)
        if m < 1 { return L("vừa xong", "now") }
        if m < 60 { return L("\(m) phút", "\(m)m") }
        return L("\(m / 60) giờ", "\(m / 60)h")
    }
}

/// Tab đang chọn của bảng mức dùng, nhớ giữa các lần mở.
@MainActor
private final class TabBox: ObservableObject {
    @Published var tab: ClaudeUsagePanel.Tab {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: "usage.panelTab") }
    }
    init() { tab = ClaudeUsagePanel.Tab(rawValue: UserDefaults.standard.string(forKey: "usage.panelTab") ?? "") ?? .quota }
}

/// Tab Mức dùng AI trên notch mở: bảng Claude | Codex rộng hết notch.
struct AIUsageTab: View {
    var body: some View { ClaudeUsagePanel(embedded: true) }
}

/// Icon thật của Claude / Codex, lấy từ app đã cài trên máy (không đóng gói logo vào Roost). Không có app thì dùng SF Symbol.
struct AIBrandIcon: View {
    enum Brand { case claude, codex }
    let brand: Brand
    var size: CGFloat = 16

    @MainActor private static var cache: [Brand: NSImage?] = [:]

    @MainActor static func image(_ brand: Brand) -> NSImage? {
        if let hit = cache[brand] { return hit }
        let ws = NSWorkspace.shared
        let fm = FileManager.default
        var found: NSImage?
        if brand == .claude {
            let path = ws.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop")?.path ?? "/Applications/Claude.app"
            if fm.fileExists(atPath: path) { found = ws.icon(forFile: path) }
        } else {
            // Codex nằm trong ChatGPT.app (bundle id com.openai.codex trỏ vào ChatGPT.app, nên không dùng icon app).
            // com.openai.chat có thể là "ChatGPT Classic.app" (không có icon Codex), nên thử lần lượt.
            let apps = ["/Applications/ChatGPT.app"]
                + ["com.openai.codex", "com.openai.chat"].compactMap { ws.urlForApplication(withBundleIdentifier: $0)?.path }
            search: for app in apps {
                // Lớp tiền cảnh của icon Codex (đám mây ">_" nền trong suốt), giống logo nhỏ trong app Codex; không có thì dùng PNG có nền ô vuông.
                if let img = Bundle(path: app + "/Contents/Resources/icon-codex.bundle")?.image(forResource: "icon_Assets/Render") {
                    found = img; break search
                }
                for name in ["icon-codex-dark-color.png", "icon-codex.png", "icon-codex-light.png"] {
                    if let img = NSImage(contentsOfFile: app + "/Contents/Resources/" + name) { found = img; break search }
                }
            }
            if found == nil, fm.fileExists(atPath: "/Applications/Codex.app") { found = ws.icon(forFile: "/Applications/Codex.app") }
        }
        cache[brand] = found
        return found
    }

    var body: some View {
        if let img = Self.image(brand) {
            Image(nsImage: img).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            Image(systemName: brand == .claude ? "sparkle" : "chevron.left.forwardslash.chevron.right")
                .font(.system(size: size * 0.7, weight: .bold))
                .foregroundStyle(brand == .claude ? Color(red: 0.85, green: 0.47, blue: 0.34) : Color(red: 0.45, green: 0.62, blue: 1.0))
                .frame(width: size, height: size)
        }
    }
}
