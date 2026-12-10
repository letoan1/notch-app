# Đổi bộ lông mèo và phần mèo trên web (bỏ phần lấy từ PetPals), phát hành 1.7.1

## Current Context
- Desktop pet dùng engine KuroCat (chanke17, MIT), ghi công đúng ở README và `Resources/DesktopPet/KuroCat-LICENSE.txt`. Phần này giữ nguyên.
- 7 bộ lông đi kèm app lấy tên và phối màu từ PetPals (trypetpals.com, app trả phí), không ghi nguồn: Golden Shaded, Ginger Tabby, Mochi Calico, Tuxedo, Blue Smoke, Peach Cream, Tortie. Không cái tên nào có trong repo KuroCat.
- Phần mèo trên getroost.site (khối `#premium`) chép cách trình bày của PetPals: khung xanh đêm viền nét đứt, giấy note vàng dán băng keo, nút "✦ Watch an AI agent", ô "Keys typed", hàng nút bộ lông có ảnh đầu mèo và nút đang chọn tô vàng.
- Ô xem trước bộ lông trong Cài đặt cũng vẽ trên nền xanh đêm giống PetPals.
- Đã hứa công khai trên Threads với tác giả PetPals: đổi hết trong hôm nay và gửi ảnh lại.

## Requirements

### Functional Requirements
- Bỏ hẳn 7 bộ lông hiện tại (tên, màu, file `.kurocat`, ảnh trên web), thay bằng bộ lông do Roost tự đặt tên và phối màu.
- Giữ Classic Black (bộ gốc có sẵn trong engine KuroCat).
- Người đang chọn bộ lông cũ (lưu ở `desktopPet.skin`) được chuyển sang bộ mới tương ứng, không bị lỗi hay mất mèo.
- Làm lại phần mèo trên web theo phong cách Roost, không còn giấy note, khung xanh đêm nét đứt, nút "Watch an AI agent", ô đếm phím và hàng nút tô vàng kiểu PetPals.
- Ô xem trước trong Cài đặt đổi nền khỏi xanh đêm.
- Phát hành 1.7.1 (DMG, appcast, cask Homebrew) để app trong máy người dùng cũng đổi.

### Non-Functional Requirements
- CPU khi thu gọn vẫn ~0% (không đổi engine, chỉ đổi dữ liệu bộ lông và giao diện web).
- Chuỗi giao diện song ngữ qua `L(...)` / `[[vi||en]]`, viết tự nhiên.

## Design Decisions

### 1. Bộ lông mới: tên đồ uống Việt, màu tự phối
Đặt 6 bộ lông theo đồ uống Việt, mỗi bộ một bảng màu mới (không dựa vào file cũ), vì:
- Mang chất Roost (app có giao diện tiếng Việt), khác hẳn kiểu tên giống mèo của PetPals.
- Gợi ý (chốt khi làm): Cà phê sữa (nâu kem), Bạc xỉu (kem trắng, chóp tai nâu), Matcha (xám lục nhạt), Khoai môn (tím xám), Trà đào (cam hồng), Mè đen (xám tro đốm đen).
- Màu và mắt chọn lại từ đầu; kiểm bằng mắt cạnh ảnh PetPals để chắc không trùng.

### 2. Chuyển người dùng cũ
Ánh xạ tên cũ sang bộ mới gần màu nhất trong `start(media:)`; tên lạ thì về Classic Black. Không giữ tên cũ trong `Skin` để chúng không còn hiện ở đâu.

### 3. Phần mèo trên web: mèo trong khung cảnh Roost
- Cho mèo ngồi ở góc một màn hình Mac giả có notch Roost ở trên, đúng như trong app; bấm vào thẻ xin quyền Claude Code trên notch giả thì mèo đeo kính, vẫy tay, ăn mừng (thay cho nút "Watch an AI agent").
- Chọn bộ lông bằng chấm màu nhỏ dưới khung, không dùng nút có ảnh đầu mèo và nền vàng.
- Bỏ giấy note và ô "Keys typed"; gợi ý gõ phím viết trong đoạn mô tả bên trái.
- Giữ canvas mèo chạy thật (`site/cat/`, code KuroCat MIT + phần của Roost).

## Technical Design

### 1. Core Components
- `DesktopPet.Skin`: thay 7 case cũ bằng 6 case mới; `resource` / `skinID` giữ cách tính hiện tại (tên file = rawValue bỏ dấu cách).
- Tên file `.kurocat` dùng ASCII (vd. `Ca-Phe-Sua.kurocat`), tên hiển thị song ngữ qua `L(...)` thay cho `skin.rawValue` trong Cài đặt.

### 2. Data Models
- `.kurocat` v1 (đã có): `name`, `author: "Roost"`, `palette` … Viết mới 6 file.
- UserDefaults `desktopPet.skin`: giá trị mới là rawValue ASCII của case mới.

