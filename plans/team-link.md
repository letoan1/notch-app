# TeamLink Design Document

Notch nói chuyện với notch qua Internet cho cả team: gõ cửa, gửi tin, gửi file, xem ai online. Server relay tự viết, mã hoá đầu cuối.

## Current Context

- Roost chỉ giao tiếp trong cùng máy hoặc cùng LAN:
  - Portal: NWListener + Bonjour `_roost-portal._tcp`, HTTP, token trong Keychain (`Sources/Notch/Portal.swift`).
  - `roost push`: socket Unix của roost-hook, chỉ trên máy đó (`Sources/Notch/PushAlerts.swift`).
- Thẻ thông báo đi qua `AlertCenter` / `NotchAlert` (`Sources/Notch/NotchAlerts.swift`).
- Thiếu: hai máy ở hai nơi khác nhau không thấy nhau. Bonjour không ra khỏi LAN.
- Ràng buộc: app ký tự ký và build không có Xcode, nên không dùng được CloudKit hay APNs. Phải tự có server.

## Requirements

### Functional Requirements

- Tạo team, mời bằng mã dùng một lần, người đã trong team duyệt trên notch.
- Xem ai trong team đang online.
- Gửi tin chữ cho một người hoặc cả team, hiện thành thẻ trên notch.
- Gõ cửa: một dòng ngắn, thẻ nổi hơn, có nút trả lời nhanh.
- Gửi file (tối đa 100 MB), nhận vào chỗ lưu của Portal.
- Máy nhận đang offline: tin được giữ tối đa 7 ngày, mở máy là nhận.
- Tin dài có nút "Rái tóm tắt" (chỉ chạy khi người dùng bấm).
- **Không có**: duyệt hay trả lời quyền Claude Code từ xa, gói `status` hay trạng thái phiên Claude Code. Giao thức không có gói tin nào cho việc này.

### Non-Functional Requirements

- CPU khi notch thu gọn ~0%: không timer chạy liên tục. Giữ một WebSocket chờ sự kiện, ping 5 phút/lần, server tự trả lời ping nên Durable Object không bị đánh thức.
- Mặc định tắt. Không bật thì không mở socket, không đụng Keychain.
- Server không đọc được nội dung tin hay file, chỉ thấy khoá công khai, tên hiển thị, kích thước và thời điểm.
- Team mục tiêu: dưới 50 máy. Mỗi team là một Durable Object.

## Design Decisions

### 1. Server: Cloudflare Workers + Durable Objects (TypeScript)
Will choose Cloudflare because:
- Mỗi team là một Durable Object giữ toàn bộ WebSocket của team, đúng kiểu phòng chat, code gọn.
- WebSocket Hibernation API: kết nối rảnh không tính tiền, không có tiến trình chạy nền.
- R2 chứa file mã hoá, Durable Object storage chứa thành viên và hàng đợi offline.
- Đã cân nhắc: Vercel (serverless, không giữ WebSocket lâu), VPS tự host (phải tự vận hành). Giao thức độc lập với nền tảng, sau này viết lại bằng Go cho K8s được.

### 2. Danh tính theo máy, khoá trong Keychain
Will choose cặp khoá trên từng máy because:
- `Curve25519.Signing` (Ed25519) để ký, `Curve25519.KeyAgreement` (X25519) để mã hoá, đều có trong CryptoKit, không thêm thư viện.
- Khoá riêng không rời máy. Mất máy thì team gỡ máy đó ra.

### 3. Thành viên do admin ký, không tin server
Will choose bản ghi thành viên có chữ ký because:
- Nếu server tự quyết danh sách thành viên thì nó có thể chèn khoá giả để đọc tin.
- Người tạo team là admin đầu tiên. Mỗi bản ghi `{deviceKey, agreeKey, name, addedBy, ts}` do một admin ký. Máy khách chỉ nhận thành viên có chữ ký hợp lệ của admin đã biết.
- Mã mời có chứa vân tay khoá của người mời, nên người được mời kiểm tra được mình đang vào đúng team.
- Lúc duyệt, hai bên cùng thấy 6 ký tự vân tay để đối chiếu bằng mắt.

