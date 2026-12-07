import Foundation

/// Dựng server TeamLink vào tài khoản Cloudflare của người dùng bằng API token họ tự tạo
/// (quyền Workers Scripts: Edit và Workers R2 Storage: Edit). Token chỉ dùng trong lần dựng này, không lưu.
/// Worker là bản đóng gói sẵn của server/team-link (`npm run bundle`), nằm trong app: team-link-worker.js.
enum CloudflareDeploy {
    static let script = "roost-team-link"
    static let bucket = "roost-team-link-blobs"
    static let tokenPage = URL(string: "https://dash.cloudflare.com/profile/api-tokens")!
    private static let api = "https://api.cloudflare.com/client/v4"

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// Trả về địa chỉ wss:// của server vừa dựng.
    static func deploy(account rawAccount: String, token rawToken: String,
                       step: @escaping @MainActor (String) -> Void) async throws -> String {
        let account = rawAccount.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard account.range(of: "^[0-9a-f]{32}$", options: .regularExpression) != nil else {
            throw Failure(message: L("Account ID gồm 32 ký tự 0-9, a-f (Cloudflare dashboard, cột phải của trang Workers & Pages).",
                                     "The Account ID is 32 characters of 0-9 and a-f (Cloudflare dashboard, right column of Workers & Pages)."))
        }
        guard !token.isEmpty else { throw Failure(message: L("Chưa nhập API token.", "Enter an API token.")) }
        guard let workerURL = Bundle.main.url(forResource: "team-link-worker", withExtension: "js"),
              let worker = try? Data(contentsOf: workerURL) else {
            throw Failure(message: L("Bản này thiếu file server đóng gói sẵn.", "This build is missing the bundled server."))
        }
        let base = "\(api)/accounts/\(account)"

        await step(L("Đang kiểm tra tài khoản…", "Checking the account…"))
        let sub = try await call("GET", "\(base)/workers/subdomain", token: token)
        guard let subdomain = (sub["result"] as? [String: Any])?["subdomain"] as? String, !subdomain.isEmpty else {
            throw Failure(message: L("Tài khoản chưa có tên miền workers.dev. Mở Cloudflare dashboard › Workers & Pages một lần để chọn, rồi thử lại.",
                                     "This account has no workers.dev subdomain yet. Open Cloudflare dashboard › Workers & Pages once to pick one, then try again."))
        }

        await step(L("Đang tạo kho file R2…", "Creating the R2 file store…"))
        do {
            _ = try await call("POST", "\(base)/r2/buckets", token: token, json: ["name": bucket])
        } catch let e as APIError where e.codes.contains(10004) {
            // Đã có bucket: dùng lại.
        } catch let e as APIError where e.codes.contains(10042) {
            throw Failure(message: L("R2 chưa bật. Mở Cloudflare dashboard › R2 và bấm bật (gói miễn phí có thể cần thêm phương thức thanh toán), rồi thử lại.",
                                     "R2 isn't enabled. Open Cloudflare dashboard › R2 and enable it (the free plan may ask for a payment method), then try again."))
        }
        // File quá 7 ngày tự xoá; lỗi ở bước này không chặn.
        _ = try? await call("PUT", "\(base)/r2/buckets/\(bucket)/lifecycle", token: token, json: [
            "rules": [["id": "expire-7d", "enabled": true, "conditions": ["prefix": ""],
                       "deleteObjectsTransition": ["condition": ["type": "Age", "maxAge": 7 * 86_400]]]]
        ])

        await step(L("Đang tải server lên…", "Uploading the server…"))
        do {
            try await upload(base: base, token: token, worker: worker, migrations: true)
        } catch let e as APIError where e.message.lowercased().contains("migration") {
            // Đã dựng trước đó: lớp Durable Object có rồi, tải lại không kèm migration.
            try await upload(base: base, token: token, worker: worker, migrations: false)
        }

        await step(L("Đang mở địa chỉ workers.dev…", "Turning on the workers.dev address…"))
        _ = try await call("POST", "\(base)/workers/scripts/\(script)/subdomain", token: token,
                           json: ["enabled": true, "previews_enabled": false])

        let host = "\(script).\(subdomain).workers.dev"
        await step(L("Đang chờ server chạy…", "Waiting for the server to start…"))
        for _ in 0..<10 {
            if let (_, r) = try? await URLSession.shared.data(from: URL(string: "https://\(host)/health")!),
               (r as? HTTPURLResponse)?.statusCode == 200 { break }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
        return "wss://\(host)"
    }

    // MARK: API

    struct APIError: Error {
        let codes: [Int]
        let message: String
    }

    private static func upload(base: String, token: String, worker: Data, migrations: Bool) async throws {
        var bindings: [[String: Any]] = [
            ["type": "durable_object_namespace", "name": "TEAM", "class_name": "Team"],
            ["type": "durable_object_namespace", "name": "QUOTA", "class_name": "Quota"],
            ["type": "r2_bucket", "name": "BLOBS", "bucket_name": bucket],
        ]
        for (k, v) in [("TEAM_DAILY_UPLOAD_MB", "1024"), ("TEAM_DAILY_UPLOADS", "200"), ("GLOBAL_DAILY_UPLOAD_MB", "5120")] {
            bindings.append(["type": "plain_text", "name": k, "text": v])
        }
        var meta: [String: Any] = ["main_module": "index.js", "compatibility_date": "2026-11-01", "bindings": bindings]
        if migrations {
            meta["migrations"] = ["new_tag": "v2", "steps": [["new_sqlite_classes": ["Team"]], ["new_sqlite_classes": ["Quota"]]]]
        }
        let boundary = "roost-" + UUID().uuidString
        var body = Data()
        func part(_ header: String, _ data: Data) {
            body.append(Data("--\(boundary)\r\n\(header)\r\n\r\n".utf8))
            body.append(data)
            body.append(Data("\r\n".utf8))
        }
        part("Content-Disposition: form-data; name=\"metadata\"\r\nContent-Type: application/json",
             try JSONSerialization.data(withJSONObject: meta))
        part("Content-Disposition: form-data; name=\"index.js\"; filename=\"index.js\"\r\nContent-Type: application/javascript+module", worker)
        body.append(Data("--\(boundary)--\r\n".utf8))
        _ = try await call("PUT", "\(base)/workers/scripts/\(script)", token: token, body: body,
                           contentType: "multipart/form-data; boundary=\(boundary)")
    }

    private static func call(_ method: String, _ url: String, token: String, json: Any? = nil,
                             body: Data? = nil, contentType: String? = nil) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: url)!, timeoutInterval: 60)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let json {
            req.httpBody = try JSONSerialization.data(withJSONObject: json)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        } else if let body {
            req.httpBody = body
            req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: req)
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if obj["success"] as? Bool == true, (200..<300).contains(status) { return obj }
        let errors = obj["errors"] as? [[String: Any]] ?? []
        let codes = errors.compactMap { $0["code"] as? Int }
        let message = errors.compactMap { $0["message"] as? String }.joined(separator: "; ")
        if status == 401 || status == 403 || codes.contains(10000) || codes.contains(9109) {
            throw Failure(message: L("Token không đủ quyền. Cần Workers Scripts: Edit và Workers R2 Storage: Edit cho đúng tài khoản này.",
                                     "The token lacks permissions. It needs Workers Scripts: Edit and Workers R2 Storage: Edit on this account."))
        }
        throw APIError(codes: codes, message: message.isEmpty ? "HTTP \(status)" : message)
    }
}

extension CloudflareDeploy.APIError: LocalizedError {
    var errorDescription: String? { L("Cloudflare báo lỗi: \(message)", "Cloudflare error: \(message)") }
}
