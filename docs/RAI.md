# Rái làm trợ lý

Rái (linh thú của Chirp) trả lời ngay trong notch: hỏi tự do, hoặc tóm tắt / dịch Anh Việt / viết lại đoạn văn đang chọn ở app khác.

## Dùng

- Chọn một đoạn văn ở app bất kỳ, bấm phím tắt (mặc định ⌃⌥R, đổi trong Cài đặt › Trợ lý Rái). Notch mở, ô hỏi có sẵn focus, đoạn chọn hiện thành một dòng phía trên.
- Gõ câu hỏi rồi Enter, hoặc bấm Tóm tắt / Dịch Anh Việt / Viết lại. Không có đoạn chọn thì ba nút này làm việc trên chữ vừa gõ.
- Trả lời xong: Chép, Thay đoạn chọn (dán đè lên đoạn đã chọn bằng ⌘V), Mới. Gõ tiếp để hỏi thêm trong cùng cuộc trò chuyện; các lượt trước nằm mờ phía trên, kéo lên để đọc lại.
- Esc, bấm phím tắt lần nữa, hoặc bấm sang app khác để đóng. Câu đang trả lời vẫn chạy tiếp: xong thì có thẻ "Rái trả lời xong", bấm vào mở lại đúng chỗ. Nút Rái trên thanh công cụ notch (Bố cục notch) cũng mở lại cuộc trò chuyện đang có.
- Thay đoạn chọn chỉ dán khi app gốc còn ở phía trước; không thì câu trả lời nằm trong clipboard và notch báo "chưa dán".

## Tra nhanh

- Chọn một từ, cụm từ hay thuật ngữ rồi bấm phím tắt tra nhanh (mặc định ⌃⌥D, đổi trong Cài đặt › Trợ lý Rái). Notch không mở: một thẻ thả xuống dưới notch, hiện "Rái đang tra…" rồi nghĩa ngắn (tối đa khoảng 40 chữ), tự tắt sau 10 giây, rê chuột lên thì giữ.
- Bấm vào thẻ: mở Rái trong notch với từ đó làm đoạn chọn để hỏi kỹ hơn.
- Thiếu key, thiếu quyền Trợ năng hoặc chưa chọn chữ thì có thẻ vàng báo lý do.
- `RaiLookup` (Sources/Notch/RaiLookup.swift): luôn dùng Haiku 5.5, không stream, gửi kèm tên app làm gợi ý lĩnh vực; chỉ gửi 600 ký tự đầu. Thẻ là `NotchAlert` loại `.lookup` (cao 112), chữ đọc thẳng từ `RaiLookup` nên đổi nội dung mà thẻ không thả lại; có nghĩa xong thì đăng lại cùng khoá để đếm lại thời gian. Phím tắt `HotKey(id: 5)`.
- Notch đang mở thì thẻ chờ tới khi notch thu lại (như mọi thẻ thông báo).

## Cách chạy

- `RaiAssistant` (Sources/Notch/RaiAssistant.swift): gọi `POST https://api.anthropic.com/v1/messages` có `stream: true`, đọc SSE bằng `URLSession.bytes`. Mô hình mặc định `claude-opus-5-5`, `effort: low` cho nhanh; chọn Sonnet 5.5 / Haiku 5.5 trong Cài đặt. Opus/Sonnet bật `fallbacks: "default"` (beta `server-side-fallback-2026-07-01`).
- API key người dùng nhập, lưu Keychain (`io.github.letoan1.roost.anthropic`), chỉ gửi tới api.anthropic.com. Cờ `rai.hasKey` trong UserDefaults để lúc khởi động không đọc Keychain.
- Lịch sử hội thoại chỉ nối thêm: lượt của Claude được gửi lại nguyên các khối (cả `thinking` + chữ ký) để kiểm tra lịch sử của mô hình 5.5 không báo lỗi. Lượt lỗi / bị từ chối thì bỏ câu hỏi khỏi lịch sử.
- Lấy đoạn chọn (`SelectionGrabber`): đọc `kAXSelectedTextAttribute` của phần tử đang focus; không được (trình duyệt, Electron) thì gửi ⌘C, đọc clipboard rồi trả clipboard cũ. Cả hai cần quyền Trợ năng; thiếu quyền thì vẫn gõ hỏi được.
- Bàn phím: `NotchPanel` chỉ nhận key khi Rái mở (cùng cơ chế với ô "Khác…" của câu hỏi Claude), không tự giành lại key nếu người dùng bấm sang app khác; mất key thì Rái đóng, nhưng không huỷ request đang chạy (chỉ "Mới" hoặc đoạn chọn mới mới huỷ).
- CPU: không timer, không chạy nền. Khi Rái mở, notch giữ nguyên, bỏ cả poll chuột 30 Hz; mạng chỉ chạy lúc đang hỏi.
- Phím tắt Carbon có `id` riêng (`HotKey(id: 2)`), handler kiểm tra id nên không đụng phím mở notch.