### 3. Integration Points
- `build.sh` chép `Resources/DesktopPet/*.kurocat` vào app (dòng 28), không cần sửa.
- `site/src/build.py` gộp `Resources/DesktopPet/*.kurocat` thành `site/cat/coats.js` (dòng 82-92), tự theo bộ mới.
- Ảnh tĩnh trên web (`site/assets/shots/pet/*-still.webp`, `*-head.webp`) chưa có script sinh; chụp lại từ canvas web bằng Playwright cho bộ mới.

### 4. Files Changed
- `Resources/DesktopPet/Golden-Shaded.kurocat`, `Ginger-Tabby.kurocat`, `Mochi-Calico.kurocat`, `Tuxedo.kurocat`, `Blue-Smoke.kurocat`, `Peach-Cream.kurocat`, `Tortie.kurocat` (xoá cả file)
- `Resources/DesktopPet/<6 bộ mới>.kurocat` (tạo mới)
- `Sources/Notch/DesktopPet.swift` (enum `Skin` dòng 12-46; chuyển giá trị cũ dòng 83-85; lưới chọn trong Cài đặt dòng 315-330, đổi `title: skin.rawValue` sang tên song ngữ; nền ô xem trước dòng 350-377, màu xanh đêm ở khoảng dòng 369)
- `site/src/page.html` (CSS khối mèo dòng 246-277 và responsive dòng 381, 425-426; markup khối `#premium` dòng 650-676; JS mèo dòng 888-895)
- `site/src/cat/desk-cat.js` (bản demo agent dòng 142-155, nối với thẻ notch giả thay cho nút)
- `site/assets/shots/pet/*.webp` (xoá 14 ảnh bộ lông cũ, thêm ảnh bộ mới)
- `site/index.html`, `site/en/index.html`, `site/cat/coats.js` (sinh lại bằng `python3 site/src/build.py`)
- `Info.plist` (1.7.1, build 18), `Resources/ReleaseNotes/1.7.1.json` (mới), `README.md` (link DMG dòng 13)
- `CLAUDE.md` (dòng 42 nếu nhắc tên bộ lông; hiện không nhắc, kiểm lại)

## Implementation Plan

1. Phase 1: bộ lông trong app
   - Nhánh `fix/own-pet-coats` từ `origin/main`.
   - Viết 6 file `.kurocat` mới, xoá 7 file cũ.
   - Sửa `DesktopPet.Skin`, mô tả song ngữ, tên hiển thị song ngữ trong Cài đặt, ánh xạ tên cũ sang bộ mới.
   - Đổi nền ô xem trước khỏi xanh đêm (dùng màu theo Theme hiện tại).
   - `./build.sh install`, mở Cài đặt › Thú cưng xem từng bộ; chọn trước một bộ cũ rồi cài bản mới để thử chuyển đổi (export defaults trước, trả lại sau).
2. Phase 2: phần mèo trên web
   - Làm lại khối `#premium` theo mục Design 3, bỏ các phần kiểu PetPals.
   - `python3 site/src/build.py`, chụp ảnh tĩnh bộ mới, xem bản desktop và điện thoại trong trình duyệt.
   - Chụp màn hình phần mới để gửi lại trên Threads.
3. Phase 3: phát hành 1.7.1
   - Bump `Info.plist`, ghi chú phát hành ("bộ lông mới của Roost", không cần nêu PetPals trong ghi chú), link README.
   - Hỏi người dùng trước khi commit/push; PR, merge.
   - `scripts/make-dmg.sh`, đăng GitHub Release v1.7.1, `scripts/bump-cask.sh`, kiểm getroost.site và appcast.
   - Trả lời lại bình luận PetPals kèm ảnh.

## Testing Strategy
- Không thêm test tự động (thay dữ liệu và giao diện).
- Kiểm tay: cả 7 lựa chọn (Classic Black + 6 mới) hiện đúng trong Cài đặt và trên màn hình ở bốn giao diện (Mặc định, Pixel, Cassette, Béret); chuyển từ từng tên cũ; mèo trên web đổi bộ lông và chạy demo agent; `git grep -i -E "ginger|golden shaded|mochi|tuxedo|blue smoke|peach|tortie"` không còn kết quả (trừ bảng chuyển đổi).

## Future Considerations

### Known Limitations
- Ảnh mèo trên web chụp tay; nên có script sinh tự động sau này.

## Rollout Strategy
1. Nhánh `fix/own-pet-coats` từ `origin/main`.
2. Build và kiểm tay như trên.
3. PR vào `main`, người dùng duyệt (hỏi trước khi commit/push).
4. Vercel tự deploy web khi merge.
5. Phát hành 1.7.1 (DMG, Release, cask) sau khi người dùng đồng ý.
6. Theo dõi thống kê crash 1.7.1 vài ngày.

## References
- PetPals: https://trypetpals.com (nguồn đã lấy, để đối chiếu khi phối màu)
- KuroCat: https://github.com/chanke17/KuroCat (MIT)
- `scripts/make-dmg.sh`, `scripts/bump-cask.sh`, `site/src/build.py`
