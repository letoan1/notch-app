import Foundation
import Security

/// Bí mật của Roost (API key Rái, token Chirp và SePay, khoá TeamLink, thiết bị Portal, số tài khoản) gộp trong MỘT mục Keychain,
/// đọc một lần mỗi lần chạy app rồi giữ trong bộ nhớ. Bản tự ký đổi chữ ký sau mỗi lần build, nên macOS hỏi mật khẩu
/// cho từng mục ở lần đọc đầu: gộp lại thì tối đa một lần hỏi cho mỗi bản mới. Xem docs/KEYCHAIN.md.
enum Keychain {
    private static let vaultService = "io.github.letoan1.roost.vault"
    private static let vaultAccount = "secrets"
    /// Mục riêng lẻ của bản cũ (service, account): chuyển vào kho một lần rồi xoá.
    private static let legacy: [(String, String)] = [
        ("io.github.letoan1.roost.anthropic", "account"),
        ("io.github.letoan1.roost.chirp", "account"),
        ("io.github.letoan1.roost.sepay", "account"),
        ("io.github.letoan1.roost.vietqr", "account"),
        ("io.github.letoan1.roost.team.sign", "account"),
        ("io.github.letoan1.roost.team.agree", "account"),
        ("io.github.letoan1.roost.portal", "devices"),
    ]

    nonisolated(unsafe) private static var cache: [String: String]?
    private static let lock = NSLock()

    static func read(_ service: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        guard let v = load()?[service], !v.isEmpty else { return nil }
        return v
    }

    /// Nạp kho ngoài main thread để lần đọc sau trên main lấy từ bộ nhớ. Chỉ gọi khi có tính năng đang bật cần bí mật.
    static func prewarm() {
        DispatchQueue.global(qos: .utility).async {
            lock.lock(); defer { lock.unlock() }
            _ = load()
        }
    }

    /// Cờ "đã có bí mật" trong UserDefaults, để lúc mở app khỏi đọc kho (đọc kho có thể chặn main thread vài giây).
    /// Chưa có cờ (bản cũ, hoặc chưa từng cài): đọc kho một lần rồi ghi cờ, các lần mở sau không đọc nữa.
    static func flag(_ defaultsKey: String, service: String) -> Bool {
        if let v = UserDefaults.standard.object(forKey: defaultsKey) as? Bool { return v }
        let v = read(service) != nil
        UserDefaults.standard.set(v, forKey: defaultsKey)
        return v
    }

    static func write(_ service: String, _ value: String) {
        lock.lock(); defer { lock.unlock() }
        // Không đọc được kho (người dùng bấm Từ chối): không ghi đè, kẻo mất các bí mật khác.
        guard var all = load() else { return }
        if value.isEmpty { all.removeValue(forKey: service) } else { all[service] = value }
        guard all != cache else { return }
        if save(all) { cache = all }
    }

    // MARK: Kho

    private static func base(_ service: String, _ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    /// nil = có kho mà không đọc được (lần sau thử lại).
    private static func load() -> [String: String]? {
        if let cache { return cache }
        switch readData(vaultService, vaultAccount) {
        case .ok(let data):
            cache = (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
        case .missing:
            cache = migrate()
        case .failed:
            return nil
        }
        return cache
    }

    private static func migrate() -> [String: String] {
        var all: [String: String] = [:]
        var moved: [(String, String)] = []
        for (service, account) in legacy where exists(service, account) {
            if case .ok(let data) = readData(service, account), let s = String(data: data, encoding: .utf8), !s.isEmpty {
                all[service] = s
                moved.append((service, account))
            }
        }
        guard !all.isEmpty else { return all }
        if save(all) {
            for (service, account) in moved { SecItemDelete(base(service, account) as CFDictionary) }
        }
        return all
    }

    private enum ReadResult { case ok(Data), missing, failed }

    private static func readData(_ service: String, _ account: String) -> ReadResult {
        var q = base(service, account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        let st = SecItemCopyMatching(q as CFDictionary, &out)
        if st == errSecItemNotFound { return .missing }
        guard st == errSecSuccess, let data = out as? Data else { return .failed }
        return .ok(data)
    }

    /// Chỉ hỏi thuộc tính, không lấy dữ liệu: không bao giờ hiện hộp thoại.
    private static func exists(_ service: String, _ account: String) -> Bool {
        var q = base(service, account)
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess
    }

    private static func save(_ all: [String: String]) -> Bool {
        guard let data = try? JSONEncoder().encode(all) else { return false }
        let q = base(vaultService, vaultAccount)
        let st = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if st == errSecSuccess { return true }
        guard st == errSecItemNotFound else { return false }
        var add = q
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        add[kSecAttrLabel as String] = "Roost"
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}
