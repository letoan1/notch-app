import CryptoKit
import Foundation

// Mật mã TeamLink: Ed25519 (ký), X25519 + HKDF-SHA256 (bọc khoá tin), ChaChaPoly (nội dung).
// Chuỗi được ký phải giống hệt server/team-link/src/protocol.ts và scripts/demo-team.mjs.

struct TeamMember: Codable, Equatable, Identifiable {
    let device: String
    let name: String
    let sign: String
    let agree: String
    let by: String
    let ts: Int64
    let sig: String
    var id: String { device }
}

struct TeamJoinRequest: Equatable, Identifiable {
    let device: String
    let name: String
    let sign: String
    let agree: String
    var id: String { device }
}

/// Khoá của máy này. Khoá riêng nằm trong Keychain, không rời máy.
struct TeamIdentity {
    let signKey: Curve25519.Signing.PrivateKey
    let agreeKey: Curve25519.KeyAgreement.PrivateKey
    var signPub: String { signKey.publicKey.rawRepresentation.base64EncodedString() }
    var agreePub: String { agreeKey.publicKey.rawRepresentation.base64EncodedString() }
    var device: String { TeamCrypto.deviceID(signKey.publicKey.rawRepresentation) }

    func sign(_ text: String) -> String {
        (try? signKey.signature(for: Data(text.utf8)))?.base64EncodedString() ?? ""
    }

    static let signService = "io.github.letoan1.roost.team.sign"
    static let agreeService = "io.github.letoan1.roost.team.agree"

    /// Đọc từ Keychain, chưa có thì tạo mới.
    static func loadOrCreate() -> TeamIdentity {
        if let s = Keychain.read(signService).flatMap({ Data(base64Encoded: $0) }),
           let a = Keychain.read(agreeService).flatMap({ Data(base64Encoded: $0) }),
           let sk = try? Curve25519.Signing.PrivateKey(rawRepresentation: s),
           let ak = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: a) {
            return TeamIdentity(signKey: sk, agreeKey: ak)
        }
        let id = TeamIdentity(signKey: .init(), agreeKey: .init())
        Keychain.write(signService, id.signKey.rawRepresentation.base64EncodedString())
        Keychain.write(agreeService, id.agreeKey.rawRepresentation.base64EncodedString())
        return id
    }
}

enum TeamCryptoError: Error { case badKey, badSignature, notForMe, badBox }

enum TeamCrypto {
    /// Mã máy = 16 ký tự hex đầu của SHA-256(khoá ký công khai).
    static func deviceID(_ signPub: Data) -> String {
        SHA256.hash(data: signPub).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// Vân tay để hai bên đối chiếu bằng mắt lúc duyệt: 8 ký tự đầu của mã máy.
    static func fingerprint(_ device: String) -> String {
        let p = device.prefix(8).uppercased()
        return "\(p.prefix(4)) \(p.suffix(4))"
    }

    static func helloText(team: String, nonce: String) -> String {
        ["roost-hello-v1", team, nonce].joined(separator: "\n")
    }

    static func memberText(team: String, device: String, name: String, sign: String, agree: String, by: String, ts: Int64) -> String {
        ["roost-member-v1", team, device, name, sign, agree, by, String(ts)].joined(separator: "\n")
    }

    static func memberText(team: String, _ m: TeamMember) -> String {
        memberText(team: team, device: m.device, name: m.name, sign: m.sign, agree: m.agree, by: m.by, ts: m.ts)
    }

    static func removalText(team: String, device: String, ts: Int64) -> String {
        ["roost-remove-v1", team, device, String(ts)].joined(separator: "\n")
    }

    static func envelopeText(team: String, id: String, from: String, ts: Int64, box: String, keys: [String: String]) -> String {
        let k = keys.keys.sorted().map { "\($0):\(keys[$0]!)" }.joined(separator: ",")
        return ["roost-msg-v1", team, id, from, String(ts), box, k].joined(separator: "\n")
    }

    static func verify(signPub: String, text: String, sig: String) -> Bool {
        guard let raw = Data(base64Encoded: signPub), let s = Data(base64Encoded: sig),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw) else { return false }
        return key.isValidSignature(s, for: Data(text.utf8))
    }

    /// Bản ghi admin ký cho người mới (hoặc tự ký khi tạo team).
    static func memberRecord(team: String, device: String, name: String, sign: String, agree: String, admin: TeamIdentity) -> TeamMember {
        let ts = Int64(Date().timeIntervalSince1970 * 1000)
        let text = memberText(team: team, device: device, name: name, sign: sign, agree: agree, by: admin.device, ts: ts)
        return TeamMember(device: device, name: name, sign: sign, agree: agree, by: admin.device, ts: ts, sig: admin.sign(text))
    }

