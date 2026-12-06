# Roost mượt hơn, ít lỗi UI hơn: Design Document

## Current Context

- Roost là app notch SwiftUI + AppKit, 116 file trong `Sources/Notch` (~41.500 dòng), không có test target. Kiểm tra hiện nay dựa vào đo `top`/`sample` bằng tay và `docs/RELEASE-CHECKLIST.md` (đo ngày 2026-11-14).
- Số đo ngày 2026-12-06 trên bản đang cài (commit `93686ac`), `desktopPet.enabled = 0`:
  - Thu gọn, chuột đứng yên: trung bình 0,4%, cao nhất 5,2% (12 mẫu). Đạt mục tiêu.
  - Thu gọn, chuột chạy vòng ở xa notch: **trung bình 6,0%, cao nhất 10,5%** (11 mẫu).
  - `sample` lúc rê chuột: gần như toàn bộ nằm trong `NotchController.tick()` (dòng 659: gọi `updatePet()`), `updatePet()` (dòng 1008 `wingLayout()`, 1012 truy vấn `CGEventSource`), `wingLayout()` (dòng 1238).
- Nguyên nhân: monitor chuột toàn cục (`NotchController.swift:162-169`) gọi nguyên `tick()` cho **mỗi** sự kiện `mouseMoved` (60–120 lần/giây), kể cả khi chuột ở rất xa notch đang thu gọn. Mỗi lần `tick()` chạy `capsLock.check()`, `updatePet()` (tính `wingLayout()` + `shapeSize`, hỏi thời gian rảnh của hệ thống, `RaiCare.refresh`), `updateKeyFocus()`, rồi tính lại `wingLayout()` lần nữa ở dòng 706.
- Các điểm rủi ro UI khác tìm được khi rà code:
  - Cửa sổ ẩn mà view vẫn sống: `FaceUnlockController.swift:135,141` chỉ `orderOut`, overlay giữ `NSHostingView` để dùng lại (trái quy tắc "huỷ `contentView` khi đóng").
  - 83 chỗ `asyncAfter` trong 43 file. Nhiều chỗ không kiểm tra trạng thái còn đúng khi closure chạy (vd. `NotchController.swift:829, 923, 1099, 1126`, `Pet.swift:423-424`, `FlyIn.swift:125-131`): mở/đóng notch nhanh hoặc đổi tab giữa chừng có thể làm closure cũ chạy trên trạng thái mới (giật, nhảy kích thước, thẻ hiện lại).
  - `TimelineView` mỗi giây bọc cả khối lớn: `Cassette.swift:49` dựng lại toàn bộ `CassetteBody` mỗi giây; `LyricsViews.swift:419` chạy 60 khung/giây khi đang phát.
  - 305 chỗ `Theme.isPixel/isCassette/isVanGogh` trong 38 file, không có cách nào xem nhanh cả 4 giao diện sau một thay đổi. Lỗi lệch theme chỉ phát hiện khi người dùng tự đổi theme.
  - Notch mở: poll chuột 30 Hz (`NotchController.swift:1197-1215`), checklist cũ đo được ~1,5% chỉ cho vòng poll.

## Requirements

### Functional Requirements

- Không đổi hành vi nhìn thấy được: mở/đóng theo hover, peek, kéo file vào khay, thẻ thông báo, thẻ Claude, mắt thú cưng nhìn theo chuột, đổi màn hình theo con trỏ.
- Đóng mở notch, đổi tab, đổi theme liên tục không để lại trạng thái sai (thẻ cũ hiện lại, kích thước nhảy, notch kẹt mở).
- Có công cụ trong repo để đo CPU theo kịch bản và xem 4 giao diện của các màn chính.

### Non-Functional Requirements

- CPU (MacBook Air M2, máy rảnh, đo bằng `top -pid`, bỏ mẫu đầu, ≥10 mẫu):
  - Thu gọn, chuột đứng yên: ≤ 0,5% (giữ như hiện tại).
  - Thu gọn, rê chuột xa notch: **≤ 1,5%** (từ 6,0%).
  - Notch mở, chuột trên notch, không nhạc: ≤ 1,5%.
  - Desktop pet bật + rê chuột xa: không cao hơn số đã đo ở commit `06f2e8f` (17–25%) và mục tiêu ≤ 15%.
- Không thêm timer chạy liên tục; mọi nhịp mới phải dừng khi notch thu gọn.
- Main thread không bị chặn > 50 ms trong các thao tác thường (mở notch, đổi tab, đổi theme, mở Cài đặt).

