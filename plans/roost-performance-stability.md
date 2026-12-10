# Kế hoạch tối ưu hiệu năng và độ ổn định UI của Roost

## Current Context

- Phạm vi là app macOS. Ưu tiên thao tác trên notch, nhiều màn hình và vòng đời cửa sổ phụ. Gương, nhạc và thú cưng là các luồng cần đo riêng. Portal, TeamLink và Rái được kiểm ở chỗ chúng tương tác với notch.
- `NotchController` gọi `tick()` từ monitor chuột local/global, một số thay đổi dữ liệu và timer 30 Hz. Một lượt có thể đọc hình học màn hình, đọc trạng thái kéo thả, cập nhật thú cưng và xét focus. Khi notch mở, timer có thể tiếp tục chạy lúc chuột đứng yên. [Nguồn sự kiện](../Sources/Notch/NotchController.swift#L161), [`tick()`](../Sources/Notch/NotchController.swift#L654), [timer](../Sources/Notch/NotchController.swift#L1197).
- Mỗi màn hình có một `NotchRootView` quan sát nhiều store dùng chung. Đổi theme hoặc ngôn ngữ dựng lại hosting view. Khi đổi màn hình hoặc trả focus, mã hiện tại có đường truy cập màn hình/slot bằng giá trị bắt buộc và tác vụ chạy trễ trên panel đã chụp lại. Đây là các rủi ro cần tái hiện qua dock, Spaces và sleep/wake. [Root view](../Sources/Notch/NotchView.swift#L3), [layout](../Sources/Notch/NotchController.swift#L592), [trả focus](../Sources/Notch/NotchController.swift#L822).
- Các view Gương theo theme dùng chung một `CameraMirror` và gọi `start()`/`stop()` theo vòng đời view. Desktop pet đã có cơ chế đổi nhịp vẽ và dừng khi rảnh. Thanh tiến độ nhạc đã dùng Core Animation. Giữ các tối ưu hiện có và đo lại trên HEAD `93686ac`. [Gương](../Sources/Notch/CameraMirror.swift#L81), [desktop pet](../Sources/Notch/DesktopPetView.swift#L326), [tiến độ nhạc](../Sources/Notch/NotchView.swift#L854).
- Checklist ngày 14/11 từng ghi nhận CPU và footprint tăng khi mở nhạc, khay và camera. Số liệu đo lúc đó dùng mã cũ. Baseline cùng máy, cùng kịch bản là bước đầu của đợt triển khai. [Checklist phát hành](../docs/RELEASE-CHECKLIST.md#L3), [script benchmark](../scripts/bench.sh#L1).

## Requirements

### Functional Requirements

- Rê chuột, bấm, dùng phím tắt và kéo file mở notch đúng màn hình. Chuyển hướng giữa đang mở và đang đóng có kết quả nhất quán. Chỉ một notch được mở tại một thời điểm.
- Giữ thứ tự ưu tiên hiện có giữa yêu cầu Claude, các panel, khay và tab. Khi một thẻ chen vào, focus và thao tác luôn gắn đúng nội dung đang hiện. Giữ bản nháp theo cơ chế của panel tương ứng.
- Các tác vụ có thể lỗi hiện trạng thái rõ tại chỗ và phục hồi khi điều kiện cho phép. Camera, lớp phủ, monitor bàn phím và animation dừng theo vòng đời tương ứng.
- Giữ tương thích macOS 14+, Apple Silicon và Intel. Kiểm Mặc định, Pixel, Cassette, Béret và cấu hình cũ đang dùng Van Gogh, ở tiếng Việt và tiếng Anh. Nhãn và lỗi mới dùng `L(...)`.

### Non-Functional Requirements

Các ngưỡng dưới đây là mục tiêu đề xuất, sẽ đối chiếu sau khi có baseline theo từng loại máy.

| Chỉ số | Ngưỡng nghiệm thu |
|---|---|
| CPU khi thu gọn, đứng yên | Trung bình ≤ 0,5% cho Roost trong 60 giây, ở cấu hình mặc định, nhạc dừng và desktop pet tắt. Ghi riêng CPU tiến trình phụ và đo thêm ca adapter mất kết nối. |
| Phản hồi mở, đóng và đổi tab | P95 từ lúc nhận thao tác hợp lệ đến frame UI đầu tiên thay đổi ≤ 50 ms ở màn hình 60 Hz, sau warm-up, ít nhất 30 mẫu mỗi thao tác. Đo thời gian chờ hover theo cài đặt riêng. |
| Độ mượt | Trong trace 60 Hz, ít nhất 95% frame của các chuyển cảnh phổ biến có khoảng cách ≤ 20 ms. Dùng thêm màn hình 120 Hz để kiểm hành vi theo refresh rate và bắt hitch lặp lại, ghi riêng kết quả từng màn hình. |
| CPU khi mở/chuyển tab hoặc dùng pet | Nhắm giảm ≥ 25% ở kịch bản đã profile thấy điểm nghẽn và baseline > 2% CPU. Mọi tab được đo lại sau mỗi PR liên quan. |
| Footprint và tài nguyên | Sau 5 vòng warm-up, đo ở vòng 10/20/30, chờ 30 giây sau mỗi đợt. Footprint cuối nằm trong +15 MB so với sau warm-up, không có xu hướng tăng liên tục. Xác nhận camera của Gương, display link, input monitor và panel ẩn được dọn khi kết thúc tác vụ. |
| Độ ổn định | 0 crash, treo ứng dụng, panel vô hình chặn click, kẹt focus hoặc gửi trùng quyết định Claude trong ma trận kiểm thử bắt buộc. |

## Design Decisions

### 1. Xử lý dựa trên sự kiện và deadline

- Giữ `NotchController` làm đầu mối của panel. Tách tính toán hover/focus/panel thành các quyết định có thể kiểm thử. Ưu tiên xử lý bấm, nhả, kéo thả và yêu cầu mới ngay. Với mouse move, có thể gộp các cập nhật thuần hiển thị nếu trace xác nhận dư việc.
- Dùng deadline một lần cho hover dwell và close grace. Giữ lấy mẫu có điều kiện ở những ca AppKit thiếu tín hiệu, như xác định trạng thái drag hoặc Quick Look đóng. Dừng khi lý do lấy mẫu hết hiệu lực.
- Thực hiện chuyển trạng thái UI trên main actor. Gắn tác vụ trì hoãn với slot và phiên chuyển trạng thái, kiểm lại trước khi áp dụng. Hình học dùng cho hiển thị và hit-testing lấy từ cùng một bộ đầu vào và được cập nhật khi đầu vào đổi.

### 2. Giảm phạm vi cập nhật và tách vòng đời tài nguyên

- Profile trước khi chuyển subscription xuống view con. Ưu tiên các cập nhật có tần suất cao như trạng thái phát, đồng hồ, streaming và vị trí con trỏ. Chỉ publish phần dữ liệu UI thực sự đổi. Ảnh và dữ liệu tốn CPU được xử lý ngoài main actor nếu trace cho thấy chúng chặn UI.
- Khung notch và nội dung tiếp tục tách biệt về kích thước. Ưu tiên hiệu ứng layer đã có, thu hẹp animation vào phần đang đổi và hỗ trợ Reduce Motion. Giữ chữ, trạng thái và vùng bấm dễ theo dõi khi người dùng đảo thao tác giữa chừng.
- Một nguồn quyết định Gương đang hiển thị để quản lý camera. Tuần tự hóa cấu hình, start và stop trên queue camera. Chỉ phiên hiện tại được xuất bản frame hoặc trạng thái lỗi. Áp dụng quy tắc theo vòng đời tương tự cho display link, input monitor và observer của panel phụ.

## Technical Design

### 1. Core Components

- `NotchController` / `NotchSlot` dùng các hàm quyết định hover, nội dung ưu tiên và focus dựa vào sự kiện. Khi tháo màn hình, đóng menu và vùng chắn click của slot cũ, nhả focus, hủy việc chạy trễ rồi chuyển nội dung còn hiệu lực sang một màn hình hợp lệ. Nếu danh sách màn hình tạm rỗng, tạm dừng UI và dựng lại khi màn hình xuất hiện.
- `NotchRootView` / `ExpandedView` giữ cấu trúc hiện tại. Di chuyển subscription theo kết quả trace. Với câu hỏi dài, cuộn phần nội dung và giữ các nút hành động trong vùng hiển thị. Menu cần giới hạn kích thước trước khi kẹp vào `visibleFrame`. Giữ lối vào Cài đặt ở cấu hình tắt hết tab.
- `CameraMirror` có trạng thái phiên rõ ràng. View theo theme hiển thị trạng thái chung và hành động phù hợp. `DesktopPetView` giữ nhịp thích ứng hiện có, đo khả năng ngừng đánh thức từ con trỏ ở xa và kiểm tra dọn input đang giữ sau wake/lock.

### 2. Data Models

- Dùng `NotchModel` và ID màn hình hiện có. Trạng thái UI tạm thời cần biết slot đang hoạt động, nội dung đang hiện, nơi giữ focus và mã định danh của lần chuyển trạng thái. Đổi mã khi thay slot, chuyển panel hoặc đảo mở/đóng. Callback chỉ áp dụng nếu mã còn khớp.
- Trạng thái Gương cần phân biệt đang mở, đã có hình, thiếu quyền và camera không khả dụng. Mỗi lần mở có một ID phiên để kiểm tra callback. Các trạng thái này chỉ tồn tại trong bộ nhớ.

### 3. Integration Points

- AppKit tiếp nhận mouse, keyboard, drag, thay đổi màn hình, Spaces và sleep/wake. Dùng lại cơ chế `RoostMenu`, `TrayQuickLook` và `AlertCenter` để nhận biết panel đang tương tác.
- Claude tiếp tục dùng request ID và socket hiện có. Ưu tiên thẻ đến từ `PermissionCenter`, gửi tối đa một quyết định mỗi ID và trả về luồng chờ hiện có khi app hoặc hook ngắt. Luồng nhạc tiếp tục nhận dữ liệu từ `NowPlaying` và MediaRemote, giữ chế độ dự phòng AppleScript.

### 4. Files Changed

Các dòng dưới đây theo HEAD lúc khảo sát. Những mục P2 chỉ sửa khi có lỗi tái hiện được hoặc trace chỉ đến đường chạy đó.

| Ưu tiên | File và điểm sửa |
|---|---|
| P0 — đo và xác minh | [`scripts/bench.sh:7`](../scripts/bench.sh#L7) ghi đúng PID/build, trạng thái xác nhận, CPU tiến trình phụ và footprint. [`NotchController.swift:654`](../Sources/Notch/NotchController.swift#L654) và [`NotchView.swift:158`](../Sources/Notch/NotchView.swift#L158) thêm mốc trace ở đường tương tác và trình bày. |
| P0 — trạng thái và focus | [`NotchController.swift:599`](../Sources/Notch/NotchController.swift#L599) layout/đổi màn hình, [dòng 800](../Sources/Notch/NotchController.swift#L800) focus, [dòng 1204](../Sources/Notch/NotchController.swift#L1204) lịch hover, [dòng 1332](../Sources/Notch/NotchController.swift#L1332) mở/đóng. [`NotchModel.swift:123`](../Sources/Notch/NotchModel.swift#L123) kích thước và hình học. [`main.swift:62`](../Sources/Notch/main.swift#L62) nối lệnh self-test cho các quyết định trạng thái thuần, theo mẫu self-test đang có. `Sources/Notch/NotchPresentationSelfTest.swift` là file mới. |
| P1 — bố cục và chuyển cảnh | [`NotchView.swift:3`](../Sources/Notch/NotchView.swift#L3) subscription và animation, [dòng 337](../Sources/Notch/NotchView.swift#L337) header/nội dung. [`QuestionCard.swift:75`](../Sources/Notch/QuestionCard.swift#L75) bố cục lựa chọn. [`RoostMenu.swift:112`](../Sources/Notch/RoostMenu.swift#L112) đặt và giới hạn menu. |
| P1 — camera | [`CameraMirror.swift:57`](../Sources/Notch/CameraMirror.swift#L57) quyền/vòng đời và [dòng 156](../Sources/Notch/CameraMirror.swift#L156) trạng thái frame/dọn tài nguyên. Các chỗ dùng camera theo theme ở [`MirrorView.swift:37`](../Sources/Notch/MirrorView.swift#L37), [`CassetteExtras.swift:470`](../Sources/Notch/CassetteExtras.swift#L470), [`PixelTabs.swift:601`](../Sources/Notch/PixelTabs.swift#L601) và [`VanGoghTabs.swift:473`](../Sources/Notch/VanGoghTabs.swift#L473). |
| P2 — điểm nóng đã đo | [`NotchView.swift:1018`](../Sources/Notch/NotchView.swift#L1018) cập nhật thanh tiến độ, [dòng 1242](../Sources/Notch/NotchView.swift#L1242) vòng đời sóng nhạc. [`NowPlaying.swift:458`](../Sources/Notch/NowPlaying.swift#L458) kết quả/nhịp retry của nguồn dự phòng. [`DesktopPet.swift:154`](../Sources/Notch/DesktopPet.swift#L154) vòng đời panel/input. [`DesktopPetView.swift:96`](../Sources/Notch/DesktopPetView.swift#L96) đánh thức theo con trỏ và [dòng 326](../Sources/Notch/DesktopPetView.swift#L326) nhịp render. [`Pet.swift:46`](../Sources/Notch/Pet.swift#L46) lịch hoạt ảnh pet trên notch. [`SettingsWindow.swift:152`](../Sources/Notch/SettingsWindow.swift#L152) vòng đời hosting view Cài đặt nếu profile còn công việc khi cửa sổ đóng. |

## Implementation Plan

1. **P0a — Đo trước khi đổi.** Build release từ HEAD và đo ba lượt cùng máy, cùng cài đặt. Ghi mở nguội/mở lại riêng. Chạy idle, mở Khay/Media, nhạc đang phát/đã dừng, camera, và desktop pet tắt/bật khi gõ hoặc kéo. Xác nhận benchmark bắt đúng trạng thái. Đối chiếu trace với báo cáo cũ và ghi lại các lỗi tái hiện được.
2. **P0b — Ổn định lõi tương tác.** Bỏ đường giả định luôn có màn hình, bảo vệ tác vụ chạy trễ, chuẩn hóa chuyển slot và handoff focus, thay poll chung bằng sự kiện/deadline. Chạy self-test và ma trận P0 trước khi sửa hiệu ứng.
3. **P1 — Sửa các ca UI dễ vỡ.** Thu hẹp animation và subscription theo trace. Sửa tràn/chặn click ở header, thẻ và menu. Kiểm Reduce Motion. Làm rõ vòng đời và lỗi của Gương, đo thời gian có frame đầu và xác nhận dừng khi bị che hoặc đóng. Có thể tách PR Gương khỏi PR bố cục.
4. **P2 — Tối ưu theo kết quả.** Xử lý các điểm nóng còn đo được ở nhạc, pet hoặc cửa sổ phụ. Lặp lại benchmark và kiểm regression sau từng thay đổi. Kết thúc khi các mốc P0/P1 đạt và số đo P2 không còn chỉ ra điểm nóng trong phạm vi đợt này.

## Testing Strategy

### Unit Tests

- Self-test quyết định hover/close với mốc thời gian giả định. Kiểm giữ chuột, mở bằng click, vào/rời vùng hover trước hạn, hủy drag và đảo mở/đóng trước khi callback cũ tới.
- Kiểm chuyển slot với 0/1/nhiều màn hình, giữ màn hình đang tương tác nếu còn hợp lệ. Kiểm focus khi Quick Look đang giữ key, khi Claude tới trên một panel nhập liệu và khi slot cũ bị gỡ.
- Kiểm kiểu sự kiện đến muộn với phiên camera cũ và chuyển trạng thái giữa thiếu quyền, có quyền, timeout và đóng. Dùng trạng thái giả lập, camera thật thuộc bài kiểm tích hợp.

### Integration Tests

| Tình huống | Kết quả cần thấy |
|---|---|
| **P0** — 30 lần mở/đóng xen kẽ hover, bấm và phím tắt. Lướt qua để bấm menu bar, đổi tab giữa chuyển cảnh và rời/rê lại mép notch. | UI phản hồi đúng hướng cuối cùng. Vùng bấm khớp nội dung hiển thị và click bên ngoài vẫn tới app bên dưới. Notch không nháy hay mắc giữa hai trạng thái. |
| **P0** — Cắm/rút màn hình khi mở Gương, menu hoặc Quick Look. Đổi màn hình chính và độ phân giải, chuyển Space/full-screen, sleep/wake. | Panel và vùng bấm nằm đúng màn hình. Cửa sổ cũ ngừng nhận input. Khi không có màn hình hợp lệ, UI chờ và trở lại sau khi macOS báo màn hình. |
| **P0** — Claude đến khi đang nhập tiếng Việt, mở menu, kéo file hoặc xem Quick Look. Gửi hai yêu cầu, xử lý trong terminal, để một yêu cầu hết hạn. Bấm hai lần hoặc bấm Enter khi thẻ vừa đổi. | Đúng thẻ và tối đa một quyết định mỗi request. Focus về đúng ô hiện tại hoặc app trước đó. Khi hook ngắt, Claude tiếp tục luồng hỏi của nó. Dùng `scripts/demo-claude.sh` cho thẻ giả cơ bản. |
| **P0** — Kéo file/link/ảnh qua hai màn hình, hủy bằng Esc hoặc thả ngoài đích, kéo từ Finder rồi mở Quick Look. | Tín hiệu kéo dọn sạch sau khi thả/hủy. Thả thành công lưu đúng một lần. Notch không thu giữa lúc đang kéo và không nuốt phím của Quick Look. |
| **P1** — Từ chối/cấp lại quyền camera, thiếu camera, camera bị ngắt hoặc không có frame. Đổi theme, đổi tab, nhận thẻ Claude, khóa màn hình khi camera đang khởi động. | Hiện trạng thái hoặc nút phù hợp (`Mở Cài đặt` khi thiếu quyền, `Thử lại` khi thiết bị lỗi). Đèn camera của Gương tắt khi tab bị che/đóng, callback cũ không ghi đè trạng thái. Không xung đột với Face Unlock khi đã bật. |
| **P1** — Tên file, câu hỏi và mô tả dài có dấu, màn hình hẹp, cỡ Gọn/Vừa/Rộng, Light/Dark, Reduce Motion, VoiceOver và bàn phím. Đổi theme/ngôn ngữ lúc notch mở, tắt tab đang dùng hoặc tắt hết tab. | Nút thiết yếu trong màn hình và có tên đọc được. Nội dung dài cuộn độc lập. Tab hợp lệ được chọn hoặc hiện hướng dẫn bật tab. Kiểm đủ 4 theme chọn được và cấu hình Van Gogh cũ. |
| **P1/P2** — Đổi bài hoặc nguồn khi đang tua, kill adapter trên máy thử, mất mạng khi Rái trả lời/TeamLink gửi, tắt hoặc thu hồi quyền input của desktop pet trong lúc giữ phím. | Nhạc phục hồi đúng nguồn sau khi adapter trở lại. Kết quả đến muộn không ghi đè nội dung mới. Rái/TeamLink hiển thị trạng thái hiện có và bản nháp còn dùng được. Pet không kẹt phím, giữ màn hình đúng hoặc dừng theo cài đặt. |

- Chạy ma trận P0 trên Apple Silicon và Intel, có màn hình ngoài. Kiểm macOS 14.x và macOS chính trên máy thử hiện tại, với notch thật và màn hình không notch. Dùng một cấu hình tải cao (nhạc + pet + màn hình ngoài) cho lượt chạy dài ít nhất 60 phút. Lưu video/trace hoặc ảnh cho ca dễ lỗi và ghi rõ cấu hình từng lượt.

## Observability

### Logging

- Dùng signpost cục bộ cho input → UI, đổi slot/focus, camera start → frame đầu/stop. Log lỗi theo loại sự kiện và nguyên nhân, giới hạn tần suất. Lấy trace trên build release bằng công cụ phù hợp trên máy đo. Giữ luồng báo crash do người dùng chủ động gửi. [Luồng báo crash](../Sources/Notch/CrashReport.swift#L11).

### Metrics

- Dùng `top`, `footprint`, `sample` và `scripts/bench.sh` cho CPU, footprint và main thread. Kết hợp trace frame nếu có Instruments, hoặc quay tốc độ phù hợp trên máy kiểm thử để xác nhận frame đầu và hitch. Ghi rõ công cụ đo, phiên bản, kiến trúc, refresh rate, nguồn điện, theme và tính năng bật.
- So sánh median của ba lượt và P95 độ trễ theo từng kịch bản. Khi regress, đính kèm kịch bản, build và trace vào PR để xác định nguyên nhân trước khi gộp.

## Future Considerations

### Known Limitations

- Bộ đệm do macOS/Vision giữ có thể nâng mức footprint sau lần mở Gương đầu tiên. Nghiệm thu dựa trên mức sau warm-up, xu hướng qua các vòng và việc dọn đúng tài nguyên Roost sở hữu. Chỉ cân nhắc tiến trình riêng nếu trace mới xác nhận bộ nhớ là vấn đề còn đáng kể.

## Dependencies

### Development Dependencies

- SwiftPM và `./build.sh` theo `CLAUDE.md`. Instruments dùng trên máy có Xcode nếu cần phân tích frame chi tiết. Chạy kiểm tài nguyên và layout trên bản app ký đúng định danh, dùng tài khoản hoặc profile thử riêng cho thao tác cấp quyền hoặc đổi cấu hình.

## Security Considerations

- Giữ hành vi xin quyền theo cài đặt và thao tác của người dùng. Trace chỉ ghi thời lượng, trạng thái và mã lỗi. Loại khỏi dữ liệu đo nội dung clipboard, phím gõ, ảnh camera, token, tên file và nội dung Claude/Rái/TeamLink.

## Rollout Strategy

1. Tách PR theo P0, P1 và các điểm P2 đã xác nhận từ `origin/main`. Mỗi PR có build release và kiểm thử luồng liên quan. Lưu số đo trước/sau trong PR.
2. Chạy build ký nội bộ và bản DMG universal cho các máy trong ma trận. Thử nâng cấp từ bản đã phát hành với dữ liệu hiện có và xác nhận chữ ký/định danh, cài đặt, quyền và hook Claude.
3. Giữ bản DMG ký trước đó để tái hiện và đối chiếu. Nếu phát hiện lỗi P0 trong kiểm thử nội bộ, hoàn tác PR tương ứng và đo lại. Nếu lỗi đã tới người dùng, owner phát hành bản sửa theo luồng GitHub Releases/Sparkle với phiên bản tăng.
4. Trong 7 ngày sau phát hành, owner theo dõi lỗi người dùng gửi theo phiên bản, cấu hình màn hình và kịch bản. Ưu tiên trường hợp crash, kẹt focus, camera còn hoạt động hoặc mất thao tác.

## References

- [Quy ước build và UI của Roost](../CLAUDE.md), [checklist hiệu năng cũ](../docs/RELEASE-CHECKLIST.md), [script benchmark](../scripts/bench.sh), [kịch bản Claude giả](../scripts/demo-claude.sh).
