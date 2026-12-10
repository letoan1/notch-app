# Rái làm trợ lý

Rái (linh thú của Chirp) trả lời ngay trong notch: hỏi tự do, hoặc tóm tắt / dịch Anh Việt / viết lại đoạn văn đang chọn ở app khác.

## Dùng

- Chọn một đoạn văn ở app bất kỳ, bấm phím tắt (mặc định ⌃⌥R, đổi trong Cài đặt › Trợ lý Rái). Notch mở, ô hỏi có sẵn focus, đoạn chọn hiện thành một dòng phía trên.
- Gõ câu hỏi rồi Enter, hoặc bấm Tóm tắt / Dịch Anh Việt / Viết lại. Không có đoạn chọn thì ba nút này làm việc trên chữ vừa gõ.
- Trả lời xong: Chép, Thay đoạn chọn (dán đè lên đoạn đã chọn bằng ⌘V), Mới. Gõ tiếp để hỏi thêm trong cùng cuộc trò chuyện; các lượt trước nằm mờ phía trên, kéo lên để đọc lại.
- Esc, bấm phím tắt lần nữa, hoặc bấm sang app khác để đóng. Câu đang trả lời vẫn chạy tiếp: xong thì có thẻ "Rái trả lời xong", bấm vào mở lại đúng chỗ. Nút Rái trên thanh công cụ notch (Bố cục notch) cũng mở lại cuộc trò chuyện đang có.
- Thay đoạn chọn chỉ dán khi app gốc còn ở phía trước; không thì câu trả lời nằm trong clipboard và notch báo "chưa dán".

## Kỹ năng tự tạo

Nút dưới ô hỏi không còn cố định: mỗi nút là một kỹ năng (tên, icon, lời dặn, mô hình riêng tuỳ chọn), sửa ở Cài đặt › Trợ lý Rái › Kỹ năng của Rái. Mặc định có Tóm tắt, Dịch Anh Việt, Viết lại, Soạn trả lời, Trả lời khách, Nói gọn lại, Từ chối khéo, Giải thích (bản mới thêm kỹ năng mặc định thì tự nối vào cuối danh sách, mỗi cái một lần, theo `rai.skills.offered`); xoá hoặc sửa thoải mái, "Khôi phục mặc định" để lấy lại.

- Kỹ năng áp lên đoạn đang chọn; không có đoạn chọn thì lên chữ vừa gõ. Có cả hai thì chữ gõ là lời dặn thêm.
- Lời dặn gửi kèm đoạn văn trong thẻ `<text>`; system prompt của Rái giữ nguyên.
- Kỹ năng có mô hình riêng thì cả cuộc trò chuyện đó dùng mô hình ấy; đổi sang kỹ năng khác mô hình thì bắt đầu lượt mới (khối thinking không dùng chéo mô hình).
- Lưu ở UserDefaults `rai.skills.v1` (JSON). Thẻ "Tóm tắt" trong TeamLink vẫn dùng việc tóm tắt có sẵn, không theo kỹ năng.

## Trí nhớ

Rái nhớ những điều bạn dặn để dùng lại sau, kể cả khi đã đóng notch hay khởi động lại app.

- Gõ `nhớ: …` (hoặc `remember: …`) trong ô hỏi để lưu, `quên: …` (`forget: …`) để xoá các ghi chú chứa cụm từ đó (không phân biệt dấu). Hai lệnh này chạy trên máy, không gọi API.
- **Rái tự ghi nhớ** (Cài đặt › Trợ lý Rái › Rái nhớ, mặc định bật): system prompt dặn Claude thêm `<remember>…</remember>` ở cuối câu trả lời khi bạn kể điều đáng nhớ lâu (sở thích, tên người, hạn chót, đồ để ở đâu); không bao giờ cho mật khẩu, key, số thẻ. App cắt thẻ đó khỏi phần hiện ra (cả khi đang stream), lưu lại và hiện dòng "Rái đã nhớ: …" dưới câu trả lời.
- Gửi kèm: khối `<memory>` trong system prompt của lượt đầu mỗi cuộc trò chuyện (kèm ngày hôm nay). Dưới 25 ghi chú và 3.000 ký tự thì gửi hết; nhiều hơn thì chỉ gửi tối đa 15 ghi chú có từ trùng với câu hỏi (bỏ dấu, bỏ từ quá phổ biến), ưu tiên trùng nhiều rồi mới hơn. Kỹ năng và trò chuyện trong nhà Rái cũng dùng trí nhớ này.
- Lưu ở `~/Library/Application Support/Roost/rai-memory.json`, tối đa 300 ghi chú, mỗi ghi chú 400 ký tự, trùng (sau khi bỏ dấu) thì không lưu lại. Xem, thêm, xoá từng cái hoặc xoá hết ở Cài đặt.

## Rái chủ động nhắc

`RaiNudges` (Cài đặt › Trợ lý Rái › Rái chủ động nhắc, ba công tắc, mặc định bật). Không có timer chạy đều: chạy theo mở khoá (`com.apple.screenIsUnlocked`), thức máy, mở app, lịch đổi, Claude Code xin quyền, mức dùng cập nhật, cộng một mốc hẹn một lần trước cuộc họp kế tiếp.