## Design Decisions

### 1. Lọc sự kiện chuột trước khi vào `tick()`
Will implement: đường đi nhanh cho `mouseMoved` khi notch thu gọn, chỉ gọi `tick()` đầy đủ khi chuột ở gần notch hoặc có việc cần làm, vì:
- Notch thu gọn chỉ cần biết chuột có tới gần vùng `lastHot` (mở rộng thêm ~120 pt) hay sang màn hình khác không. Phép thử này là so sánh hình chữ nhật, rẻ hơn `tick()` hàng chục lần.
- Vẫn gọi `tick()` đầy đủ khi: nhấn/thả chuột, đang kéo file, có thẻ thông báo, có yêu cầu quyền Claude, notch đang mở, chuột đổi màn hình.
- Gộp nhiều `mouseMoved` trong cùng một khung hình thành một lần xử lý (cờ "đã hẹn" + `DispatchQueue.main.async`), để chuột 120 Hz không làm việc gấp đôi.
- Đánh đổi: thêm một nhánh logic cần giữ đồng bộ với cách tính `hot` trong `tick()`. Giảm rủi ro bằng cách dùng chính `lastHot` mà `tick()` đã tính.

### 2. Tách "mắt nhìn" và "tâm trạng" của thú cưng
Will implement: `updatePetLook()` chạy theo chuột (chỉ khi `settings.showPet`, dùng `petX` đã cache), `updatePetMood()` chạy theo `petTimer` 30 s và theo sự kiện (yêu cầu quyền, nhạc phát/dừng), vì:
- Truy vấn `CGEventSource.secondsSinceLastEventType` và `RaiCare.refresh` không cần chạy mỗi lần chuột nhúc nhích (RaiCare đã tự chặn 5 s).
- `petX` chỉ đổi khi `wingLayout`/kích thước notch đổi, nên cache theo các `@Published` liên quan thay vì tính lại mỗi sự kiện.

### 3. Hẹn giờ có thẻ thế hệ
Will implement: với các `asyncAfter` đụng tới trạng thái notch, dùng một bộ đếm thế hệ (cách `welcomeToken` đang làm) hoặc `DispatchWorkItem` có huỷ, vì:
- Closure chạy trễ phải tự bỏ qua nếu trạng thái đã đổi (notch đã đóng rồi mở lại, đã đổi tab, thẻ đã bị thay).
- Không đổi hàng loạt 83 chỗ: chỉ làm những chỗ đụng tới kích thước, mở/đóng, thẻ, peek, khay (danh sách ở mục Files Changed). Chỗ nào chỉ chạy animation một lần thì để nguyên.

### 4. Xem nhanh 4 giao diện bằng ảnh PNG
Will implement (đề xuất, cần chủ repo chọn): chế độ chụp ảnh bật bằng biến môi trường `ROOST_SNAPSHOT_DIR`, render các màn chính bằng `ImageRenderer` cho Default / Pixel / Cassette / Van Gogh rồi thoát, vì:
- CLAUDE.md nói không chụp màn hình được từ shell, hiện phải viết hook debug tạm rồi gỡ. Một chế độ cố định giúp mỗi thay đổi UI đều xem được 4 theme.
- Màn chụp: notch thu gọn (có nhạc / không nhạc), tab Media, tab Khay (rỗng và có file), thẻ Claude xin quyền, thẻ câu hỏi, thẻ thông báo, chuỗi rất dài (tên bài, tên file tiếng Việt có dấu).
- Phương án khác: giữ cách "hook debug tạm" như hiện tại. Rẻ hơn nhưng phải viết lại mỗi lần và dễ quên gỡ.
- Đánh đổi: thêm code chạy được trong bản release (chỉ khi có biến môi trường). Không đọc Keychain, không mở socket, không gọi mạng trong chế độ này.

### 5. Kịch bản đo CPU nằm trong repo
Will implement: `scripts/perf-check.sh` + `scripts/synth-input.swift` (gộp hai công cụ `wiggle`/`typer` đã dùng khi tối ưu desktop pet), vì:
- Số đo hiện nằm rải rác trong lịch sử chat và checklist. Một lệnh in bảng so với ngưỡng giúp phát hiện hồi quy trước khi phát hành.
- Kịch bản: rảnh, rê chuột xa, rê chuột trên notch, notch mở (qua notification `io.github.letoan1.roost.toggle`), gõ phím, desktop pet bật.