### 4. Mã hoá nhóm: khoá riêng cho từng tin
Will choose khoá ngẫu nhiên cho mỗi tin, bọc riêng cho từng người nhận because:
- Nội dung mã hoá một lần bằng ChaChaPoly. Khoá tin được bọc cho từng người bằng X25519 + HKDF-SHA256.
- Dưới 50 người thì đủ. MLS hay Signal double ratchet quá nặng cho bản đầu.
- Đánh đổi: chưa có forward secrecy. Ghi vào Known Limitations.

### 5. Làm theo 4 bước, bước 1 chưa mã hoá
- Bước 1 chỉ để kiểm tra đường đi của tin. Server bước này chỉ chạy ở môi trường dev, dùng một token chung đặt trong secret của Worker. Không đưa nội dung thật lên trước khi xong bước 3.

## Technical Design

### 1. Core Components

```swift
// Sources/Notch/TeamLink.swift: kết nối và gửi nhận
@MainActor final class TeamLink: ObservableObject {
    static let shared = TeamLink()
    enum State: Equatable { case off, connecting, online, offline(String) }
    @Published private(set) var state: State
    @Published private(set) var online: Set<String>          // deviceID
    func sync()                                               // bật/tắt theo cài đặt
    func send(text: String, to: [String]?, knock: Bool) async throws  // nil = cả team
    func send(file: URL, to: [String]) async throws
    // URLSessionWebSocketTask, nối lại theo NWPathMonitor, backoff 2s → 5 phút
}

// Sources/Notch/TeamCrypto.swift
enum TeamCrypto {
    static func seal(_ plain: Data, for members: [TeamMember], signer: TeamIdentity) throws -> Envelope
    static func open(_ env: Envelope, me: TeamIdentity, sender: TeamMember) throws -> Data
    static func fingerprint(_ key: Data) -> String           // 6 ký tự để đối chiếu
}

// Sources/Notch/TeamStore.swift: khoá + team + thành viên trong Keychain
final class TeamStore: ObservableObject {
    static let shared = TeamStore()
    @Published var team: TeamInfo?
    @Published var members: [TeamMember]
    func identity() -> TeamIdentity                          // tạo lần đầu, lưu Keychain
    func verify(_ record: SignedMember) -> Bool
}
```

```ts
// server/team-link/src/team.ts
export class Team implements DurableObject {
  fetch(req: Request): Promise<Response>      // nâng cấp WebSocket, gắn tag deviceID
  webSocketMessage(ws: WebSocket, data: string | ArrayBuffer): Promise<void>
  webSocketClose(ws: WebSocket): Promise<void>
  // storage: members/<id>, invites/<hash>, queue/<deviceID>/<ts>
}
```

### 2. Data Models

```swift
struct TeamMember: Codable { let id: String; let name: String; let signKey: Data; let agreeKey: Data; let addedBy: String; let ts: Date; let sig: Data; var admin: Bool }
struct Envelope: Codable {
    let id: String; let from: String; let ts: Date
    let kind: Kind                              // text, knock, file
    let nonce: Data; let box: Data              // ChaChaPoly
    let keys: [String: Data]                    // deviceID → khoá tin đã bọc
    let sig: Data                               // Ed25519 trên mọi trường trước
    enum Kind: String, Codable { case text, knock, file }
}
// file: box chứa {name, size, r2Key, fileKey, fileNonce}
```

Gói tin WebSocket (JSON, có trường `v: 1`):

| Gói | Chiều | Nội dung |
|---|---|---|
| `challenge` | S→C | `nonce` ngẫu nhiên |
| `hello` | C→S | `team`, `device`, `sig(nonce)` |
| `presence` | S→C | danh sách deviceID đang online |
| `msg` | C↔S | `Envelope`, `to` (nil = cả team) |
| `ack` | C→S | `id` đã nhận, server xoá khỏi hàng đợi |
| `invite.create` / `invite.join` / `join.request` / `member.add` / `member.remove` | | luồng mời và duyệt |
| `upload.url` | C↔S | xin và nhận URL ký sẵn của R2 |

