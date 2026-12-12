import CryptoKit
import Foundation

/// Lịch sử của một máy trong một team. Khoá lưu trữ tách riêng với khoá truyền tin.
struct TeamHistory {
    static let localLimit = 500
    static let shareLimit = 100
    static let shareBytes = 32_000

    struct Snapshot: Codable {
        var messages: [TeamMessage] = []
        var members: [TeamMember] = []
        var pendingShares: [String: Int64] = [:]
        // Optional so archives written before draft persistence still decode.
        var drafts: [String?: String]? = nil
    }

    struct Share: Codable { let history: [SharedMessage] }

    /// Bản sao một tin chữ công khai do admin chuyển cho thành viên mới.
    struct SharedMessage: Codable {
        let id: String
        let from: String
        let name: String
        let text: String
        let bot: String?
        let date: Date

        init(_ message: TeamMessage) {
            id = message.id
            from = message.from
            name = message.fromName
            text = message.text
            bot = message.bot
            date = message.date
        }
    }

    private let url: URL
    private let scope: Data
    private let key: SymmetricKey

    init(endpoint: URL, root: String, identity: TeamIdentity,
         directory: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
             .appendingPathComponent("Roost/TeamHistory", isDirectory: true)) {
        scope = Data([endpoint.absoluteString, root, identity.device].joined(separator: "\n").utf8)
        let hash = SHA256.hash(data: scope)
        let filename = hash.map { String(format: "%02x", $0) }.joined()
        url = directory.appendingPathComponent(filename).appendingPathExtension("history")
        key = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: identity.agreeKey.rawRepresentation),
                                     salt: Data(hash), info: Data("roost-team-history-v1".utf8), outputByteCount: 32)
    }

    func load() throws -> Snapshot {
        let data: Data
        do { data = try Data(contentsOf: url) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return Snapshot() }
        let plaintext = try ChaChaPoly.open(ChaChaPoly.SealedBox(combined: data), using: key, authenticating: scope)
        return try JSONDecoder().decode(Snapshot.self, from: plaintext)
    }

    func save(_ snapshot: Snapshot) throws {
        let plaintext = try JSONEncoder().encode(snapshot)
        let sealed = try ChaChaPoly.seal(plaintext, using: key, authenticating: scope)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try sealed.combined.write(to: url, options: .atomic)
    }

    static func sharePayload(from messages: [TeamMessage], before cutoff: Date) -> Data? {
        let eligible = messages.filter {
            $0.shareable && $0.peer == nil && $0.fileName == nil && !$0.knock && $0.date <= cutoff && !$0.text.isEmpty
                && (!$0.mine || $0.delivered?.isEmpty == false || !$0.queued.isEmpty)
        }.sorted { $0.date > $1.date }
        let encoder = JSONEncoder()
        var rows: [SharedMessage] = []
        var payload: Data?
        for message in eligible.prefix(shareLimit) {
            let next = rows + [SharedMessage(message)]
            guard let encoded = try? encoder.encode(Share(history: next)), encoded.count <= shareBytes else { continue }
            rows = next
            payload = encoded
        }
        return payload
    }
}
