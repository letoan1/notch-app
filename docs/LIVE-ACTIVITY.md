# Live Activity cho Mac

Giống Live Activity trên iPhone: một việc đang diễn ra (đơn giao hàng, trận bóng, build CI, lệnh chạy lâu) nằm luôn trên cánh notch và tự cập nhật tới khi xong. Bất kỳ script, app hay dịch vụ nào trên máy đều gửi được qua lệnh `roost live` hoặc ghi thẳng một dòng JSON vào socket của Roost.

## Trên notch trông thế nào

- **Notch thu gọn**: bên trái là icon trong vòng tiến độ, bên phải là chữ ngắn (`2-1`, `8p`, `45%`, `3/5`). Đang có nhạc ở cánh trái thì cả hai gói vào cánh phải. Nhiều hoạt động cùng lúc thì hiện cái mới bắt đầu nhất kèm `+1`, `+2`.
- **Thẻ thả xuống**: lúc bắt đầu, lúc kết thúc, và lần cập nhật nào có `--alert` (ví dụ có bàn thắng, tài xế sắp tới).
- **Notch mở**: chip trên hàng tab; bấm vào để xem danh sách mọi hoạt động, bấm một dòng để mở link của nó, nút x để gỡ.
- **Kết thúc**: chuyển xanh (hoặc đỏ nếu `--tone red`), ở lại 8 giây (đổi bằng `--dismiss`) rồi tự gỡ.

CPU khi rảnh vẫn ~0%: không có timer chạy liên tục. Chữ đếm ngược / đếm lên vẽ lại mỗi phút bằng `TimelineView(.everyMinute)` và chỉ khi đang hiện. Việc gỡ thẻ hết hạn dùng một timer một lần tới mốc gần nhất.

## Lệnh `roost live`

```bash
roost live start "Đơn GrabFood" --id grab --icon bag.fill --state "Đang chuẩn bị" --eta 25m
roost live update --id grab --state "Tài xế đang tới" --eta 8m --progress 70
roost live update --id grab --state "Tài xế cách 200 m" --alert     # thả thẻ cho lần này
roost live end --id grab --state "Đã giao"
roost live clear --id grab        # gỡ ngay, không thẻ
roost live clear                  # gỡ hết
```

`start` không có `--id` thì tự tạo và in ID ra, tiện cho script:

```bash
ID=$(roost live start "Sao lưu ảnh" --progress 0)
roost live update --id "$ID" --progress 50
roost live end --id "$ID"
```

### Bọc một lệnh chạy lâu: `roost live run`

```bash
roost live run "Build release" -- ./build.sh install
roost live run -- npm test                 # không tiêu đề thì lấy tên lệnh
```

Notch hiện lệnh đang chạy và thời gian đã chạy, xong thì xanh kèm "Xong sau 5 phút 12 giây", lỗi thì đỏ kèm mã lỗi. `roost live run` thoát đúng mã của lệnh nên dùng được trong `&&`, Makefile, CI cục bộ. Ctrl-C vẫn dừng lệnh như bình thường. Roost không chạy thì lệnh vẫn chạy, chỉ không có gì trên notch.

Lệnh con có biến `ROOST_LIVE_ID`, nên tự báo tiến độ được:

```bash
roost live run "Xuất video" -- bash -c '
  for i in 1 2 3 4; do render part$i; roost live update --id "$ROOST_LIVE_ID" --progress $((i*25)) --state "Phần $i/4"; done'
```

### Tuỳ chọn

| Cờ | Ý nghĩa |
| --- | --- |
| `--id ID` | Khoá của hoạt động (tối đa 80 ký tự). Bắt buộc với `update`, `end`. |
| `--state TEXT` | Dòng trạng thái dưới tiêu đề. |
| `--value TEXT` | Chữ ngắn trên cánh notch, tối đa 10 ký tự. Không có thì lấy ETA, rồi tiến độ, rồi thời gian đã chạy. |
| `--progress N` | Vòng tiến độ 0-100. `--progress none` để bỏ vòng. |
| `--eta T` | Đếm ngược: `15m`, `90s`, `1h30m`, `18:45`, Unix time; `none` để bỏ. |
| `--icon NAME` | Tên SF Symbol (`box.truck.fill`, `soccerball`, `hammer.fill`…). Sai tên thì giữ icon cũ. |
| `--tone T` | `red`, `green`, `yellow`, `blue`. |
| `--open URL` | Bấm vào thẻ hoặc dòng trong danh sách thì mở URL (cả URL scheme của app khác). |
| `--app TÊN` | Tên nguồn hiện nhỏ cạnh tiêu đề. |
| `--alert` | (`update`) thả thẻ xuống cho lần cập nhật này. |
| `--quiet` | (`start`, `end`) không thả thẻ. |
| `--stale GIÂY` | Không được cập nhật trong khoảng này thì tự gỡ (mặc định 4 giờ, tối đa 12 giờ). Chống thẻ kẹt khi script chết. |
| `--dismiss GIÂY` | (`end`) giữ trên notch bao lâu sau khi xong (mặc định 8, `0` = gỡ ngay). |

Trường nào không gửi thì giữ nguyên; `update` chỉ cần các trường thay đổi.

## Giao thức socket

