# Ra mắt Roost trên Threads

Bản nháp để tác giả tự đăng. Chưa có gì được đăng, bình luận hay gửi đi. Ngày soạn: 07/12/2026.

---

## 1. Tóm tắt nghiên cứu

### Threads ưu tiên gì

**Từ Meta (chính thức hoặc người của Meta phát biểu):**

- Feed "Dành cho bạn" do AI xếp hạng, nội dung được dự đoán là có giá trị hơn với người xem thì lên cao hơn. Một trong các tín hiệu là khả năng người xem mở phần trả lời, chịu ảnh hưởng bởi số người đã bấm trả lời bài. Lượt xem trang Instagram của tác giả cũng là tín hiệu. (Giải thích minh bạch của Meta, tóm tắt qua [Buffer, 01/2026](https://buffer.com/resources/threads-algorithm/))
- Meta nói Threads là "ứng dụng trò chuyện thời gian thực": bài kéo được hội thoại dễ được đề xuất hơn, nên trả lời khán giả và các creator khác. Bài gốc viết riêng cho Threads làm tốt hơn bài đăng chéo. Meta khuyên kèm ảnh, video, bình chọn vào câu chuyện. (Hub creator chính thức [creators.instagram.com/threads](https://creators.instagram.com/threads), tóm tắt qua [Social Media Today](https://www.socialmediatoday.com/news/meta-launches-threads-creators-hub/734509/) và [Meta Newsroom 10/2024](https://about.fb.com/news/2024/10/find-your-community-with-new-threads-educational-insights/))
- Topic tag: mỗi bài chỉ một tag, không cần dấu #, có thể có dấu cách. Mosseri nói thiết kế này để tag xoay quanh cộng đồng hơn là mẹo câu tương tác. ([TechCrunch](https://techcrunch.com/2023/11/15/threads-starts-testing-hashtags-without-the-hash/), [MobileSyrup](https://mobilesyrup.com/2023/12/08/threads-now-has-tags-but-youre-limited-to-one-per-post/)). Theo trích dẫn lại (chưa đọc được bản gốc), Meta nói bài có tag thường được nhiều lượt xem hơn bài không tag.
- Bài thường giới hạn 500 ký tự. Từ 09/2025 có thêm "đính kèm văn bản" tới 10.000 ký tự, nhưng chỉ cho bài chữ (không đi cùng video). ([Meta Newsroom 09/2025](https://about.fb.com/news/2025/09/attach-text-threads-posts-share-longer-perspectives/), [tài liệu API Threads](https://developers.facebook.com/documentation/threads/create-posts/text-attachments))

**Từ quan sát của bên làm công cụ / người làm nội dung (không phải Meta):**

- Định dạng: số liệu Buffer cho thấy bài có ảnh hoặc video tương tác cao hơn hẳn bài chỉ có chữ; video khoảng gấp đôi chữ thuần. ([tổng hợp từ dữ liệu Buffer qua SocialPilot](https://www.socialpilot.co/blog/instagram-threads-algorithm), [Buffer: Threads stats](https://buffer.com/resources/threads-stats/))
- Trả lời bình luận: Buffer (02/2026, 128.000 bài) ghi nhận trả lời bình luận tăng tương tác khoảng 42%. (qua [Buffer](https://buffer.com/resources/threads-algorithm/))
- Giờ đăng: Buffer (02/2026, ~2,5 triệu bài, đã quy về giờ địa phương) thấy sáng ngày thường 6h đến 11h tốt nhất; thứ Năm 9h, thứ Tư 12h và 9h là ba khung cao nhất; tối 18h đến 23h kém ở mọi ngày; thứ Bảy, Chủ nhật thấp. ([Buffer](https://buffer.com/resources/the-best-time-to-post-on-threads/))
- Link: Meta nói bài có link đã được xếp hạng bình thường từ giữa 2025; reach thấp chủ yếu do ít người tương tác với link. (qua [Sendible](https://www.sendible.com/insights/threads-algorithm))

### Bài ra mắt app Mac / indie từng lan rộng

- Demo mang bài: một tweet về công cụ dev đạt ~250 nghìn lượt xem chủ yếu nhờ demo cho thấy ngay lời hứa ([Indie Hackers](https://www.indiehackers.com/post/a-tweet-about-my-ai-dev-tool-hit-250k-views-i-didnt-even-have-a-product-yet-6e259bad5c)). Một dev Mac ra mắt lại trên Product Hunt có video demo thì lượt tải gần gấp đôi lần đầu chỉ có ảnh ([HackerNoon](https://hackernoon.com/lite/i-turned-a-failed-product-hunt-launch-into-a-top-3-win-on-a-budget)).
- Video ngắn: móc trong 1 đến 2 giây đầu, nhịp nhanh, có chữ trên hình; bài chỉ trưng tính năng thì nhanh nguội ([dev.to](https://dev.to/hotdogerino/here-are-the-strategies-i-used-to-get-my-first-1000-users-on-my-app-as-an-indie-app-developer-32b2)).
- Người dùng đến lâu dài từ tìm kiếm, thảo luận cộng đồng và truyền miệng hơn là từ một ngày ra mắt ([dev.to, 7 app Mac](https://dev.to/hiyoyok/ive-shipped-7-mac-apps-as-a-solo-developer-heres-what-actually-moves-the-needle-4obb)). Nghĩa là 48 giờ sau khi đăng quan trọng như chính bài đăng.

### App notch tương tự: người xem đã quen gì

- **NotchNook** (trả phí): trung tâm điều khiển, khay file kéo thả. **Alcove** (mua một lần): thiên về hiệu ứng đẹp kiểu Dynamic Island. ([MacUpdate](https://www.macupdate.com/comparisons/notchnook-vs-alcove-whats-the-best-macbook-notch-app-in-2026), [AlternativeTo](https://alternativeto.net/software/notchnook/))
- **Boring Notch**: miễn phí, mã nguồn mở, mạnh về nhạc; khoảng 7,9 nghìn sao GitHub theo AlternativeTo (số không có ngày) ([AlternativeTo](https://alternativeto.net/software/the-boring-notch/about/), [Product Hunt](https://www.producthunt.com/products/theboringnotch/launches)).
- Hệ quả: người dùng Mac đã quen "notch hiện nhạc và khay file". Câu "biến notch thành chỗ làm việc" không còn mới. Thứ Roost có mà các app trên không nhấn: **duyệt quyền Claude Code / Codex ngay trên notch**, tab hạn mức AI, `roost live` cho script, TeamLink mã hoá đầu cuối, giao diện và cộng đồng tiếng Việt. Đó là góc nên mở bài.

### Threads tiếng Việt

- Người trẻ Việt dùng Threads nhanh vì đăng nhập bằng Instagram; nội dung thiên về đời sống, nghề nghiệp, thu nhập; có người xem Threads như "LinkedIn bản Việt" ([VnExpress](https://vnexpress.net/nguoi-tre-choi-threads-4782322.html)).
- Mặt trái: nhiều bài cố tình gây tranh cãi để kéo bình luận ("rage bait"), chèn link bán hàng; tranh luận dễ thành công kích cá nhân ([Tiền Phong, 07/2026](https://tienphong.vn/chuyen-gi-dang-xay-ra-tren-mang-xa-hoi-threads-post1861112.html)). Một bài kể chuyện thật, không câu kéo, sẽ nổi bật hơn chứ không chìm.
- Không tìm được nguồn đáng tin nào về topic tag dev cụ thể của cộng đồng Việt. Trước khi đăng, tự gõ thử trên Threads các tag "Lập trình", "Lập trình viên", "macOS", "MacBook" và chọn tag có bài tiếng Việt mới trong vài ngày gần nhất.

### Giọng văn của bài thật trên Threads (xem ngày 07/12/2026, không đăng nhập)

- **andrew.ngf** (dev Việt, Dynamic Island cho Windows viết bằng Rust, mã nguồn mở, khoảng 2,1 nghìn thích và 470 đăng lại sau một ngày): một đoạn liền, không xuống dòng, không emoji. Mở bằng hoàn cảnh thật, hơi tự giễu (thị trường IT khó nên ngồi làm cho vui), một chi tiết kỹ thuật (Rust, chạy nhẹ), gọi "các bác", cuối là link GitHub. Đây là bài gần Roost nhất và lan nhất trong lượt tìm.
- **yun_ja_dong** (Hàn, công cụ quản lý nhiều terminal Claude Code, khoảng 430 thích): kể nỗi khổ của chính mình (hơn 10 cửa sổ không nhớ cái nào làm gì), tìm ra công cụ, một câu chốt ngắn. Không liệt kê tính năng.
- **boris_cherny** (người làm Claude Code): câu thường, "vừa ra hai cập nhật", đánh số khi cần, không cường điệu.
- Ngược lại, kiểu "STOP wasting...", "NO API KEY. NO LIMITS.", danh sách ★ / → kèm 🤯🔥 là bài câu tương tác, đọc là biết. Bài tuyển sinh, bán khoá học tiếng Việt cũng dùng 🚀💡📍. Bản nháp trước của Roost (danh sách emoji) giống nhóm này.
- Rút ra: kể vì sao làm trong một hai câu, chi tiết cụ thể, giọng nói chuyện ("mình", ":))", "chê giúp"), ít hoặc không emoji, link để cuối.

### Nguyên tắc áp dụng cho bài này

1. **Video kèm bài, câu đầu là một cảnh cụ thể của dev**, không phải mô tả app. Notch duyệt lệnh Claude Code là hình ảnh người xem chưa thấy ở NotchNook hay Boring Notch.
2. **Kể như người làm app**, ngôi "mình", có lý do vì sao làm. Không dùng từ quảng cáo, không giả vờ "vô tình làm ra".
3. **Một bài duy nhất kèm video**: câu đầu là điểm khác biệt, phần dưới liệt kê ngắn các tính năng, cuối bài là link.
4. **Một topic tag duy nhất.** Bản Việt và bản Anh dùng tag khác nhau.
5. **Link getroost.site để cuối bài**, lệnh brew và cảnh báo macOS để ở bình luận ghim cho bài gọn.
6. **Kết bằng một câu hỏi thật** mà tác giả muốn biết câu trả lời (người ta muốn notch làm gì), không phải "comment để nhận link".
7. **Trả lời từng bình luận trong 1 đến 2 giờ đầu**, trả lời có nội dung (ảnh, mẹo, lệnh) để mỗi câu trả lời thành một hội thoại nhỏ.
8. **Nói rõ cái gì miễn phí, cái gì không, và vì sao macOS cảnh báo**, ngay trong bài hoặc bình luận ghim. Dân dev Việt rất nhanh bắt lỗi chỗ nói quá.

---

## 2. Bài đăng (một bài, kèm video)

Đăng **một bài duy nhất**, gắn video `design/video/roost-intro-9x16.mp4` (ảnh bìa `design/video/roost-thumb-9x16.png`), có link getroost.site ngay trong bài. Ngay sau khi đăng, tự trả lời một bình luận và ghim lên đầu: lệnh brew, cảnh báo của macOS, câu hỏi mở cho người xem.

Topic tag (chỉ một): **Lập trình** (dự phòng: **macOS**). Bản tiếng Anh dùng **macOS**.

Số ký tự đếm bằng script, tính cả xuống dòng: bản Việt 487, bản Anh 440 (giới hạn của Threads là 500).

### Bài tiếng Việt

```text
Dùng Claude Code cả ngày, mỗi lần nó xin chạy lệnh là lại phải mò về cửa sổ terminal để bấm Yes. Nên mình biến luôn cái notch trên MacBook thành chỗ duyệt lệnh: Claude hỏi thì notch thả xuống, bấm Cho phép là xong.

Làm xong thì nhét thêm đủ thứ vào: nhạc đang phát có lời, hạn mức Claude với Codex, nhắn tin với team, và một con mèo ngồi gõ phím, cứ lúc Claude đang nghĩ là nó đeo kính :))

Miễn phí, mã nguồn mở, viết bằng Swift. Mọi người dùng thử rồi chê giúp mình nhé: getroost.site
```

### Bình luận ghim (tiếng Việt)

```text
Cài nhanh: brew install --cask letoan1/tap/roost
App chưa notarize (chưa đóng 99 đô cho Apple) nên lần đầu mở macOS sẽ chặn, vào Cài đặt hệ thống, Quyền riêng tư & Bảo mật, bấm Vẫn mở. Trên web có hướng dẫn kèm ảnh.
Muốn notch làm thêm gì thì cmt, mình đọc hết.
```

### Bài tiếng Anh (đăng 21:00 cùng ngày)

```text
I use Claude Code all day, and every permission prompt meant digging back through windows to find the terminal and hit Yes. So I turned my MacBook's notch into the approval screen. Claude asks, the notch drops down, I click Allow.

Then I kept adding things: now playing with lyrics, Claude Code and Codex limits, team chat, and a cat at the keyboard that puts on glasses while Claude thinks.

Free, open source, native Swift. getroost.site
```

### Pinned reply (English)

```text
brew install --cask letoan1/tap/roost
It's not notarized yet (haven't paid Apple the $99), so macOS blocks the first launch. Privacy & Security, Open Anyway. Steps with screenshots are on the site.
What should the notch do next? I read every reply.
```

### Câu mở đầu thay thế

Thay đoạn đầu, giữ phần còn lại. Dùng cho lần đăng lại sau 1 đến 2 tuần (bản cắt video khác), rồi so lượt xem sau 24 giờ.

- **B (khoe đồ chơi, như bài Dynamic Island của andrew.ngf):** `Cuối năm rảnh tay nên mình ngồi làm lại cái notch trên MacBook cho đỡ phí, giờ nó duyệt lệnh Claude Code, hiện lời bài hát, còn có con mèo đeo kính ngồi gõ phím`
- **C (một dòng, để video nói):** `Notch MacBook của mình giờ biết duyệt lệnh cho Claude Code`

---

## 3. Giờ đăng đề xuất (giờ Việt Nam)

- **Bản tiếng Việt: thứ Tư 09/12/2026 hoặc thứ Năm 10/12/2026, khoảng 8h45 đến 9h15.**
  Lý do: dữ liệu Buffer (đã quy về giờ địa phương) cho sáng ngày thường là khung tốt nhất, thứ Năm 9h và thứ Tư 9h nằm trong ba khung cao nhất, buổi tối kém ở mọi ngày. Dân dev Việt mở máy, mở Claude Code lúc đầu giờ, đúng lúc câu "notch duyệt lệnh" có ý nghĩa nhất. Tác giả cần rảnh 2 giờ sau khi đăng để trả lời bình luận; nếu sáng bận họp thì lùi về 11h45 đến 12h15 (giờ nghỉ trưa, Buffer xếp thứ Tư 12h vào top 3).
- **Bản tiếng Anh: cùng ngày, khoảng 21h00 giờ Việt Nam** (= 9h sáng giờ miền Đông nước Mỹ trong tháng 12, chênh 12 tiếng; = 14h giờ Anh). Đánh vào sáng ngày thường ở Mỹ và chiều ở châu Âu. Hai bản cách nhau 12 giờ nên không tranh lượt xem của nhau.
- Tránh: thứ Hai (thấp hơn các ngày thường khác), cuối tuần, và tuần 21 đến 31/12 (nghỉ lễ ở Mỹ, cuối năm ở Việt Nam ai cũng bận chạy deadline).
- Nếu bài đầu chỉ được ít lượt xem, đừng xoá đăng lại trong ngày. Đăng lại tuần sau với câu mở B hoặc C và bản cắt video khác.

---

## 4. Kế hoạch 48 giờ sau khi đăng

### 0 đến 2 giờ đầu

- Ngay sau khi đăng: tự trả lời bài bằng bình luận ghim (lệnh brew, cảnh báo macOS, câu hỏi mở). Kiểm tra video đã phát được, ảnh bìa đúng.
- Trả lời **mọi** bình luận, mỗi câu trả lời có thêm một chi tiết: một ảnh chụp giao diện khác, một lệnh, hoặc một câu hỏi lại ("bạn dùng Claude Code trong VS Code hay terminal?"). Trả lời bằng video ngắn hoặc ảnh khi câu hỏi là "nó trông thế nào khi...".
- Không chỉ "cảm ơn bạn ❤️". Không xin follow, không xin chia sẻ.
- Nếu có người chê ("có NotchNook rồi", "lại một app notch"), đồng ý chỗ đúng và nói một khác biệt cụ thể, không cãi.

### 2 đến 24 giờ

- Gom câu hỏi lặp lại, viết một bài trả lời chung nếu có từ 3 người hỏi cùng một ý.
- Ghi lại tính năng người ta xin nhiều nhất (từ câu hỏi ở bình luận ghim) để làm bài tiếp theo.
- Đăng bản tiếng Anh lúc 21h.

### 24 đến 48 giờ: bài tiếp theo (bài đơn, mỗi bài một clip 10 đến 20 giây cắt từ video gốc hoặc quay mới)

1. **Ngày 2, sáng:** clip "Claude Code hỏi, notch trả lời" (dùng `scripts/demo-claude.sh` để quay). Câu mở: `Chạy 3 phiên Claude Code cùng lúc thì notch xếp hàng câu hỏi thế này`.
2. **Ngày 3:** clip mèo đeo kính, vẫy tay, ăn mừng (`scripts/demo-pet-agent.sh`). Nội dung này dễ được chia sẻ ra ngoài cộng đồng dev nhất.
3. **Ngày 4 đến 5:** clip `roost live` / `roost push` với một lệnh build thật (`scripts/demo-push.sh`), viết cho dân DevOps.
4. **Tuần sau:** lời bài hát chạy theo nhạc với một bài Việt đang hot (chú ý bản quyền, xem mục 7), rồi so sánh bốn giao diện, rồi TeamLink.
- Mỗi bài tiếp theo trả lời một câu hỏi có thật từ bình luận ("hôm qua nhiều bạn hỏi X, đây là X"). Đó là cách giữ hội thoại sống mà không lặp lại bài ra mắt.

### Câu hỏi dễ gặp và câu trả lời soạn sẵn

**Có an toàn không, app đọc gì trên máy mình?**
> Roost chỉ gửi một gói thống kê ẩn danh mỗi ngày (phiên bản, tính năng nào được dùng, số lần app bị thoát), không có nội dung hay địa chỉ IP, tắt được trong Cài đặt và bấm xem được đúng dữ liệu sẽ gửi. Quyền nào cũng chỉ xin khi bạn dùng tới tính năng đó (lịch, camera, trợ năng...). Mạng chỉ dùng khi bạn bật: lời bài hát lấy từ lrclib.net, mức dùng Claude gọi thẳng api.anthropic.com bằng token của bạn, TeamLink thì mã hoá đầu cuối. Mã nguồn mở hết, bạn đọc hoặc tự build được. Chi tiết có ở mục Quyền riêng tư trong README.

**Sao macOS báo "không xác minh được" khi mở lần đầu?**
> Vì mình chưa notarize với Apple. Notarize cần gói Apple Developer 99 USD mỗi năm, mình chưa đăng ký. Cảnh báo này hiện với mọi app chưa notarize, không có nghĩa là có mã độc. Mở một lần: System Settings, Privacy & Security, bấm Open Anyway. Ai ngại thì đọc code và tự build, hoặc kiểm SHA-256 file tải về theo hướng dẫn trên trang.

**Có tốn phí không?**
> Miễn phí hết, kể cả lời bài hát, duyệt Claude Code, 4 giao diện và con mèo trên bàn phím. Không có bản trả phí hay key mở khoá. TeamLink dùng thử miễn phí 14 ngày trên server của mình, hoặc bạn tự dựng server trên Cloudflare.

**Máy không có tai thỏ (MacBook cũ, màn rời) dùng được không?**
> Được. Roost vẽ một notch ở giữa mép trên màn hình, hoặc bạn chọn kiểu viên nổi trong Cài đặt. Màn hình rời cũng hiện được. Cần macOS 14 trở lên, chạy cả chip Apple và Intel.

**Sao không có trên App Store?**
> Roost dùng API riêng của Apple để đọc bài đang phát và hiện trên màn hình khoá, App Store không cho phép.

**Có duyệt Claude Code từ điện thoại / từ xa được không?**
> Không, và mình cố ý không làm. Duyệt lệnh chỉ diễn ra trên chính máy đang chạy Claude.

**Khác gì NotchNook / Boring Notch?**
> Mấy app đó làm nhạc và khay file rất tốt, Roost cũng có. Roost khác ở phần cho dev: duyệt quyền Claude Code và Codex, tab hạn mức AI, roost live cho script, TeamLink. Và có tiếng Việt.

**Có tốn pin / CPU không?**
> Khi thu gọn khoảng 0,01% CPU, không có vòng lặp chạy nền; hiệu ứng chạy bằng Core Animation. Số đo có trong README.

---

## 5. Rủi ro có thể phản tác dụng và cách tránh

- **Cảnh báo Gatekeeper làm người ta nghi mã độc.** Nói trước ở bình luận ghim, giọng bình thản, có lý do cụ thể (99 USD) và cách tự kiểm (SHA-256, tự build). Không bảo người dùng tắt Gatekeeper.
- **Lời hứa quyền riêng tư phải đúng với bản đang phát hành.** Thống kê ẩn danh đã vào main và README đã ghi rõ, nhưng phải đợi bản 1.7 ra thì người tải mới có. Đăng trước bản 1.7 thì câu trả lời về thống kê nói rõ là "từ bản tới". Bị dân dev bắt lỗi chỗ này là mất uy tín nhanh nhất.
- **Đụng tới token Claude.** Người xem có thể lo app đọc token trong Keychain. Trả lời thẳng: chỉ đọc access token khi bạn bật mức dùng, chỉ gửi tới api.anthropic.com, không đụng refresh token, code mở để kiểm.
- **Bị xem là quảng cáo / tự PR.** Giữ giọng kể chuyện cá nhân, không dùng từ "cách mạng", "đột phá"; không nhờ bạn bè vào bình luận khen theo kịch bản (dễ lộ và có thể vi phạm quy định nền tảng). Rủ bạn bè dùng thật và để họ tự nói.
- **Tranh cãi so sánh với app khác.** Không chê NotchNook, Alcove hay Boring Notch. Ghi công các dự án mã nguồn mở Roost dùng lại (KuroCat cho con mèo, Glance cho mở khoá khuôn mặt) nếu có người hỏi.
- **Bản quyền nhạc trong video.** Video không tiếng là đúng. Ảnh chụp lời bài hát chỉ để vài dòng, đừng quay clip có tiếng bài hát thương mại.
- **Đăng nhiều bài một lúc.** Sau bài ra mắt, mỗi bài tiếp theo (clip từng tính năng) cách nhau ít nhất một ngày.
- **Video 9:16 bị cắt chữ.** Xem lại trên điện thoại trước khi đăng: chữ và notch không nằm sát mép trên/dưới, khung đầu tiên đã thấy notch mở (khung đầu là thứ dừng ngón tay người lướt).
- **Không có ai trả lời bình luận.** Nếu không rảnh 2 giờ sau khi đăng thì dời giờ đăng; bài không ai trả lời tệ hơn bài đăng muộn.
- **Câu hỏi ở bình luận ghim thành chỗ xin tính năng không làm nổi.** Cảm ơn, ghi lại, không hứa ngày.
