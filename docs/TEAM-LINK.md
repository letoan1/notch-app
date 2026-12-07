# TeamLink

Notch nói chuyện với notch qua Internet cho cả team: gõ cửa, gửi tin, gửi file, xem ai online. Tin và file được mã hoá đầu cuối; server relay chỉ chuyển gói. Máy nhận chỉ hiện thẻ và lưu file, không chạy lệnh, không duyệt quyền Claude Code.

Plan và lý do thiết kế: `plans/team-link.md`.

## Dùng

- **Tạo team:** Cài đặt › TeamLink › Tạo team mới, chọn server và nhập mã team. Máy này thành admin.
  - **Dùng thử:** server chung của Roost (`wss://roost-team-link.toan-le.workers.dev`). Team mới chạy 14 ngày, tối đa 5 máy, 100 MB và 30 file mỗi ngày. Hết hạn thì máy không vào được team nữa; team tạo trước khi có dùng thử không bị giới hạn.
  - **Server riêng:** dán địa chỉ `wss://…`, hoặc để Roost dựng giúp: nhập Account ID và API token Cloudflare (quyền Workers Scripts: Edit, Workers R2 Storage: Edit) rồi bấm Dựng server. Roost tạo bucket R2 (file tự xoá sau 7 ngày), tải worker đóng gói sẵn trong app, bật địa chỉ workers.dev. Token chỉ dùng cho lần dựng đó, không lưu. Không giới hạn ngày hay số máy.