- **Tóm tắt đầu ngày** (cần API key, Haiku): lần mở máy / mở khoá đầu tiên trong ngày từ 5 tới 12 giờ, 4 giây sau khi mở. Gửi lịch hôm nay và các ghi chú trí nhớ liên quan; không có sự kiện lẫn ghi chú thì không gọi. Thẻ hiện câu đầu; bấm vào mở Rái với bản đầy đủ đặt sẵn thành một lượt hỏi đáp (`RaiAssistant.seed`) để hỏi tiếp. Mỗi ngày một lần (`rai.nudge.briefDay`, đánh dấu trước khi gọi nên lỗi mạng thì bỏ qua hôm đó). Không đè khi đang mở Rái.
- **Sắp họp mà Claude Code còn chờ**: 5 phút trước sự kiện có giờ hôm nay, nếu còn yêu cầu xin quyền / câu hỏi đang chờ thì hiện thẻ ưu tiên 2 (hiện cả khi toàn màn hình), bấm mở notch. Yêu cầu tới trong 5 phút đó cũng kích hoạt. Mỗi cuộc họp một lần.
- **Mức dùng sắp chạm trần**: giới hạn 5 giờ từ 85% (tuần từ 90%), dưới 100%, còn hơn 15 phút mới đặt lại: báo một lần mỗi kỳ đặt lại (`rai.nudge.usageSeen`).

## Tra nhanh

- Chọn một từ, cụm từ hay thuật ngữ rồi bấm phím tắt tra nhanh (mặc định ⌃⌥D, đổi trong Cài đặt › Trợ lý Rái). Notch không mở: một thẻ thả xuống dưới notch, hiện "Rái đang tra…" rồi nghĩa ngắn (tối đa khoảng 40 chữ), tự tắt sau 10 giây, rê chuột lên thì giữ.
- Bấm vào thẻ: mở Rái trong notch với từ đó làm đoạn chọn để hỏi kỹ hơn.
- Thiếu key, thiếu quyền Trợ năng hoặc chưa chọn chữ thì có thẻ vàng báo lý do.
- `RaiLookup` (Sources/Notch/RaiLookup.swift): luôn dùng Haiku 5.5, không stream, gửi kèm tên app làm gợi ý lĩnh vực; chỉ gửi 600 ký tự đầu. Thẻ là `NotchAlert` loại `.lookup` (cao 112), chữ đọc thẳng từ `RaiLookup` nên đổi nội dung mà thẻ không thả lại; có nghĩa xong thì đăng lại cùng khoá để đếm lại thời gian. Phím tắt `HotKey(id: 5)`.
- Notch đang mở thì thẻ chờ tới khi notch thu lại (như mọi thẻ thông báo).

## Tìm trên mạng

- Bật mặc định (Cài đặt › Trợ lý Rái › Tìm trên mạng, khoá `rai.webSearch`). Mỗi request gửi thêm hai công cụ phía máy chủ Anthropic: `web_search` (tối đa 5 lần mỗi lượt) và `web_fetch` (tối đa 3 trang, 20.000 token mỗi trang). Opus/Sonnet 5.5 dùng bản `_20260209` (lọc động), Haiku 5.5 dùng bản cơ bản `web_search_20250305` / `web_fetch_20250910`.
- Không gửi `user_location`: web search không nhận mã quốc gia VN (lỗi 400 "Country code VN is not supported"). System prompt có ngày hôm nay để Rái biết khi nào nên tìm.
- Trên notch: dòng "Đang tìm: …" khi máy chủ đang tìm, các tên miền được dẫn hiện thành nút "Nguồn" dưới câu trả lời (lấy từ `citations_delta`).
- `stop_reason: pause_turn`: gửi lại khối đã nhận làm lượt assistant để máy chủ chạy tiếp (tối đa 4 vòng). Lịch sử giữ nguyên `server_tool_use` / `web_search_tool_result` để hỏi tiếp hợp lệ.
- Chi phí: khoảng 10 USD mỗi 1.000 lần tìm cộng token đọc kết quả. Tổ chức tắt web search trong Console thì API báo lỗi, Rái hiện nguyên thông báo đó.

## Rái làm thú cưng (kiểu Tamagotchi)