### 3. Integration Points

- Thẻ: `AlertCenter.shared.post` với `kind: .team`, khoá `team:<msgID>`. Gõ cửa dùng `priority: 2`.
- File: tải từ R2, giải mã ra file tạm rồi gọi `PortalCenter.shared.received(...)` để lưu đúng chỗ và hiện như Portal.
- Rái tóm tắt: nút trên thẻ gọi `RaiAssistant.shared.open(selection:app:pid:)` rồi `send(.summarize)`. Nội dung đã giải mã chỉ gửi tới api.anthropic.com, bằng key của người dùng, khi người dùng bấm.
- Mạng: NWPathMonitor (giống `Portal.swift`) để nối lại khi có mạng.
- Server: `wss://<worker>/team/<teamID>` → Worker chuyển tới Durable Object `idFromName(teamID)`.

### 4. Files Changed

Mới:
- `server/team-link/wrangler.toml`, `package.json`, `tsconfig.json`
- `server/team-link/src/index.ts` (route, nâng cấp WebSocket, URL R2)
- `server/team-link/src/team.ts` (Durable Object)
- `server/team-link/src/protocol.ts` (kiểu gói tin, kiểm tra chữ ký Ed25519 bằng WebCrypto)
- `server/team-link/test/team.test.ts`
- `Sources/Notch/TeamLink.swift`, `TeamCrypto.swift`, `TeamStore.swift`
- `Sources/Notch/TeamCards.swift` (thẻ tin, ô trả lời nhanh, bảng soạn tin, danh sách online)
- `Sources/Notch/TeamSettingsPane.swift` (bật/tắt, URL server, tạo team, mời, duyệt, gỡ máy)
- `scripts/demo-team.sh` (thử bằng WebSocket có sẵn của Node 22+)
- `docs/TEAM-LINK.md` (giao thức và mô hình bảo mật)

Sửa:
- `Sources/Notch/NotchAlerts.swift` (dòng 62: thêm `team` vào `Kind`; dòng 68: thêm `Action.teamMessage(String)`; dòng 94-96: `key` cho `.team`; dòng 147-170: xử lý `.teamMessage` trong `activate()`)
- `Sources/Notch/SettingsWindow.swift` (dòng 28-29: thêm `case team`; dòng 34-97: tiêu đề `L("Team", "Team")`, icon `person.2.fill`, màu; dòng 104-123: `case .team: TeamSettingsPane()`; dòng 126-129: thêm `.team` vào nhóm Tính năng, sau `.portal`)
- `Sources/Notch/main.swift` (dòng 13-20: gọi `TeamLink.shared.sync()` sau vài giây, giống Chirp)
- `CLAUDE.md` (mục Cấu trúc chính: thêm một dòng TeamLink)

Không sửa: `RaiAssistant.swift` (dùng `open` dòng 200 và `send` dòng 292 có sẵn), `PortalLanding.swift` (dùng `received` dòng 34 có sẵn).

## Implementation Plan

1. Bước 1: server tối thiểu (chưa mã hoá, chỉ dev)
   - `wrangler init`, Durable Object `Team`, route `/team/:id`, Hibernation API.
   - Gói `challenge` / `hello` (bước này chấp nhận token dev), `presence`, `msg` chuyển nguyên.
   - `setWebSocketAutoResponse` cho ping/pong.
   - `scripts/demo-team.sh listen|send`: hai client Node gửi nhận được.
   - Chạy `wrangler dev` ở máy, chưa deploy.

2. Bước 2: TeamLink trong Roost + thẻ tin
   - `TeamLink.swift`: kết nối, nhận, nối lại theo NWPathMonitor, ping 5 phút/lần.
   - `.team` trong `NotchAlerts`, thẻ tin và gõ cửa trong `TeamCards.swift`, kiểm tra cả 4 theme (`Theme.isPixel / isCassette / isVanGogh`).
   - Bảng soạn tin và danh sách online trong notch mở.
   - `TeamSettingsPane` bản đầu: bật/tắt, URL server, tên hiển thị.
   - Đo `top -pid` lúc rảnh khi đang kết nối.