- **Mời:** admin bấm Tạo mã mời và có thể gửi cùng chuỗi `roost-team:…` cho nhiều người. Mã hết hạn sau 24 giờ. Mã tạo trước khi cập nhật relay vẫn dùng một lần.
- **Vào team:** dán mã vào Cài đặt › TeamLink › Vào team bằng mã mời. Notch hiện vân tay của máy; đọc cho admin.
- **Duyệt:** admin thấy thẻ "X muốn vào team" kèm vân tay, đối chiếu rồi bấm Duyệt (trên notch hoặc trong Cài đặt).
- **Gửi:** mở màn TeamLink (nút TeamLink trong Bố cục notch, hoặc bấm vào thẻ tin). Chọn "Cả team" hoặc một người, gõ rồi Enter. Nút kẹp giấy gửi file (tối đa 90 MB). Chọn một người thì có nút gõ cửa: thẻ vàng nổi hơn, ở 20 giây, người nhận có nút trả lời nhanh.
- **Trạng thái cạnh tên.** Khi hai máy online và relay hỗ trợ gói tạm thời, Roost ưu tiên phiên tập trung đang chạy, rồi đến cuộc họp có link trong Lịch, rồi đến lượt Claude Code đang chạy. Chỉ loại hoạt động và giờ kết thúc được chia sẻ. Với bộ hook cũ, bấm cài hook lại để nhận trạng thái ngay khi gửi prompt. Khi đồng đội tập trung, bấm gõ cửa sẽ hỏi lại.
- **Thả file.** Kéo file từ Finder vào tên người nhận. Từ Tray, kéo file qua chữ TeamLink trên hàng tab để mở danh sách rồi thả lên tên. Thả lên **Cả team** để gửi chung.
- **Đã xem và cảm xúc.** Khi dòng tin xuất hiện trong vùng chat, máy nhận gửi biên nhận mã hoá cho tác giả. Bấm nút mặt cười cạnh giờ của tin nhận để chọn hoặc đổi emoji. Di chuột lên **Đã xem** để biết ai đã đọc. Với tin mới, cảm xúc được gửi tới các thành viên ban đầu của cuộc trò chuyện. Với tin cũ thiếu danh sách người nhận, emoji được gửi cho tác giả.
- **Tắt tiếng.** Trong Cài đặt › TeamLink › Thông báo, chọn Cả team hoặc cuộc trò chuyện riêng, rồi chọn một giờ hoặc đến đầu ngày mai theo giờ của máy. Có thể cho phép lời gõ cửa hiện thẻ trong thời gian tắt tiếng.
- **Lịch sử trên Mac:** Roost lưu mã hoá 500 dòng gần nhất của các cuộc trò chuyện trên máy, từ khi dùng bản hỗ trợ lịch sử. Mở lại Roost vẫn xem được lịch sử, kể cả khi mất mạng.
- **Lịch sử cho người mới:** admin có thể bật **Chia sẻ lịch sử với người mới** trong Cài đặt › TeamLink. Khi admin duyệt, Roost gửi tối đa 100 tin chữ gần đây trong **Cả team** mà Mac admin có, trong giới hạn một gói mã hoá. Tin riêng, file và lời gõ cửa không đi cùng. Cả máy admin lẫn máy mới cần bản Roost hỗ trợ lịch sử.
- **@Rái cho thành viên chưa có key.** Admin nhập key ở Cài đặt › Rái rồi bật **Cho thành viên hỏi @Rái** ở Cài đặt › TeamLink. Khi Mac admin online, thành viên có thể hỏi trong **Cả team** hoặc trong chat riêng với admin. Chỉ câu hỏi được gửi mã hoá tới Mac admin, nơi gọi Anthropic bằng key của admin. Máy người hỏi nhận kết quả rồi đăng lại vào đúng cuộc trò chuyện. Key luôn nằm trên Mac admin. Cả hai máy cần bản Roost hỗ trợ tính năng này.
- **Nhắc thành viên.** Gõ @ và một phần tên, dùng ←/→ hoặc ↑/↓ để chọn, Tab để chèn rồi Enter để gửi. Trong chat riêng chỉ gợi ý @Rái. Trong Cả team, người được nhắc thấy dấu @ trên tin nhắn. Thông báo vẫn tôn trọng cài đặt tắt tiếng.
- **Hỏi @Rái bằng key cá nhân.** Gõ @ rồi chọn @Rái trong chat riêng hoặc Cả team. Mac người hỏi dùng API key và mô hình Rái của họ để gửi câu hỏi tới api.anthropic.com khi bạn nhấn Enter để gửi. Mặc định chỉ gửi câu hỏi. Mỗi lượt có thể chọn gửi kèm tối đa 20 tin chữ gần nhất của chính cuộc trò chuyện đó. Câu hỏi và câu trả lời hoàn chỉnh được gửi qua TeamLink dưới dạng mã hoá. Người nhận thấy nhãn “Rái trả lời” kèm tên người hỏi.
- **Tra thông tin mới.** Khi hỏi ngày ra mắt, lịch hoặc sự kiện mới, @Rái có thể dùng công cụ tìm kiếm của Anthropic, ưu tiên nguồn chính thức và hiện liên kết được trích dẫn dưới câu trả lời. Cần bật web search trong tổ chức Anthropic của key đang dùng.
- **Tin dài** (trên 600 ký tự) có nút "Rái tóm tắt": gửi nội dung đã giải mã tới api.anthropic.com bằng key Rái của bạn, chỉ khi bấm.
- **File nhận** lưu vào thư mục của Portal (mặc định Downloads), có cờ quarantine như file tải từ trình duyệt (mở file chạy được thì macOS hỏi trước). Thẻ bấm vào chỉ hiện file trong Finder, không tự mở.
- **Thẻ tin** gom theo người gửi: tin mới của cùng một người thay thẻ cũ, nên vào lại sau thời gian offline không bị hàng loạt thẻ.
- **Gỡ:** admin bấm Gỡ cạnh thành viên. **Rời team:** xoá team khỏi máy này (khoá máy giữ nguyên).

## Mô hình bảo mật

