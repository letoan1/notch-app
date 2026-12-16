# CLAUDE.md

Roost: app notch cho macOS (SwiftUI + AppKit), build không cần Xcode. Đọc file này trước khi sửa code.

## Build và chạy

- `./build.sh install`: build release, ký bằng chứng chỉ tự ký "Roost Release Signing" (không có thì "Notch Local Signing"), cài vào `/Applications/Roost.app` rồi mở lại. Build release mất 5–7 phút (cả module biên dịch một lần).
- `scripts/make-dmg.sh`: đóng gói `dist/Roost-<ver>.dmg` universal (arm64 + x86_64), ký bằng "Roost Release Signing" (không bao giờ ad-hoc: ad-hoc làm người dùng mất quyền sau mỗi bản cập nhật), chưa notarize. Phiên bản lấy từ `CFBundleShortVersionString` trong `Info.plist`.
- `scripts/bump-cask.sh`: sau khi đăng GitHub Release, sửa version + sha256 trong cask Homebrew (`../homebrew-tap`, repo `letoan1/homebrew-tap`, push qua SSH) để `brew install --cask letoan1/tap/roost` lấy bản mới.
- `swift scripts/premium-key.swift "Tên"`: ký key Roost Premium cho bạn bè (hiện chưa khoá tính năng nào: desktop pet mở cho mọi người); khoá ký nằm trong Keychain máy chủ app, app chỉ chứa khoá công khai. Xem `docs/PREMIUM.md`.
- `scripts/demo-claude.sh [--question]`: gửi yêu cầu Claude giả lên notch để thử thẻ xin quyền / câu hỏi.
- `scripts/demo-pet-agent.sh [giây]`: cho mèo trên bàn phím đi qua các trạng thái Claude Code (kính, vẫy tay, ăn mừng) bằng hook giả.
- `scripts/demo-push.sh`: thử lệnh `roost push` (thẻ tiến độ cập nhật theo `--id`).
- `scripts/demo-portal.sh pair|send|clip`: thử Portal (nhận file từ iPhone) bằng curl.
- `scripts/demo-team.sh`: máy TeamLink giả chạy Node (tạo team, mời, nghe, gửi tin/file/gõ cửa); server thử: `cd server/team-link && npm run dev`.
- `scripts/stats.sh`: xem thống kê ẩn danh (người dùng ngày/tuần/tháng, phiên bản, tính năng, crash, giữ chân) từ D1 `roost-stats`; `STATS_WHERE=--local` để xem D1 của `wrangler dev`.
- `scripts/perf-check.sh [số mẫu]`: đo CPU của Roost đang chạy theo kịch bản (rảnh, rê chuột xa / gần notch, hover mở notch, gõ phím) và so với ngưỡng; di chuột giả rồi trả về chỗ cũ, Terminal cần quyền Trợ năng.
- Chỉ có Command Line Tools, SDK macOS 27. Không có `xcrun metal`, không có plugin macro của Xcode.

## Quy tắc code

- **Không dùng macro** `@State`, `@Observable`, `@Namespace`: SDK biến chúng thành macro mà plugin chỉ có trong Xcode. Dùng `State(initialValue:)` + `.wrappedValue`, `ObservableObject` + `@Published`.
- Comment ngắn; giải thích dài để ở docs.
- Chuỗi giao diện luôn song ngữ qua `L("tiếng Việt", "English")`, viết tự nhiên (không gạch ngang dài, không chuỗi "·").
- CPU khi notch thu gọn phải ~0%: không timer chạy liên tục, dùng sự kiện (IOKit, CoreAudio listener, FSEvents, NWPathMonitor), animation bằng Core Animation. Đo bằng `top -pid` lúc máy rảnh.
- View ẩn mà còn sống vẫn layout liên tục: cửa sổ phụ (màn hình khoá, toàn màn hình) phải huỷ `contentView` khi đóng.
- Mỗi giao diện kiểm tra bằng `Theme.isPixel / isCassette / isVanGogh`; sửa cho một theme không được làm lệch theme khác.
- Bí mật: dùng `Keychain.read/write` (một mục kho chung, đọc một lần mỗi lần chạy), không tạo mục SecItem riêng, không đọc lúc mở app hay để hiện trong Cài đặt (dùng cờ `hasKey` trong UserDefaults). Xem `docs/KEYCHAIN.md`.
- Menu / ô chọn: dùng `RoostMenu` (`RoostMenuButton`, `.roostContextMenu`, `style: .window` trong Cài đặt), không dùng `NSMenu`, `Menu`, `.contextMenu` hay `Picker` dạng menu của macOS.