    /// Chỉ giữ các thành viên có chữ ký hợp lệ của admin (root đã ghim). Root tự ký bản ghi của mình.
    static func verifiedMembers(_ list: [TeamMember], team: String, root: String, revoked: [String: Int64]) -> [TeamMember] {
        guard let r = list.first(where: { $0.device == root }),
              r.by == root, deviceID(Data(base64Encoded: r.sign) ?? Data()) == root,
              verify(signPub: r.sign, text: memberText(team: team, r), sig: r.sig) else { return [] }
        return list.filter { m in
            // Bị gỡ rồi được duyệt lại: bản ghi mới hơn lần gỡ thì nhận.
            guard m.ts > (revoked[m.device] ?? -1), m.by == root,
                  deviceID(Data(base64Encoded: m.sign) ?? Data()) == m.device,
                  m.name.count <= 40, !m.name.contains("\n") else { return false }
            return m.device == root || verify(signPub: r.sign, text: memberText(team: team, m), sig: m.sig)
        }
    }

    // MARK: Tin nhắn

    private static func wrapKey(me: TeamIdentity, peerAgree: String, team: String, id: String, from: String, to: String) throws -> SymmetricKey {
        guard let raw = Data(base64Encoded: peerAgree),
              let pub = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: raw) else { throw TeamCryptoError.badKey }
        let secret = try me.agreeKey.sharedSecretFromKeyAgreement(with: pub)
        let info = Data(["roost-wrap-v1", team, from, to].joined(separator: "\n").utf8)
        return secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(id.utf8), sharedInfo: info, outputByteCount: 32)
    }

    private static func bodyAAD(team: String, id: String, from: String) -> Data {
        Data(["roost-body-v1", team, id, from].joined(separator: "\n").utf8)
    }

    /// Mã hoá một lần, bọc khoá tin riêng cho từng người nhận, rồi ký cả phong bì.
    static func seal(_ plain: Data, team: String, id: String, me: TeamIdentity, to recipients: [TeamMember]) throws -> [String: Any] {
        let msgKey = SymmetricKey(size: .bits256)
        let from = me.device
        let box = try ChaChaPoly.seal(plain, using: msgKey, authenticating: bodyAAD(team: team, id: id, from: from)).combined
        let rawKey = msgKey.withUnsafeBytes { Data($0) }
        var keys: [String: String] = [:]
        for r in recipients {
            let k = try wrapKey(me: me, peerAgree: r.agree, team: team, id: id, from: from, to: r.device)
            keys[r.device] = try ChaChaPoly.seal(rawKey, using: k).combined.base64EncodedString()
        }
        let ts = Int64(Date().timeIntervalSince1970 * 1000)
        let boxB64 = box.base64EncodedString()
        let sig = me.sign(envelopeText(team: team, id: id, from: from, ts: ts, box: boxB64, keys: keys))
        return ["id": id, "from": from, "ts": ts, "box": boxB64, "keys": keys, "sig": sig]
    }

    /// Kiểm chữ ký người gửi, mở khoá tin của mình, giải mã nội dung.
    static func open(_ env: [String: Any], team: String, me: TeamIdentity, sender: TeamMember) throws -> Data {
        guard let id = env["id"] as? String, let from = env["from"] as? String, from == sender.device,
              let ts = (env["ts"] as? NSNumber)?.int64Value, let box = env["box"] as? String,
              let keys = env["keys"] as? [String: String], let sig = env["sig"] as? String else { throw TeamCryptoError.badBox }
        guard verify(signPub: sender.sign, text: envelopeText(team: team, id: id, from: from, ts: ts, box: box, keys: keys), sig: sig)
        else { throw TeamCryptoError.badSignature }
        guard let wrapped = keys[me.device].flatMap({ Data(base64Encoded: $0) }) else { throw TeamCryptoError.notForMe }
        let k = try wrapKey(me: me, peerAgree: sender.agree, team: team, id: id, from: from, to: me.device)
        let rawKey = try ChaChaPoly.open(ChaChaPoly.SealedBox(combined: wrapped), using: k)
        guard let boxData = Data(base64Encoded: box) else { throw TeamCryptoError.badBox }
        return try ChaChaPoly.open(ChaChaPoly.SealedBox(combined: boxData), using: SymmetricKey(data: rawKey),
                                   authenticating: bodyAAD(team: team, id: id, from: from))
    }
}

/// Mã mời: một chuỗi để dán (server, team, bí mật dùng một lần, mã máy admin để ghim).
struct TeamInvite: Codable, Equatable {
    let s: String
    let t: String
    let k: String
    let r: String

    static let prefix = "roost-team:"

    var code: String {
        let data = (try? JSONEncoder().encode(self)) ?? Data()
        return Self.prefix + data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func parse(_ raw: String) -> TeamInvite? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.hasPrefix(prefix) else { return nil }
        s = String(s.dropFirst(prefix.count)).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        guard let data = Data(base64Encoded: s), let inv = try? JSONDecoder().decode(TeamInvite.self, from: data),
              inv.t.range(of: "^[a-z0-9-]{3,64}$", options: .regularExpression) != nil,
              inv.k.range(of: "^[0-9a-f]{32}$", options: .regularExpression) != nil,
              inv.r.range(of: "^[0-9a-f]{16}$", options: .regularExpression) != nil,
              let url = URL(string: inv.s), ["ws", "wss"].contains(url.scheme ?? "") else { return nil }
        return inv
    }

    static func newSecret() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func hash(_ secret: String) -> String {
        SHA256.hash(data: Data(secret.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