- Mỗi máy có hai khoá trong Keychain: Ed25519 để ký (`io.github.letoan1.roost.team.sign`), X25519 để bọc khoá (`…team.agree`). Khoá riêng không rời máy.
- Mã máy = 16 hex đầu của SHA-256(khoá ký công khai). Vân tay = 8 ký tự đầu của mã máy.
- Admin là người tạo team (một admin duy nhất). Mỗi thành viên là một bản ghi do admin ký; người tạo tự ký bản ghi của mình. Máy khách ghim mã máy admin (lúc tạo, hoặc từ mã mời) và bỏ mọi bản ghi không có chữ ký hợp lệ của admin, nên server không chèn được khoá lạ để đọc tin.
- Mỗi tin: khoá ngẫu nhiên 256 bit, nội dung mã hoá ChaChaPoly (AAD gồm team, id, người gửi). Khoá tin bọc riêng cho từng người nhận bằng X25519 + HKDF-SHA256. Cả phong bì ký Ed25519.
- File: mã hoá ChaChaPoly bằng khoá riêng, bản mã lên R2; khoá file nằm trong tin đã mã hoá. Mã file 128 bit ngẫu nhiên.
- Server thấy: khoá công khai, tên hiển thị, ai online, ai gửi cho ai, kích thước và thời điểm. Không thấy nội dung tin, tên file hay nội dung file.
- Chưa có forward secrecy: lộ khoá riêng của một máy thì đọc được tin còn trong hàng đợi và file còn trên R2 (tối đa 7 ngày).
- Mất máy admin thì không mời, duyệt hay gỡ được nữa; phải tạo team mới.
- Một team tối đa 200 máy (giới hạn người nhận trong một phong bì).
- Server không kiểm soát ai được tạo team: ai biết URL server đều tạo được team mới (không đọc được team của người khác). Để người lạ không làm đầy R2 của bạn, tải file có hạn mức mỗi ngày (UTC): mỗi team 1 GB và 200 file, toàn server 5 GB. Đổi trong `[vars]` của `wrangler.toml` (`TEAM_DAILY_UPLOAD_MB`, `TEAM_DAILY_UPLOADS`, `GLOBAL_DAILY_UPLOAD_MB`) rồi deploy lại. Vượt hạn mức thì Roost báo trên dòng file, tin nhắn chữ vẫn chạy.

## Giao thức

WebSocket `wss://<server>/team/<team>`, mỗi gói là JSON có `"v": 1`. Client gửi chuỗi `"ping"` 5 phút một lần, server trả `"pong"` mà không đánh thức Durable Object.

Chuỗi được ký (các trường nối bằng `\n`):

| Tên | Trường |
|---|---|
| hello | `roost-hello-v1`, team, nonce |
| thành viên | `roost-member-v1`, team, device, name, sign, agree, by, ts |
| gỡ | `roost-remove-v1`, team, device, ts |
| phong bì | `roost-msg-v1`, team, id, from, ts, box, các `device:khoá` sắp theo device nối bằng `,` |

Bọc khoá: HKDF-SHA256(X25519(của mình, của người kia)), salt = id, info = `roost-wrap-v1\nteam\nfrom\nto`, 32 byte. ChaChaPoly dạng combined (nonce 12 + bản mã + tag 16), giống CryptoKit.

| Gói | Chiều | Nội dung |
|---|---|---|
| `challenge` | S→C | `nonce` |
| `hello` | C→S | `device`, `sign`, `sig`; tạo team thêm `create` (bản ghi tự ký); xin vào thêm `join {name, agree}` và `invite` (bí mật trong mã mời, lần đầu) |
| `welcome` / `pending` | S→C | đã vào / đang chờ admin duyệt |
| `members` | S→C | danh sách bản ghi thành viên |
| `presence` | S→C | `online`: mã máy đang online |
| `msg` | C↔S | `env {id, from, ts, box, keys, sig}`; server chuyển tới máy có trong `keys`, máy offline thì giữ lại |
| `sent` | S→C | `delivered`, `queued` |
| `ack` | C→S | `id` đã nhận (xoá khỏi hàng đợi) |
| `invite.create` → `invite.ok` | admin | `hash` = SHA-256(bí mật), `exp` |
| `join.request` | S→admin | máy xin vào, kèm khoá |
| `member.add` / `join.deny` / `member.remove` | admin | bản ghi do admin ký / từ chối / gỡ có chữ ký |
| `removed` | S→C | bản gỡ có chữ ký admin |
| `upload.request` → `upload.ticket` | C↔S | xin vé tải file (`size`, `rid`): `blob`, `token` (một lần, 10 phút), trả lại `rid`; vượt hạn mức thì `error` `quota_team` / `quota_server` kèm `rid` |

Nội dung tin sau khi giải mã: `{"text": "…"}`, gõ cửa thêm `"knock": true`, file là `{"file": {"name", "size", "blob", "key"}}`. Trường `"direct"` là `true` cho tin riêng và `false` cho cả team, kể cả khi team chỉ có hai máy. Với tin cũ thiếu trường này, app nhận diện lời gõ cửa và suy ra tin riêng nếu phong bì có một người nhận trong team từ ba máy.