## Cấu trúc chính

- `NotchController`: cửa sổ notch theo từng màn hình, hover/tick, mở/đóng, peek, thú cưng.
- `NotchView` + `NotchHeader` + `NotchLayout`: notch mở, hàng tab, ô trạng thái, nút Cài đặt, cột nút tròn hai bên (tối đa 3 mỗi bên) (bố cục lưu ở `notch.layout.v1`).
- Theme: `Theme.swift`, `PixelTabs.swift`, `Cassette*.swift`, `VanGogh*.swift` (ảnh trong `Resources/VanGogh`).
- Nhạc: `NowPlaying` (MediaRemote qua `Vendor/MediaRemoteAdapter`, AppleScript dự phòng), `PlayerExtras` (shuffle/repeat, icon app), `Lyrics*` (LRCLIB, Spotify, Apple Music và YouTube Music), `LockScreenMusic` (màn hình khoá, cùng ba nguồn đó). Nhiều nguồn cùng phát: `NowPlaying` nhớ bài từng app, `SourceBadges` hiện icon nguồn khác cạnh ảnh bìa để chuyển hoặc dừng. `SleepTimer` hẹn giờ tắt nhạc (nút trăng trên trình phát: nhỏ dần âm lượng loa 30 giây rồi dừng, trả âm lượng cũ; chạm âm lượng lúc đang nhỏ dần là huỷ).
- Âm thanh: `SoundMixer` (thiết bị, âm lượng tổng/mic, âm lượng từng app bằng process tap; về 100% thì gỡ tap), `SoundViews`.
- Claude Code: `Sources/NotchHook` (binary `roost-hook`, socket `~/Library/Application Support/Roost/claude.sock`), `PermissionCenter`, `PermissionCard`, `QuestionCard`, `ClaudeUsage` + `ClaudeUsageAPI` (đọc access token trong Keychain, KHÔNG đụng refresh token, chỉ gửi tới api.anthropic.com; một tài khoản, đổi tài khoản thì xoá số cũ), `CodexUsage` (đọc `rate_limits` trong ~/.codex/sessions, không gọi mạng), `AITokenStats` (token và chi phí ước tính từ file phiên Claude Code + Codex), tab notch `.ai` (`AIUsageTab` = `ClaudeUsagePanel(embedded: true)`, chip mức dùng mở tab này; icon `AIBrandIcon` lấy từ app đã cài), `ClaudeHookInstaller` (nút Cài hook gộp vào ~/.claude/settings.json, app Claude desktop cũng nạp file này).
- Portal (iPhone gửi file sang Mac): `Portal` (NWListener + Bonjour `_roost-portal._tcp`, HTTP, token trong Keychain), `PortalLanding` (lưu file, clipboard, thẻ duyệt ghép), `PortalOrigami` (máy bay giấy SceneKit, mép phải sáng khi iPhone đang kéo), `PortalSettingsPane`. Giao thức ở `docs/PORTAL.md`. App iPhone ở `ios/`.
- TeamLink (notch nói chuyện với notch qua server relay, mã hoá đầu cuối): `TeamLink` (WebSocket, tin, file, gõ cửa), `TeamCrypto` (Ed25519/X25519/ChaChaPoly, bản ghi thành viên do admin ký, mã mời), `TeamCards` (màn trên notch), `TeamSettingsPane`. Server ở `server/team-link` (Cloudflare Workers + Durable Objects + R2). Thử bằng `scripts/demo-team.sh`. Xem `docs/TEAM-LINK.md`. Không có duyệt quyền Claude Code từ xa.
- Rái trợ lý: `RaiAssistant` (phím tắt ⌃⌥R, đọc đoạn đang chọn, gọi Claude API bằng key người dùng trong Keychain, stream câu trả lời vào notch), `RaiSkills` kỹ năng tự tạo (nút dưới ô hỏi, sửa ở Cài đặt), `RaiMemory` trí nhớ (nhớ: / quên:, Rái tự ghi bằng thẻ `<remember>`, lưu trên máy), `RaiNudges` Rái chủ động nhắc (tóm tắt đầu ngày, sắp họp mà Claude Code còn chờ, mức dùng sắp chạm trần; theo sự kiện, không timer đều); `RaiLookup` tra nhanh (⌃⌥D, nghĩa ngắn thả xuống dưới notch, Haiku); `RaiPet` Rái làm thú cưng (ảnh từng dáng lật bằng Core Animation), `RaiCare` + `RaiHome` nuôi Rái kiểu Tamagotchi (no / vui / sức, cá kiếm từ lượt Claude Code, lên cấp mở khoá đồ), `RaiPetTalk` kể lại lượt Claude Code dài. Xem `docs/RAI.md`.
- Mèo trên bàn phím (desktop pet, mở cho mọi người): `DesktopPet` + `DesktopPetView`, engine `Sources/KuroCatEngine` (port KuroCat, MIT). `ClaudeMood` gộp hook Claude Code / Codex thành tâm trạng: đeo kính khi đang nghĩ, vẫy tay + "!" khi chờ quyền / cần bạn, giơ hai tay + pháo giấy + dấu tích khi lượt xong (Stop).
- Live Activity: `LiveActivity` (`LiveActivityCenter`, cánh `liveIcon/liveValue/liveBoth`, chip + bảng trong notch mở), lệnh `roost live` ở `Sources/NotchHook/Live.swift`. Xem `docs/LIVE-ACTIVITY.md`.
- Hệ thống: `NotchAlerts` (thẻ thông báo), `PushAlerts` (thẻ từ `roost push`, nhận qua socket của roost-hook), `SystemWatchers` (pin, Caps Lock, mạng, Downloads), `KeepAwake`, `PRBaseWatch` (PR của mình trong org GitHub mở vào nhánh nền khác quy định, mặc định tắt, người dùng tự điền org và nhánh: báo một lần, nút đổi base; gọi `gh` đã đăng nhập, theo NSBackgroundActivityScheduler ~5 phút + lúc thức dậy).
- Thống kê ẩn danh: `Stats` (ping hằng ngày và cập nhật riêng phiên bản khi nâng cấp trong ngày, bật sẵn, tắt ở Cài đặt › Chung; `Stats.shared.bump(.x)` ở chỗ dùng tính năng), server `server/stats` (Worker + D1), xem số bằng `scripts/stats.sh`. Thêm trường mới phải sửa cả `parsePing` phía server và docs/ANALYTICS.md.
- Cài đặt: `SettingsWindow` + `SettingsUI` (sidebar + thẻ), `ClaudeSettingsPane`, `FaceUnlockViews`.
- Mở khoá bằng khuôn mặt: `Packages/FaceUnlockKit` (port từ Glance, MIT; model ArcFace chỉ phi thương mại).

