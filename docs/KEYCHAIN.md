# Keychain trong Roost

## Vì sao macOS hỏi mật khẩu

Mỗi mục Keychain nhớ app nào được đọc nó. Roost ký bằng chứng chỉ tự ký (không có Team ID của Apple), nên macOS
nhận ra app qua mã băm của chính bản build (cdhash). Build lại hay cập nhật là mã băm đổi, macOS coi như app lạ và
hỏi mật khẩu ở lần đọc đầu tiên của **mỗi mục**. Bản cũ có tới 7 mục riêng (API key Rái, token Chirp, token SePay,
số tài khoản, hai khoá TeamLink, thiết bị Portal), lại có trang Cài đặt đọc key ra để hiện, nên bị hỏi nhiều lần.

## Cách Roost làm bây giờ

- `Keychain` (Sources/Notch/Keychain.swift) gộp mọi bí mật của Roost vào một mục `io.github.letoan1.roost.vault`
  (JSON). Đọc một lần mỗi lần chạy app, giữ trong bộ nhớ. Tối đa một hộp thoại cho mỗi bản mới; chọn
  "Always Allow" thì bản đó không hỏi nữa.
- Lần đầu chạy bản này: đọc các mục cũ (có thể hỏi một lần cho mỗi mục đang có), chép vào kho rồi xoá mục cũ.
- Không đọc lúc mở app trừ khi tính năng đang bật cần (Portal, TeamLink). Các cờ `rai.hasKey`, `chirp.hasToken`,
  `sepay.hasToken` trong UserDefaults cho biết đã có key mà không cần đọc.
  Đọc cờ bằng `Keychain.flag(_:service:)`: chưa có cờ thì đọc kho một lần rồi ghi cờ. Đừng viết
  `cờ ?? Keychain.read(...)`: cờ không bao giờ được ghi nên lần mở nào cũng đọc kho (đã từng chặn main thread 2–4 giây lúc mở app).
- Tính năng đang bật cần bí mật lúc mở app thì đọc ngoài main thread: Portal nạp danh sách thiết bị ở luồng nền rồi mới
  mở cổng; Chirp / TeamLink có `Keychain.prewarm()` (main.swift) nạp kho trước khi chúng cần token.
- Trang Cài đặt không đọc key/token đã lưu ra để hiện: ô nhập để trống ("Dán key mới để thay") kèm nút Xoá.
- Mục "Claude Code-credentials" không phải của Roost: đọc bằng `/usr/bin/security` (đã nằm trong danh sách được phép
  của mục đó), không hỏi. Xem `ClaudeUsageAPI`.
- Mở khoá bằng khuôn mặt (FaceUnlockKit) giữ mục riêng, chỉ đụng tới khi bật tính năng này.