- Bật: Cài đặt › Thú cưng, bấm thẻ "Rái" (dùng được với mọi theme), hoặc nút "Bật" ở Cài đặt › Trợ lý Rái khi đã có key.
- Ba chỉ số 0–100 (`RaiCare`): No giảm 5/giờ (đang ngủ 2/giờ); Vui giảm 4/giờ, có nhạc thì tăng 2/giờ; Sức giảm 3/giờ, máy rảnh (không chạm chuột / bàn phím hơn 2 phút) thì tăng 6/giờ, Rái được ru ngủ thì tăng 25/giờ và tự dậy khi đầy. Lúc app tắt hay không dùng Rái chỉ trừ cơ bản, tối đa tính 12 giờ.
- Không timer riêng: `NotchController.updatePet` (sự kiện chuột + nhịp 30 giây sẵn có) gọi `RaiCare.refresh`, tối đa 5 giây một lần. Chỉ phát thay đổi khi số đã làm tròn đổi, lưu ở `rai.care.v1`.
- Cá: mỗi lượt Claude Code xong (hook Stop) được 1 con, tối đa 8 con mỗi ngày; mỗi ngày đầu tiên được 3 con và 20 kinh nghiệm.
- Nhà của Rái (`RaiHomeView`, bấm vào Rái trên hàng tab của notch mở; bấm lần nữa thì đóng): câu Rái nói, ba thanh chỉ số, nút Cho ăn (1 cá: No +25), Chơi (Vui +20, Sức −12, No −5; cần Sức ≥ 15), Ru ngủ / Đánh thức. Có key thì trò chuyện: Haiku, mỗi lần một lượt mới, gửi kèm chỉ số và 4 lượt gần nhất dạng chữ; Rái giữ vai thú cưng, việc thật thì chỉ sang phím tắt trợ lý.
- Kinh nghiệm: cho ăn 10, chơi 15, trò chuyện 5, vuốt ve 2 (tối đa 5 lần mỗi giờ). Cấp: Rái sơ sinh 0, Rái con 100, Rái nhỡ 300 (khăn quàng), Rái lớn 700 (mũ), Rái trùm 1500.
- Trên notch (`RaiPet`): ngồi chơi mà đói thì dáng `.oops` + bong bóng 🐟, buồn "…", mệt "z", đang ngủ thì dáng ngủ, thở đều. Nhạc và Claude xin quyền vẫn ưu tiên như thú cưng khác. Vừa đói thì có thẻ "Rái đói rồi" (cách nhau ít nhất 3 giờ), bấm vào mở nhà.
- Mỗi dáng của `RaiView` (kèm đồ đang mặc) vẽ một lần ra ảnh (`ImageRenderer`, cắt sát hình, có mũ thì cắt cao hơn, cache), Core Animation lật khung nên notch thu gọn không tốn CPU vẽ lại. Hai dáng riêng cho thú cưng: `.sit`, `.blink`.
- Notch thu gọn: hover lên Rái mở notch như mọi chỗ khác (không có vùng bấm riêng).
- Rái kể (`RaiPetTalk`, cần key, bật được tắt được): lượt Claude Code từ 3 phút trở lên (UserPromptSubmit tới Stop), Rái đọc 1 MB cuối transcript, gom câu bạn gửi, công cụ đã dùng, số file đã sửa và lời cuối của Claude, nhờ Haiku tóm một câu (≤130 ký tự) rồi hiện thẻ. Tối đa 20 lần mỗi ngày; lỗi thì im lặng. `roost-hook` gửi thêm `transcript_path` theo event Stop.
- `RaiAPI.complete`: gọi một lần không stream, dùng chung cho tra nhanh, Rái kể và trò chuyện với Rái.

## Cách chạy

- `RaiAssistant` (Sources/Notch/RaiAssistant.swift): gọi `POST https://api.anthropic.com/v1/messages` có `stream: true`, đọc SSE bằng `URLSession.bytes`. Mô hình mặc định `claude-opus-5-5`, `effort: low` cho nhanh; chọn Sonnet 5.5 / Haiku 5.5 trong Cài đặt. Opus/Sonnet bật `fallbacks: "default"` (beta `server-side-fallback-2026-07-01`).
- API key người dùng nhập, lưu Keychain (`io.github.letoan1.roost.anthropic`), chỉ gửi tới api.anthropic.com. Cờ `rai.hasKey` trong UserDefaults để lúc khởi động không đọc Keychain.
- Lịch sử hội thoại chỉ nối thêm: lượt của Claude được gửi lại nguyên các khối (cả `thinking` + chữ ký) để kiểm tra lịch sử của mô hình 5.5 không báo lỗi. Lượt lỗi / bị từ chối thì bỏ câu hỏi khỏi lịch sử.
- Lấy đoạn chọn (`SelectionGrabber`): đọc `kAXSelectedTextAttribute` của phần tử đang focus; không được (trình duyệt, Electron) thì gửi ⌘C, đọc clipboard rồi trả clipboard cũ. Cả hai cần quyền Trợ năng; thiếu quyền thì vẫn gõ hỏi được.
- Bàn phím: `NotchPanel` chỉ nhận key khi Rái mở (cùng cơ chế với ô "Khác…" của câu hỏi Claude), không tự giành lại key nếu người dùng bấm sang app khác; mất key thì Rái đóng, nhưng không huỷ request đang chạy (chỉ "Mới" hoặc đoạn chọn mới mới huỷ).
- CPU: không timer, không chạy nền. Khi Rái mở, notch giữ nguyên, bỏ cả poll chuột 30 Hz; mạng chỉ chạy lúc đang hỏi.
- Phím tắt Carbon có `id` riêng (`HotKey(id: 2)`), handler kiểm tra id nên không đụng phím mở notch.