3. Bước 3: mã hoá đầu cuối + chữ ký + mời/duyệt
   - `TeamStore`: tạo khoá, lưu Keychain (`io.github.letoan1.roost.team`).
   - `TeamCrypto`: seal/open, chữ ký, vân tay.
   - Server: `hello` kiểm tra chữ ký trên nonce, chỉ nhận máy có bản ghi thành viên, bỏ token dev.
   - Luồng mời: mã 128-bit hiển thị 10 ký tự + vân tay người mời, server lưu hash, hết hạn 24h, dùng một lần. `join.request` tới admin online, admin duyệt trên notch (dùng lại kiểu `PortalPairingPanel`), ký `member.add`.
   - Gỡ máy: admin ký `member.remove`, server đóng socket của máy đó.

4. Bước 4: file, hàng đợi offline, gõ cửa, Rái tóm tắt
   - File: mã hoá trên máy, PUT lên R2 qua URL ký sẵn, gửi `Envelope.file`. R2 tự xoá sau 7 ngày (lifecycle rule).
   - Hàng đợi: Durable Object lưu tin cho máy offline (7 ngày, tối đa 500 tin/máy), gửi khi `hello`, xoá khi `ack`.
   - Gõ cửa: thẻ `priority: 2`, nút trả lời nhanh ("Đang bận", "5 phút nữa", gõ tự do).
   - Nút "Rái tóm tắt" trên thẻ tin dài hơn 600 ký tự.
   - Viết `docs/TEAM-LINK.md`, cập nhật `CLAUDE.md`.

## Testing Strategy

### Unit Tests

Server (`vitest` 4 + `@cloudflare/vitest-plugin`, chạy Durable Object thật trong miniflare):
- `hello` sai chữ ký thì bị đóng.
- Máy không có bản ghi thành viên thì bị đóng.
- `presence` gửi cho mọi máy khi có máy vào hoặc ra.
- `msg` có `to` chỉ tới đúng người nhận, `to` rỗng tới cả team trừ người gửi.
- Máy offline nhận đủ tin trong hàng đợi khi `hello`, `ack` thì xoá.
- Mã mời dùng lần hai bị từ chối, mã quá 24h bị từ chối.
- `member.add` không có chữ ký admin bị từ chối.

Roost: repo chưa có test target. Thêm một self-test debug cho `TeamCrypto` (giống `KaraokeSelfTest.swift`), gỡ trước khi merge nếu không muốn giữ:
- seal rồi open ra đúng nội dung.
- Sửa một byte của `box` thì open lỗi.
- Người không có trong `keys` thì không mở được.
- Chữ ký sai người gửi thì bị từ chối.

### Integration Tests
- `scripts/demo-team.sh` với `wrangler dev`: hai client gửi nhận, một client offline rồi online lại nhận đủ.
- Hai Mac thật (một máy ở mạng 4G): gõ cửa, gửi tin, gửi file 50 MB, rút mạng 1 phút rồi cắm lại.
- `top -pid` khi đã kết nối và rảnh 10 phút: CPU ~0%.

## Observability

### Logging
- Server: `console.log` gồm teamID, deviceID và loại gói. Không log nội dung (đã mã hoá) và không log mã mời.
- Roost: `os_log` subsystem `io.github.letoan1.roost`, category `team`, chỉ ghi trạng thái kết nối.

## Future Considerations

### Potential Enhancements
- Trạng thái "đang họp", "đang tập trung" dạng chỉ xem, mặc định tắt.
- Server bản Go chạy trên K8s công ty, cùng giao thức.
- Nhiều team trên một máy.

### Known Limitations
- Chưa có forward secrecy: lộ khoá riêng của một máy thì đọc được tin cũ còn lưu trên server (tối đa 7 ngày).
- Một tài khoản người dùng nhiều máy thì mỗi máy là một thành viên riêng.
- Team trên 50 máy thì việc bọc khoá cho từng người nhận bắt đầu tốn.

## Dependencies

