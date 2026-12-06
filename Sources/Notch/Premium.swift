import CryptoKit
import Foundation

/// Roost Premium mở bằng key do chủ app ký (Ed25519), kiểm tra hoàn toàn trên máy, không có thanh toán hay máy chủ.
/// App chỉ giữ khoá công khai; key được tạo bằng `scripts/premium-key.swift`. Xem `docs/PREMIUM.md`.
@MainActor
final class Premium: ObservableObject {
    static let shared = Premium()

    /// Tên người được tặng key, hoặc nil khi chưa có Premium.
    @Published private(set) var owner: String?
    var unlocked: Bool { owner != nil }

    private nonisolated static let publicKey = "TLrf2JUE7j5OeWg+tTsJsJ+GWTF08PWzb29wxmpgdEM="
    private let storeKey = "premium.key"

    private init() {
        UserDefaults.standard.removeObject(forKey: "premium.unlocked")  // cờ cũ bấm là mở, không còn dùng
        owner = UserDefaults.standard.string(forKey: storeKey).flatMap(Self.verify)
    }

    /// Kích hoạt bằng key; trả về false nếu key sai.
    @discardableResult
    func activate(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name = Self.verify(trimmed) else { return false }
        UserDefaults.standard.set(trimmed, forKey: storeKey)
        owner = name
        return true
    }

    func deactivate() {
        UserDefaults.standard.removeObject(forKey: storeKey)
        owner = nil
    }

    /// Key = "ROOST-" + base64url(tên) + "." + base64url(chữ ký của "roost-premium-v1:<tên>").
    nonisolated static func verify(_ key: String) -> String? {
        guard key.hasPrefix("ROOST-") else { return nil }
        let parts = key.dropFirst(6).split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let nameData = base64url(parts[0]), let signature = base64url(parts[1]),
              let name = String(data: nameData, encoding: .utf8), !name.isEmpty,
              let raw = Data(base64Encoded: publicKey),
              let verifier = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
              verifier.isValidSignature(signature, for: Data("roost-premium-v1:\(name)".utf8))
        else { return nil }
        return name
    }

    private nonisolated static func base64url(_ text: Substring) -> Data? {
        var s = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        s += String(repeating: "=", count: (4 - s.count % 4) % 4)
        return Data(base64Encoded: s)
    }
}