Lịch sử chia sẻ là gói `msg` có nội dung mã hoá `{"history": […]}` với các bản sao tin chữ do admin xác nhận. Chỉ máy vừa được admin duyệt có khoá mở gói. App chỉ nhập các bản sao đã xác thực từ máy admin, bỏ tin trùng và ghi nguồn chia sẻ trong khung chat.

File: `PUT https://<server>/blob/<team>/<blob>?t=<token>` (body là bản mã), `GET https://<server>/blob/<team>/<blob>`.

## Server

`server/team-link`: Cloudflare Workers + Durable Objects (mỗi team một object) + R2.

```bash
cd server/team-link && npm install
npm test          # vitest, chạy Durable Object thật trong miniflare
npm run dev       # ws://localhost:8787
```

Thử bằng máy giả chạy Node (cùng mật mã): `scripts/demo-team.sh` (chạy không tham số để xem lệnh). Khoá máy giả lưu ở `~/.roost-team-demo/`.

## Dựng server riêng trên Cloudflare

Cách nhanh nhất là nút **Dựng server** trong Cài đặt › TeamLink (xem phần Dùng). Các bước dưới đây dành cho ai muốn tự deploy bằng wrangler.

Server mặc định không giới hạn. Server dùng thử chung của Roost deploy bằng `npm run deploy:trial` (thêm các biến `TRIAL_DAYS`, `TRIAL_MAX_MEMBERS`, `TRIAL_DAILY_UPLOAD_MB`, `TRIAL_DAILY_UPLOADS`). Sửa server thì chạy `npm run bundle` để cập nhật `Resources/TeamLink/index.js`, bản app dùng khi dựng giúp người dùng.

Một server dùng được cho nhiều team. Cần tài khoản Cloudflare (gói Free đủ cho team nhỏ: Workers, Durable Objects lưu bằng SQLite, R2 có 10 GB miễn phí). Cloudflare có thể yêu cầu thêm phương thức thanh toán khi bật R2 lần đầu, dù dùng trong hạn mức miễn phí.

1. Cài và đăng nhập (mở trình duyệt để cấp quyền cho wrangler):
   ```bash
   cd server/team-link && npm install
   npx wrangler login
   ```
2. Tạo bucket chứa file đã mã hoá, và quy tắc tự xoá sau 7 ngày:
   ```bash
   npx wrangler r2 bucket create roost-team-link-blobs
   npx wrangler r2 bucket lifecycle add roost-team-link-blobs expire-7d --expire-days 7
   ```
   Đổi tên bucket thì sửa `bucket_name` trong `wrangler.toml` cho khớp.
3. Chạy test rồi deploy:
   ```bash
   npm test
   npx wrangler deploy
   ```
   Lệnh in ra địa chỉ dạng `https://roost-team-link.<tên-tài-khoản>.workers.dev`.
4. Kiểm tra: `curl https://roost-team-link.<tên-tài-khoản>.workers.dev/health` trả `ok`.
5. Trong Roost: Cài đặt › TeamLink › Tạo team mới, Server là `wss://roost-team-link.<tên-tài-khoản>.workers.dev` (đổi `https` thành `wss`), đặt mã team, bấm Tạo. Rồi Tạo mã mời gửi cho đồng đội.

Tuỳ chọn:
- **Tên miền riêng** (ví dụ `wss://team.example.com`): Cloudflare dashboard › Workers & Pages › roost-team-link › Settings › Domains & Routes › Add Custom Domain (tên miền phải đang dùng DNS của Cloudflare).
- **Xem log:** `npx wrangler tail`. Chỉ có các request (đường dẫn, mã trạng thái); nội dung tin và file đã mã hoá, server không đọc được.
- **Cập nhật server:** kéo code mới, `npm test`, `npx wrangler deploy`. Durable Object giữ nguyên dữ liệu team.
- **Xoá hết:** `npx wrangler delete` rồi xoá bucket R2 trong dashboard.

Hàng đợi offline: 7 ngày, tối đa 500 tin mỗi máy.