### 6. Canh main thread bằng watchdog tự chọn
Will implement: `MainThreadWatchdog` chỉ bật khi có `ROOST_WATCHDOG=1`, ghi `os_log` khi main thread bận > 50 ms, vì:
- Không có Instruments (chỉ Command Line Tools). Cần cách thấy chỗ giật mà không phải đoán.
- Tắt mặc định nên không tốn gì với người dùng.

## Technical Design

### 1. Core Components

```swift
// NotchController: đường đi nhanh cho sự kiện chuột
private var tickScheduled = false
private func onMouseEvent(_ type: NSEvent.EventType) {
    if type != .mouseMoved || needsFullTick { return scheduleTick() }
    let p = NSEvent.mouseLocation
    if lastHot.insetBy(dx: -120, dy: -120).contains(p) || screenChanged(p) { return scheduleTick() }
    if settings.showPet { updatePetLook(p) }   // rẻ: một phép trừ + bucket trong PetState
}
private var needsFullTick: Bool {
    model.expanded || model.alert != nil || permissions.current != nil || fileDragActive || wasLeftDown
}

// Thẻ thế hệ cho hẹn giờ
private var expandGeneration = 0   // tăng mỗi lần setExpanded đổi giá trị
```

```swift
// MainThreadWatchdog (tự chọn): luồng nền ping main mỗi 50 ms, ghi log nếu main không trả lời kịp.
final class MainThreadWatchdog { static func startIfRequested() }
```

### 2. Data Models

- Không có model dữ liệu mới. Không đổi khoá UserDefaults.

### 3. Integration Points

- `PetState.setLook` đã lọc theo bucket (`Pet.swift:40-43`), `RaiCare.refresh` đã chặn 5 s (`RaiCare.swift:120-123`): giữ nguyên, chỉ bớt số lần gọi.
- `CapsLockWatcher` đã có monitor `flagsChanged` (`SystemWatchers.swift:147-160`): bỏ `capsLock.check()` khỏi mỗi `tick()`, chỉ giữ lúc thức dậy / đổi app (cần thử trước: có thể đang dùng để bắt Caps Lock đổi trong lúc app khác giữ phím).
- Desktop pet (`DesktopPetView`) đã có nhịp riêng, không đụng tới trong plan này.

### 4. Files Changed

- `Sources/Notch/NotchController.swift`
  - monitor chuột toàn cục / cục bộ (dòng 160-169): chuyển sang `onMouseEvent`
  - `petTimer` (dòng 298-303): gọi `updatePetMood()`
  - `tick()` (dòng 654-735): bỏ `capsLock.check()` (655), `updatePet()` (659); tính `wingLayout()` một lần (706)
  - `updatePet()` (dòng 995-1020): tách thành `updatePetLook` / `updatePetMood`, cache `petX`
  - `fastPoll` / `scheduleHover` (dòng 1197-1215): đo lại; nếu poll khi mở còn ≥ 1% thì đổi sang timer một lần cho `closeGrace` + sự kiện chuột, giữ poll khi đang kéo file
  - `wingLayout()` (dòng 1238-1241): cache theo các giá trị đầu vào
  - hẹn giờ cần thẻ thế hệ: dòng 457, 829, 923, 1099, 1126, 1261, 1300, 1368
- `Sources/Notch/SystemWatchers.swift` (CapsLockWatcher dòng 141-160): thêm `check()` lúc thức dậy nếu cần
- `Sources/Notch/FaceUnlockController.swift` (dòng 128-143): huỷ `contentView` của overlay khi ẩn, tạo lại khi hiện
- `Sources/Notch/NowPlaying.swift` (hẹn giờ dòng 451, 482, 872, 949, 968): kiểm tra bài hiện tại còn đúng trước khi áp kết quả
- `Sources/Notch/Pet.swift` (dòng 212, 423-424, 910): huỷ hẹn giờ khi đổi tâm trạng / tắt thú cưng
- `Sources/Notch/FlyIn.swift` (dòng 35, 125-131): bỏ qua nếu khay đã đóng hoặc notch đã thu
- `Sources/Notch/Cassette.swift` (dòng 49): thu `TimelineView` 1 s về đúng phần bộ đếm + lượng băng
- `Sources/Notch/ClaudeCardParts.swift` (dòng 63): thu `TimelineView` về đúng vòng đếm ngược
- `Sources/Notch/LyricsViews.swift` (dòng 419): đo; nếu tốn ≥ 2% thì hạ 30 khung/giây hoặc chỉ chạy lúc dòng đang chuyển
- `Sources/Notch/MainThreadWatchdog.swift` (mới)
- `Sources/Notch/SnapshotRenderer.swift` (mới, nếu chọn quyết định 4)
- `Sources/Notch/main.swift`: gọi `MainThreadWatchdog.startIfRequested()` và chế độ chụp ảnh khi có biến môi trường (chỗ khởi động app)
- `scripts/perf-check.sh` (mới), `scripts/synth-input.swift` (mới)
- `docs/RELEASE-CHECKLIST.md` (bảng CPU mục 1): cập nhật số đo mới
- `CLAUDE.md` (mục Build và chạy, mục Khi kiểm tra): một dòng cho `perf-check.sh`, một dòng cho `ROOST_SNAPSHOT_DIR`