## Khi kiểm tra

- Tìm chỗ giật: thoát Roost, chạy `ROOST_WATCHDOG=1 /Applications/Roost.app/Contents/MacOS/Roost`, xem `/usr/bin/log stream --predicate 'category == "watchdog"'` (ghi mỗi lần main thread bận quá 50 ms).
- Không chụp màn hình được từ shell: `scripts/snapshots.sh` chụp notch thu gọn và từng tab mở (trừ Gương) của mọi giao diện ra PNG (chế độ `ROOST_SNAPSHOT_DIR`, đổi giao diện tạm, không ghi cài đặt). `CALayer.render` bỏ qua mask / filter / Metal: nền Van Gogh lộ vùng đen dưới notch, hiệu ứng mờ không lên ảnh, vài SF Symbol (vd. `repeat`, `quote.bubble` ở Pixel) mất icon dù vẫn chiếm chỗ, trên màn hình thật vẫn hiện (không phải lỗi giao diện); màn khác thì render bằng hook debug tạm (gỡ sau) hoặc nhờ người dùng chụp.
- Trước khi đổi cài đặt để thử: `defaults export io.github.letoan1.roost <file>`; xong phải trả lại đúng như cũ.
- Hỏi trước khi commit / push. Không tự sửa file cài đặt Claude Code của người dùng.
