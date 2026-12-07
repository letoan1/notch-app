# Thống kê ẩn danh

Roost gửi tối đa một ping mỗi ngày (theo giờ UTC) để biết có bao nhiêu người dùng, tính năng nào được dùng và bản nào hay lỗi. Tính năng bật sẵn và tắt được ở **Cài đặt › Chung › Thống kê ẩn danh**. Nút **Dữ liệu sẽ gửi** hiện nguyên văn ping kế tiếp. Màn hướng dẫn lúc mở app lần đầu cũng có công tắc này.

## Gửi đi những gì

```json
{
  "v": 1,
  "install": "0b6f3c1e-8a2d-4c5e-9f10-1234567890ab",
  "first": "2026-12-07",
  "ver": "1.7.0", "os": "26.1", "arch": "arm64", "lang": "vi", "theme": "cassette",
  "features": ["tab_media", "tab_ai", "lyrics", "claude_hook", "live_activity", "teamlink_trial"],
  "counts": { "notch_open": 41, "permission": 6, "claude_turn": 12, "team_message": 3 },
  "crashes": 0, "unclean": 1
}
```

| Trường | Ý nghĩa |
| --- | --- |
| `install` | UUID ngẫu nhiên tạo lần đầu, lưu trong UserDefaults. Không suy ra từ máy, tài khoản hay địa chỉ mạng. |
| `first` | Ngày tạo mã cài đặt, dùng để tính giữ chân (D1, D7, D30). |
| `ver`, `os`, `arch`, `lang`, `theme` | Phiên bản Roost, macOS (chính.phụ), chip, ngôn ngữ của Roost, giao diện. |
| `features` | Tên các tính năng đang bật: tab, lời bài hát, thú cưng, mèo trên bàn phím, Live Activity, TeamLink (server dùng thử hay riêng), Portal, Chirp, Rái (đã có key), theo dõi PR, ảnh chụp vào khay, mức dùng Claude, hook Claude Code, có thư mục `~/.codex`. |
| `counts` | Số lần dùng từ ping trước: mở notch, thẻ quyền và câu hỏi của Claude, lượt Claude / Codex xong, Live Activity, `roost push`, file vào khay, tin / gõ cửa / file TeamLink, hỏi Rái, tra nhanh. |
| `crashes` | Số file crash mới của Roost trong `~/Library/Logs/DiagnosticReports` (chỉ đếm, không gửi nội dung). |
| `unclean` | Số lần lần chạy trước không thoát bình thường (crash, Force Quit, mất điện). |

Không gửi: nội dung tin nhắn, tên bài hát, câu hỏi, tên file, đường dẫn, tên máy, tên người, email, địa chỉ IP. Với hook Claude Code, Roost chỉ kiểm `~/.claude/settings.json` có chữ `roost-hook` hay không. Server không lưu IP, quốc gia hay user agent: bảng D1 chỉ có đúng các cột ở trên, cộng ngày nhận.

## Khi nào gửi

Không có timer. Roost kiểm "hôm nay đã gửi chưa" lúc mở app (sau 12 giây, để kịp đếm crash), lúc máy thức dậy và mỗi lần mở notch. Gửi lỗi thì thử lại ở lần kích hoạt sau, không quá một lần mỗi giờ. Bộ đếm chỉ trừ phần đã gửi thành công. Tắt công tắc thì xoá bộ đếm và không gửi gì nữa. Chế độ chụp giao diện (`ROOST_SNAPSHOT_DIR`) và `ROOST_NO_STATS=1` cũng không gửi. `ROOST_STATS_URL` đổi địa chỉ nhận (để thử với `wrangler dev`).

## Server

`server/stats`: Cloudflare Worker `roost-stats` + D1 `roost-stats`, một dòng cho mỗi máy mỗi ngày (máy gửi lại trong ngày thì ghi đè). `POST /v1/ping` kiểm từng trường (`parsePing`), sai là bỏ cả ping. Không có endpoint đọc: chỉ chủ tài khoản Cloudflare xem được, qua wrangler.

Dựng lần đầu:

```bash
cd server/stats
npx wrangler d1 create roost-stats        # chép database_id vào wrangler.toml
npm run migrate
npm run deploy
```

Thử cục bộ: `npx wrangler d1 migrations apply roost-stats --local`, `npx wrangler dev --port 8799`, rồi mở Roost với `ROOST_STATS_URL=http://127.0.0.1:8799/v1/ping`.

## Xem số

```bash
scripts/stats.sh                  # người dùng theo ngày, DAU/WAU/MAU, phiên bản, macOS, chip, ngôn ngữ, giao diện,
                                  # tính năng, lượt dùng, crash theo phiên bản, giữ chân D1/D7/D30 và theo tuần cài
scripts/stats.sh sql "SELECT ..." # câu SQL tuỳ ý
```

Giữ chân ngày N = trong các máy cài từ N ngày trước trở lên, tỷ lệ còn gửi ping vào ngày thứ N trở đi. Roost chạy nền nên máy nào còn mở app là còn ping.

## Thêm một chỉ số

1. App: thêm case vào `Stats.Event` (tên chữ thường, `_`) và gọi `Stats.shared.bump(.x)` ở chỗ dùng; hoặc thêm tên vào `features()`.
2. Server không cần sửa nếu chỉ thêm tên mới trong `counts` / `features` (tối đa 48 mục, tên khớp `^[a-z][a-z0-9_.]{0,31}$`). Thêm trường mới thì sửa `parsePing`, migration và test.
3. Cập nhật bảng ở trên, README và bảng quyền riêng tư trên site (`site/src/privacy.*.html`).