## Implementation Plan

1. Phase 0: Mốc đo
   - Viết `scripts/synth-input.swift` (rê chuột vòng tròn, gõ Shift trái/phải) và `scripts/perf-check.sh` (in bảng: kịch bản, trung bình, cao nhất, ngưỡng, đạt/không).
   - Chạy trên bản hiện tại, lưu số vào checklist làm mốc. Trước khi đổi cài đặt để đo: `defaults export io.github.letoan1.roost <file>`, xong trả lại.

2. Phase 1: Đường chuột (lợi lớn nhất)
   - `onMouseEvent` + gộp theo khung hình; tách `updatePetLook` / `updatePetMood`; cache `wingLayout()` và `petX`; bỏ `capsLock.check()` khỏi `tick()`.
   - Đo lại kịch bản "rê chuột xa" (mục tiêu ≤ 1,5%) và thử tay: hover mở/đóng, rê sát mép, kéo file từ Finder vào notch, đổi màn hình ở chế độ "Theo con trỏ", mắt thú cưng.

3. Phase 2: Notch mở và animation
   - Đo poll 30 Hz khi mở; chỉ thay bằng timer một lần nếu còn ≥ 1%.
   - Thu nhỏ phạm vi `TimelineView` ở Cassette và thẻ Claude; đo `LyricsViews` khi đang phát.
   - Mỗi thay đổi: đo bằng `perf-check.sh` + `sample` trên cả 4 theme.

4. Phase 3: Chống lỗi UI
   - Thẻ thế hệ / huỷ hẹn giờ cho các `asyncAfter` trong danh sách.
   - Huỷ `contentView` của overlay mở khoá bằng khuôn mặt khi ẩn.
   - Thêm `MainThreadWatchdog` (tự chọn), chạy một buổi dùng thường với `ROOST_WATCHDOG=1`, sửa chỗ nào > 50 ms.

5. Phase 4: Xem 4 giao diện
   - (Nếu chủ repo chọn quyết định 4) `SnapshotRenderer` + biến môi trường; render bộ màn chính × 4 theme ra PNG để so trước/sau.
   - Cập nhật `docs/RELEASE-CHECKLIST.md` và CLAUDE.md.

## Testing Strategy

Repo chưa có test target và build chỉ có Command Line Tools; logic cần kiểm tra chủ yếu gắn với AppKit/sự kiện chuột. Không thêm unit test trong plan này, kiểm bằng kịch bản đo và danh sách thử tay.

### Unit Tests
- Không thêm.

### Integration Tests
- `scripts/perf-check.sh` (chạy trên app đã cài):
  1. Thu gọn, chuột đứng yên: ≤ 0,5%
  2. Thu gọn, rê chuột xa notch: ≤ 1,5%
  3. Thu gọn, rê chuột qua lại sát notch: ghi số, không có ngưỡng
  4. Notch mở, chuột trên notch, không nhạc: ≤ 1,5%
  5. Gõ phím liên tục, desktop pet tắt: ≤ 1%
  6. Desktop pet bật, rê chuột xa: ≤ 15%
- Thử tay (mỗi mục trên Default / Pixel / Cassette / Van Gogh):
  1. Rê vào/ra notch thật nhanh 20 lần: không kẹt mở, không chớp
  2. Mở notch rồi đổi tab liên tục trong lúc animation chưa xong: kích thước đúng tab cuối
  3. Kéo file từ Finder vào notch thu gọn, vào notch đang mở, thả ra ngoài
  4. Thẻ thông báo và thẻ Claude xin quyền tới cùng lúc
  5. Tên bài / tên file rất dài, tiếng Việt có dấu: không tràn, không cắt dấu
  6. Cắm/rút màn hình ngoài, đổi độ phân giải, máy ngủ rồi thức: notch đúng chỗ trên mỗi màn
  7. Bật/tắt Caps Lock trong lúc app khác đang focus: thẻ Caps Lock vẫn hiện
  8. Khoá máy với mở khoá khuôn mặt bật, mở khoá, khoá lại 3 lần: overlay hiện đúng, CPU về 0 sau khi mở khoá