### Development Dependencies
- Node 22+, `wrangler`, `vitest` 4, `@cloudflare/vitest-plugin` (tên mới của vitest-pool-workers)
- Script thử dùng WebSocket có sẵn của Node, không cần cài thêm
- Tài khoản Cloudflare (gói Workers Paid $5/tháng nếu cần Durable Objects vượt free tier)
- Phía Swift: chỉ CryptoKit, Network, Foundation, không thêm package.

## Security Considerations
- Xác thực: chữ ký Ed25519 trên nonce mỗi lần kết nối, không có mật khẩu hay token dài hạn.
- Phân quyền: chỉ admin thêm và gỡ thành viên, bản ghi có chữ ký nên server không giả được.
- Dữ liệu: mã hoá đầu cuối, server và R2 chỉ giữ bản mã, tự xoá sau 7 ngày.
- Rái tóm tắt gửi nội dung đã giải mã tới api.anthropic.com, nên chỉ chạy khi người dùng bấm.
- Không có hành động từ xa nào trên máy nhận: chỉ hiện thẻ và lưu file. Không chạy lệnh, không duyệt Claude Code.
- Dùng với dữ liệu công ty: hỏi bên bảo mật AntBuddy trước khi đưa nội dung thật lên.

## Rollout Strategy
1. Development: nhánh `team-link` từ `main` (repo này không có `ab-staging`).
2. Testing: `./build.sh install` chạy được, `npm test` trong `server/team-link` xanh, đo CPU.
3. Pull request + review vào `main` (không push thẳng).
4. Staging: Worker riêng `team-link-dev` (`wrangler deploy --env dev`), chỉ 2–3 máy trong team thử.
5. Production: owner tự `wrangler deploy` Worker chính và phát hành bản Roost mới (`scripts/make-dmg.sh`, `bump-cask.sh`). Agent không deploy.
6. Theo dõi 1–2 tuần: log lỗi kết nối trên Cloudflare, phản hồi của team.

## Ghi chú khi làm (lệch so với thiết kế ban đầu)

- Bước 3: chỉ có **một admin là người tạo team** (mời, duyệt, gỡ). Mất máy admin thì team không mời hay duyệt thêm được; cần tạo team mới.
- Bước 3: không tách `TeamStore.swift`; khoá nằm trong `TeamCrypto.swift` (`TeamIdentity`), cấu hình team trong `TeamLink.swift`.
- Bước 3: người xin vào gửi bí mật của mã mời, server chỉ lưu SHA-256 của nó. Server định tuyến tin theo các máy có khoá trong phong bì (không còn trường `to`).
- Bước 3: thẻ có hành động có lớp chặn click trong suốt (`AlertClickShield`), áp dụng cho mọi thẻ, để cú bấm không rơi xuống app bên dưới.
- Bước 4: file nhận được tự lưu vào thư mục của Portal. Hộp chọn file không chặn, notch thu lại trước khi mở hộp.
- Bước 4: đóng màn TeamLink khi bấm ra ngoài thì thu notch trước, màn này chỉ được dọn lúc notch mở lại. Trả bàn phím về app đang dùng bằng một cửa sổ vô hình (`KeyHandoffPanel`) thay vì ẩn rồi hiện cửa sổ notch (áp dụng cho mọi chỗ trả bàn phím, gồm Rái và thẻ Claude Code).
- Sau review: file nhận có cờ quarantine, thẻ file chỉ hiện trong Finder; thẻ tin gom theo người gửi; lỗi không đóng kết nối (`bad_member`, `bad_removal`) không làm client offline; người tạo team gửi lại `create` khi nối lại vẫn vào được; vé upload có `rid`; người bị gỡ rồi duyệt lại được nhận lại nếu bản ghi mới hơn lần gỡ; team tối đa 200 máy; tên hiển thị giới hạn theo UTF-16.
- Script thử là `scripts/demo-team.mjs` (Node, cùng mật mã), `demo-team.sh` chỉ gọi nó.

## References
- `docs/PORTAL.md` (ghép đôi và lưu file, mô hình gần giống)
- Cloudflare Durable Objects: WebSocket Hibernation API
- Apple CryptoKit: `Curve25519`, `ChaChaPoly`, `HKDF`
