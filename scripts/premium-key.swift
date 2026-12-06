#!/usr/bin/env swift
// Tạo key Roost Premium cho bạn bè.
//   swift scripts/premium-key.swift "Tên bạn"   in ra một key để gửi
//   swift scripts/premium-key.swift --public    in khoá công khai (dán vào Premium.swift)
// Lần đầu chạy, script tạo khoá ký Ed25519 và cất trong Keychain đăng nhập (dịch vụ bên dưới).
// Khoá bí mật không bao giờ nằm trong repo; mất nó thì phải tạo khoá mới và đổi khoá công khai trong app.
import CryptoKit
import Foundation

let service = "io.github.letoan1.roost.premium-signing"
let account = "ed25519"

func shell(_ args: [String]) -> (status: Int32, out: String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
    p.arguments = args
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    try! p.run()
    p.waitUntilExit()
    let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    return (p.terminationStatus, out.trimmingCharacters(in: .whitespacesAndNewlines))
}

func b64url(_ data: Data) -> String {
    data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
}

func signingKey() -> Curve25519.Signing.PrivateKey {
    let found = shell(["find-generic-password", "-s", service, "-a", account, "-w"])
    if found.status == 0, let raw = Data(base64Encoded: found.out),
       let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) {
        return key
    }
    let key = Curve25519.Signing.PrivateKey()
    let saved = shell(["add-generic-password", "-s", service, "-a", account,
                       "-l", "Roost Premium signing key", "-w", key.rawRepresentation.base64EncodedString()])
    guard saved.status == 0 else {
        FileHandle.standardError.write(Data("Could not save the signing key to the Keychain.\n".utf8))
        exit(1)
    }
    FileHandle.standardError.write(Data("Created a new signing key in the Keychain (\(service)).\n".utf8))
    return key
}

let args = Array(CommandLine.arguments.dropFirst())
guard let first = args.first else {
    print("usage: swift scripts/premium-key.swift \"Friend name\" | --public")
    exit(2)
}
let key = signingKey()
if first == "--public" {
    print(key.publicKey.rawRepresentation.base64EncodedString())
    exit(0)
}

// Key = tên (base64url) + "." + chữ ký của "roost-premium-v1:<tên>".
let name = args.joined(separator: " ").trimmingCharacters(in: .whitespaces)
guard !name.isEmpty, name.count <= 40 else {
    print("The name must be 1 to 40 characters.")
    exit(2)
}
let message = Data("roost-premium-v1:\(name)".utf8)
let signature = try! key.signature(for: message)
print("ROOST-" + b64url(Data(name.utf8)) + "." + b64url(signature))
