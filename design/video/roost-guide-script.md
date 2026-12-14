# Roost: video giới thiệu 48 giây

**1920 × 1080, 30 fps, 120 BPM.** Một nhịp dài 2 giây (60 khung hình). Các cảnh chuyển bằng mờ chồng 10 khung hình.

Sân khấu trắng sạch. Màn hình MacBook nằm ở nửa dưới khung hình, notch ở mép trên màn hình. Chữ nằm giữa khoảng trống phía trên. Hình trên màn là bản quay thật của Roost. Bài hát và ảnh bìa thật được che bằng "Golden Hour / Roost Radio".

Mỗi tính năng có một cảnh riêng. Chữ chuyển động theo bốn kiểu, và trong video không có gì nảy hay rung:

- **Gõ**: hiện từng chữ cái.
- **Lao vào**: cụm chữ lớn bay vào từ cỡ gấp ba, chuyển từ nhoè sang rõ, tô màu cam sang hồng sang tím.
- **Câu thân bài**: từng từ hiện ra, có từ *nghiêng*, từ tô màu, và từ được gạch chân dần.
- **Ô chữ lăn**: tên các giao diện lăn qua.

## Các cảnh

| Thời gian | Chữ trên màn | Hình |
|---|---|---|
| 0–4 s | Gõ "Lịch, nhạc, tệp, Claude…", rồi **"Gom hết vào notch."** lao vào | MacBook trồi lên từ dưới khung hình. Mười hai icon thật của app bay vào và trôi quanh máy: Lịch, Nhạc, Finder, Ghi chú, Claude, Terminal, Activity Monitor, Zalo, Spotify, ChatGPT, VS Code, Notion (ảnh trong `public/apps`, xuất từ app đã cài). Từ 1,7 s, từng icon xoáy vào notch, nhỏ dần rồi biến mất, notch loé sáng nhẹ mỗi lần nuốt một icon. Camera tiến dần về phía notch. Không dùng logo của hãng nào. |
| 4–10 s | Gõ "Khi Claude Code cần", rồi **"xin quyền?"** lao vào, sau đó **"Duyệt."** | Thẻ xin quyền thật mở ra từ notch. Camera tiến vào nút Allow. Ở 6,73 s con trỏ bấm, một vòng sáng cam toả ra, nhạc lùi xuống để nghe tiếng tách. |
| 10–14 s | "Nó *hỏi* gì, / bạn chọn ngay **trên notch.**" | Thẻ câu hỏi của Claude với các lựa chọn, con trỏ lướt qua từng lựa chọn. Chữ "chọn" được gạch chân dần. |
| 14–20 s | Gõ "Deploy tới đâu,", rồi **"notch báo tới đó."** lao vào | Thẻ Live Activity "Deploy to prod" đang build. Từ 17 s, đoạn quay chạy nhanh 1,5 lần đến lúc test qua; ở 18,6 s có hai nốt piano báo xong. |
| 20–24 s | "Hạn mức *Claude* và *Codex,* / **luôn trong tầm mắt.**" | Tab AI với các vòng phần trăm hạn mức. |
| 24–28 s | Gõ "CPU, pin, mạng,", rồi **"cả máy Mac."** lao vào | Bảng tình trạng máy: CPU, bộ nhớ, pin, mạng, ổ đĩa, nhiệt độ. |
| 28–32 s | "Kéo thả file / thẳng **vào notch.**" | Khay tệp có notes.txt và ideas.txt, cùng ô thả tệp. "Kéo thả" được gạch chân dần. |
| 32–36 s | Gõ "Nhạc và lịch,", rồi **"ngay trên đầu."** lao vào | Trình phát Golden Hour và lịch tháng Mười Hai. |
| 36–42 s | Gõ "Chọn một trong", rồi **"bốn giao diện."** lao vào, sau đó ô chữ lăn **Pixel 8-bit → Cassette → Béret** | Bốn đoạn quay ngắn của cùng trình phát với bốn giao diện: Mặc định, Pixel, Cassette, Béret. Cuối cảnh, màn hình trượt xuống khỏi khung hình. |
| 42–48 s | **Roost**, gõ "Notch MacBook, dùng cho đáng.", gõ `getroost.site`, "Miễn phí, mã nguồn mở" | Nền trắng, icon Roost nổi lên, chữ Roost lao vào, đường dẫn được gõ ra với con trỏ màu cam. |

## Nhạc

Fa trưởng, vòng hợp âm F C Am G, 120 BPM. Nhạc êm: pad, electric piano, bass dài, trống kick nhẹ ở phách 1 và 3, arpeggio rất nhỏ. Không có clap hay hi-hat dồn.

- **0–4 s:** chỉ có pad và piano. Tiếng gió cuốn lên từ 1,55 s, rồi mười hai nốt nhỏ đi lên lần lượt theo từng icon chạm notch (2,47 đến 3,42 s).
- **4 s:** vào phần chính.
- **6,73 s:** nhạc lùi xuống, có tiếng tách và một nốt piano khi bấm Allow.
- **18,6 s:** hai nốt báo test qua.
- **38 / 39,3 / 40,7 s:** ba nốt nhỏ theo ba tên giao diện.
- **42 s:** một hợp âm dài cho đoạn kết, nhỏ dần trong giây cuối.

## Nguồn

- Đoạn quay gốc: `public/guide-src.mp4`, bản 30 fps của bản quay màn hình ngày 10/12.
- Code: `design/promo/src/GuideCut.tsx`, composition `Guide169`.
- Nhạc: `design/promo/motion/guide_score.py`.

Video không dùng các đoạn quay có nội dung riêng tư: câu trả lời của Rái, tin nhắn TeamLink, lời bài hát.