Không cần lệnh `roost`: mở Unix socket `~/Library/Application Support/Roost/claude.sock` (biến `ROOST_HOOK_SOCKET` đổi được đường dẫn), ghi một dòng JSON kết thúc bằng `\n`, đóng kết nối. App không trả lời gì.

```json
{"notch_event": "Live", "action": "update", "id": "grab", "state": "Tài xế đang tới", "progress": 70, "eta": 1764500000}
```

| Trường | Kiểu | Ghi chú |
| --- | --- | --- |
| `action` | `start` \| `update` \| `end` \| `clear` | `update` với ID app chưa biết (ví dụ app vừa mở lại) mà có `title` thì coi như `start`. `clear` không `id` = gỡ hết. |
| `id` | chuỗi | |
| `title` | chuỗi | Bắt buộc khi tạo mới. |
| `state`, `value`, `app` | chuỗi | Chuỗi rỗng = xoá. |
| `progress` | số 0-100 | Số âm = bỏ vòng tiến độ. |
| `eta`, `since` | Unix time (giây) | `0` = xoá. `since` là mốc đếm lên. |
| `icon`, `tone`, `open` | chuỗi | Như cờ dòng lệnh. |
| `alert`, `quiet` | bool | |
| `stale`, `dismiss` | số giây | |
| `exit_code`, `elapsed` | số | Dùng bởi `roost live run` lúc `end`; không có `state` thì app tự ghép câu kết quả theo ngôn ngữ đang dùng. |

Ví dụ Python ở `examples/live/socket.py`.

Bảo mật: socket nằm trong thư mục quyền 0700 nên chỉ tiến trình của chính người dùng ghi được. Không mở cổng mạng nào. Dịch vụ ở xa (CI, webhook) cần một script trên máy để chuyển tiếp, như `examples/live/gh-ci.sh`.

## Live Activity từ iPhone

Từ macOS Tahoe, Mac nhận Live Activity của iPhone qua Continuity (Cài đặt > Thông báo > Allow Live Activities from iPhone). Roost hiện chúng trên cánh notch như mọi hoạt động khác (ID `iphone:<UUID>`): icon và tên app (Grab, Shopee…), thời gian đã chạy, bấm vào thì mở iPhone Mirroring. Hết đơn thì chuyển xanh rồi tự gỡ. Tắt ở Cài đặt > Thông báo > Live Activity từ iPhone.

Giới hạn: macOS không cho app ngoài đọc nội dung (ETA, tài xế, trạng thái). Dữ liệu chỉ tới `liveactivitiesd` và `MenuBarAgent` của Apple, cần entitlement riêng; cây Accessibility không có gì vì phần vẽ là scene của `WidgetRenderer_Activities`. Roost chỉ biết app nào, lúc bắt đầu, cập nhật, kết thúc, đọc từ log:

```bash
/usr/bin/log stream --style ndjson --predicate 'process == "liveactivitiesd" AND subsystem == "com.apple.activitykit"'
```

- Bắt đầu: `Starting activity: id: <UUID>; … deviceID: remote(…); contentSources: [push(… topic: com.grabtaxi.iphone) …]`
- Cập nhật: `Updating activity: <UUID>`
- Kết thúc: `Stopping activity: <UUID>`, `Activity discarded: <UUID>`, `Ephemeral activity ended <UUID>` (bắt thêm vài động từ dự phòng). Lỡ mất thì tự gỡ sau 3 giờ không cập nhật.

`log stream` chặn chờ sự kiện, CPU ~0%, không cần sudo (tài khoản admin). Lúc mở app, Roost đọc lại `log show --last 4h` để bắt đơn đang chạy. Apple đổi câu chữ log ở bản macOS sau thì phần này hỏng (không ảnh hưởng phần khác).

## Giới hạn

- Tối đa 6 hoạt động cùng lúc; vượt thì bỏ cái đã xong trước, rồi cái cũ nhất.
- Hoạt động chỉ sống trong bộ nhớ: tắt Roost là mất. Script gửi `update` có `title` sau đó thì hoạt động tự hiện lại.
- Tắt cả tính năng ở **Cài đặt › Thông báo › Hoạt động trực tiếp (roost live)**.

## Ví dụ

- `examples/live/delivery-demo.sh`: đơn giao đồ ăn, ETA đếm ngược.
- `examples/live/score-demo.sh`: tỷ số trận bóng, bàn thắng thì thả thẻ.
- `examples/live/gh-ci.sh`: theo dõi GitHub Actions bằng `gh`, vòng tiến độ theo job, bấm để mở run.
- `examples/live/socket.py`: gửi thẳng qua socket bằng Python.
- `scripts/demo-live.sh`: chạy thử cả ba cùng lúc.

## Mã nguồn

- `Sources/NotchHook/Live.swift`: lệnh `roost live` (đọc cờ, đổi `--eta` thành Unix time, `run` bọc lệnh con).
- `Sources/Notch/LiveActivity.swift`: `LiveActivityCenter` (nhận lệnh, gộp trường, hết hạn), `LiveWing` (cánh notch), `LiveHeaderChip` + `LivePanel` (notch mở).
- `Wings.swift`: `WingContent.liveIcon / liveValue / liveBoth`. `PermissionCenter.add` chuyển `notch_event == "Live"` sang `LiveActivityCenter`.