## Observability

### Logging
- `MainThreadWatchdog`: `os_log` category `watchdog`, mức `.fault` khi main bận > 50 ms, kèm thời lượng. Chỉ khi `ROOST_WATCHDOG=1`.

### Metrics
- Bảng CPU của `perf-check.sh` lưu vào `docs/RELEASE-CHECKLIST.md` mỗi lần phát hành.

## Future Considerations

### Potential Enhancements
- Chuyển hover khi notch mở sang `NSTrackingArea` hoàn toàn nếu Phase 2 cho thấy vẫn còn tốn.
- Chạy `perf-check.sh` tự động trước `scripts/make-dmg.sh`.

### Known Limitations
- Mức sàn của monitor chuột toàn cục (đo 2026-12-06, chuột giả 120 Hz): một app rỗng chỉ có `addGlobalMonitorForEvents(.mouseMoved)` tốn 0,8–2,1% tuỳ lần đo. Thêm loại sự kiện, monitor cục bộ, `flagsChanged` hay một panel ở đỉnh màn hình không làm tăng thêm. Phần này là AppKit/SkyLight giải mã sự kiện từ WindowServer, sửa `tick()` không giảm được. Vì vậy ngưỡng 1,5% cho "rê chuột xa" chỉ đạt được nếu bỏ hẳn monitor `mouseMoved` khi chuột ở xa (cần một nguồn báo "chuột tới gần" khác, chưa có cách không dùng timer).
- Sau Phase 1, rê chuột xa: 4,3% khi bật thú cưng trên notch, 3,2% khi tắt; phần riêng của Roost ~1,2%, thú cưng ~1,1% (vẽ lại khi hướng nhìn đổi bậc).
- `CountdownBadge` (`ClaudeCardParts.swift:63`) đã chỉ vẽ lại huy hiệu, không cần sửa. Cassette (`Cassette.swift:49`): bộ đếm và lượng băng hai trục đều đổi theo giây, thu phạm vi không lợi. Lời bài hát 60 fps chỉ chạy cho dòng đang hát khi nhạc phát; chưa đo (cần có nhạc).
- Số đo phụ thuộc máy (M2) và màn hình (60 Hz); máy 120 Hz sẽ có nhiều sự kiện chuột hơn.
- Còn ~8% khi rê chuột lúc desktop pet bật nằm ở `NotchController` (đã thấy trong lần tối ưu pet); Phase 1 xử lý luôn phần này.
- Không có cách đo hitch theo khung hình nếu không có Instruments; watchdog chỉ bắt chỗ chặn main > 50 ms.

## Dependencies

### Development Dependencies
- Command Line Tools (swift, `top`, `sample`). Công cụ tạo sự kiện chuột/phím cần quyền Trợ năng cho Terminal.

## Security Considerations
- Chế độ chụp ảnh và watchdog không đọc Keychain, không mở socket, không gọi mạng. Ảnh chụp dùng dữ liệu giả, không có tên bài / file thật của người dùng.

## Rollout Strategy
1. Development: nhánh `perf/smoothness` từ `main`, mỗi phase một commit.
2. Testing: `./build.sh install` chỉ khi chủ repo bảo build; `scripts/perf-check.sh` đạt ngưỡng; chạy hết danh sách thử tay.
3. Pull request vào `main` (không push thẳng), hỏi trước khi commit / push.
4. Dùng thử trên máy chủ repo vài ngày trước khi đóng gói.
5. Phát hành: chủ repo chạy `scripts/make-dmg.sh`, đăng GitHub Release, `scripts/bump-cask.sh`. Agent không tự phát hành.

## References
- `docs/RELEASE-CHECKLIST.md` (số đo 2026-11-14)
- Commit `06f2e8f` (giảm CPU desktop pet), `docs/KEYCHAIN.md`
- CLAUDE.md: quy tắc CPU khi thu gọn, huỷ `contentView` của cửa sổ ẩn, kiểm tra cả 3 theme
