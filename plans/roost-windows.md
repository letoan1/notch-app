# Roost cho Windows Design Document

Đưa Roost lên Windows 10 (22H2) / 11: notch dính mép trên màn hình (hoặc "đảo" viên nổi kiểu Dynamic Island, tuỳ chọn), mở ra khi hover, với các tính năng cốt lõi của bản macOS. Viết lại phần giao diện và tích hợp hệ thống, dùng lại giao thức và server.

## Current Context

- Roost hiện là app macOS thuần: SwiftUI + AppKit, build bằng SwiftPM không cần Xcode (`Package.swift`, `build.sh`).
- Gần như mọi file trong `Sources/Notch` import `AppKit` / `SwiftUI` / `CoreAudio` / `IOKit` / `Carbon`. Chỉ vài file thuần `Foundation` / `CryptoKit` (`AITokenStats`, `ClaudeRules`, `TeamCrypto`, `Premium`, `LunarCalendar`, `TeamMention`). Swift trên Windows không có SwiftUI/AppKit, nên **không port trực tiếp được**: phải viết lại phần app.
- Phần dùng lại được, vì đã độc lập nền tảng:
  - Giao thức hook Claude Code: một dòng JSON qua socket, trả lời JSON (`Sources/NotchHook/main.swift` dòng 27-28, 204-260; phía app `Sources/Notch/PermissionCenter.swift` dòng 187-365, 511-660).
  - Danh sách event hook và cách gộp vào `~/.claude/settings.json` (`Sources/Notch/ClaudeRules.swift` dòng 313-360).
  - Giao thức `roost live` / `roost push` (`docs/LIVE-ACTIVITY.md` dòng 69-92, `Sources/NotchHook/Live.swift`).
  - Portal HTTP + Bonjour `_roost-portal._tcp` (`docs/PORTAL.md` dòng 18-37), app iPhone `ios/` giữ nguyên.
  - TeamLink: giao thức + server Cloudflare (`docs/TEAM-LINK.md` dòng 42-78, `server/team-link`), mã hoá Ed25519/X25519/ChaChaPoly (`Sources/Notch/TeamCrypto.swift`).
  - Key Premium: Ed25519, khoá công khai ở `Sources/Notch/Premium.swift` dòng 14, kiểm tra dòng 38-55.
  - Mức dùng Claude (api.anthropic.com), Codex (`~/.codex/sessions`), LRCLIB cho lời bài hát.
- Thiếu: người dùng Windows (đồng nghiệp, người theo dõi trên Threads) không dùng được Roost; Claude Code chạy trên Windows cũng cần thẻ duyệt quyền.

## Requirements

### Functional Requirements

MVP (bản 0.1 Windows):
- Hai kiểu, chọn trong Cài đặt (cùng lựa chọn `noNotchStyle` của bản macOS, `Sources/Notch/Settings.swift` dòng 46-55):
  - **Notch** (mặc định): dính sát mép trên, hai "tai" góc lõm, đáy bo tròn, y hệt notch vẽ trên Mac.
  - **Đảo** (viên nổi, Dynamic Island): cách mép trên 5 px, bo cả bốn góc, có bóng đổ.
- Thu gọn giữa mép trên màn hình chính, hover thì mở thành thẻ; nhiều màn hình thì mỗi màn một notch / đảo (tuỳ chọn).
- Claude Code: thẻ xin quyền (Cho phép / Từ chối / Luôn cho phép), thẻ câu hỏi, gỡ thẻ khi Stop / SessionEnd, nút "Cài hook" gộp vào `%USERPROFILE%\.claude\settings.json`.
- Tab AI: mức dùng Claude (5 giờ / tuần) và Codex, token + chi phí ước tính.
- Nhạc: bài đang phát, ảnh bìa, điều khiển, thanh tiến độ cho mọi app báo lên Windows (Spotify, trình duyệt, Apple Music, YouTube Music).
- Âm lượng tổng, mic, đổi thiết bị ra; âm lượng từng app.
- Thẻ thông báo hệ thống: pin, Caps Lock, mạng, file mới trong Downloads.
- `roost live` / `roost push` từ dòng lệnh.
- Cài đặt (sidebar + thẻ), song ngữ, giao diện mặc định + Pixel.

Giai đoạn sau: Portal (nhận file từ iPhone), TeamLink, Rái trợ lý (⌃⌥R → Ctrl+Alt+R), lời bài hát, hẹn giờ tắt nhạc, Cassette, Live Activity đầy đủ, mèo trên bàn phím (Premium).

**Không làm** trên Windows: mở khoá bằng khuôn mặt (model ArcFace phi thương mại + Windows Hello đã có), nhạc màn hình khoá (Windows không cho vẽ lên màn khoá), Gương camera, giao diện Van Gogh (shader Metal), tách giọng karaoke CoreML. Không có duyệt quyền Claude Code từ xa qua TeamLink (giữ nguyên quy tắc bản macOS).

### Non-Functional Requirements

- CPU khi notch / đảo thu gọn ~0% (cùng chuẩn bản macOS): không `DispatcherTimer` chạy đều. Hover dùng `WM_MOUSEMOVE` của cửa sổ + vùng nhạy nhỏ, không poll vị trí chuột; nhạc dùng sự kiện GSMTC; âm thanh dùng `IAudioEndpointVolumeCallback` / `IMMNotificationClient`; pin dùng `PowerManager` event; Downloads dùng `FileSystemWatcher`.
- RAM lúc rảnh < 120 MB, mở app < 1 giây.
- Animation mở/đóng 60 fps trên máy tích hợp (Intel UHD).
- Không chiếm focus khi hiện thẻ (`WS_EX_NOACTIVATE`), không hiện trên Alt+Tab (`WS_EX_TOOLWINDOW`), không che ứng dụng toàn màn hình (game, video, trình chiếu).
- Bí mật (API key Rái, token TeamLink / Portal) không ghi thẳng ra đĩa.

## Design Decisions

### 1. Stack: C# .NET 8 + WinUI 3 (Windows App SDK), animation bằng Composition API
Will choose C# .NET 8 (LTS) + WinUI 3 because:
- Animation của notch / đảo viết bằng `Microsoft.UI.Composition` chạy trên luồng compositor của Windows, tương đương Core Animation: UI thread rảnh vẫn mượt, CPU ~0% đúng quy tắc repo.
- Cài đặt có sẵn Mica / Fluent, nhìn như app gốc Windows 11.
- API hệ thống gọi trực tiếp: `Windows.Media.Control` (GSMTC) cho nhạc, Core Audio qua NAudio, `Windows.System.Power`, DPAPI, Named Pipe, mDNS.
- Rủi ro: cửa sổ trong suốt, không viền, bấm xuyên qua chỗ trống phải can thiệp Win32 (`WS_EX_LAYERED`, DWM) + backdrop trong suốt (WinUIEx). Làm thử ngay ở Phase 0; không đạt thì riêng cửa sổ notch dùng WPF (`AllowsTransparency`), Cài đặt vẫn WinUI 3.
- Kết quả Phase 0 (CI, 2026-12-08): nền trong suốt theo alpha của WinUI 3 ra khối đen dù DWM, cài đặt trong suốt và blur-behind đều báo ổn. Cắt vùng bằng `SetWindowRgn` (cửa sổ `WS_POPUP`) cho đúng hình notch / đảo, bấm xuyên được ngoài hình, nên đặt làm mặc định. Đánh đổi: mép không khử răng cưa, đảo chưa có bóng đổ. Tìm cách khử răng cưa ở Phase 1.
- Không build được trên Mac (trình biên dịch XAML chỉ chạy trên Windows): build hoàn toàn trên GitHub Actions (xem quyết định 7).
- Đã cân nhắc:
  - WPF: an toàn, build được từ Mac, nhưng animation chạy trên UI thread, không có Mica.
  - C++ / Rust + Win32 + DirectComposition: nhẹ nhất nhưng phải tự vẽ toàn bộ giao diện, công gấp 2-3 lần.
  - Swift trên Windows: không có SwiftUI, phải tự gói Win32, cộng đồng nhỏ.
  - Tauri, Flutter, Electron: kém "native", tốn CPU/RAM hơn.
- Đánh đổi: hai codebase giao diện riêng (Swift và C#). Giảm bằng cách giữ giao thức, chuỗi song ngữ và tài liệu chung.

### 2. Repo: thư mục `windows/` trong cùng repo
Will choose monorepo because:
- Docs giao thức, server TeamLink, app iPhone và chuỗi song ngữ nằm sẵn ở đây; đổi giao thức thì một PR sửa cả hai bản.
- Đã cân nhắc repo riêng: tách release dễ hơn nhưng dễ lệch giao thức.

### 3. Kênh hook Claude Code: Named Pipe, giữ nguyên giao thức JSON
Will choose Named Pipe `\\.\pipe\roost-claude-<tên người dùng>` because:
- ACL chỉ cho người dùng hiện tại, đúng vai trò thư mục 0700 của bản macOS.
- .NET hỗ trợ sẵn (`NamedPipeServerStream`), không cần file socket sót lại.
- Nội dung gói tin y hệt bản macOS (một dòng JSON, trả một dòng JSON); biến `ROOST_HOOK_SOCKET` vẫn đổi được tên pipe.
- `roost-hook.exe` viết lại bằng C# Native AOT (một file exe nhỏ, mở < 50 ms), lỗi gì cũng thoát 0 không in gì như bản Swift.
- Đã cân nhắc AF_UNIX trên Windows: được hỗ trợ nhưng Python/PowerShell gửi tới khó hơn, ví dụ `examples/live` phải viết lại kiểu khác.

### 4. Bí mật: DPAPI, một file kho
Will choose một file `%APPDATA%\Roost\vault.bin` mã hoá bằng DPAPI (`ProtectedData`, phạm vi CurrentUser) because:
- Cùng mô hình "một kho, đọc một lần" như `Keychain.swift`; không prompt mật khẩu.
- Cờ `hasKey` để trong `settings.json`, không đọc kho lúc mở app.

### 5. Cài đặt và cập nhật: Velopack + GitHub Releases, winget
Will choose Velopack (MIT) because:
- Cài vào `%LOCALAPPDATA%\Roost` không cần quyền admin, tự cập nhật delta từ GitHub Releases, giống vai trò Sparkle.
- Phát hành thêm qua `winget` (manifest gửi lên `microsoft/winget-pkgs`), tương đương cask Homebrew.
- Ký mã: bản đầu chưa ký thì SmartScreen cảnh báo. Đề xuất Azure Trusted Signing khi có người dùng ngoài nhóm; quyết định chi phí là việc của owner.

### 6. Nhạc: GSMTC thay MediaRemote
Will choose `GlobalSystemMediaTransportControlsSessionManager` because:
- API chính thức, có sự kiện đổi bài / đổi trạng thái / nhiều phiên cùng lúc, đủ cho `SourceBadges` (icon nguồn khác cạnh ảnh bìa).
- Không cần AppleScript dự phòng.

### 7. Không dùng máy ảo: CI build + chụp ảnh, người thử có máy thật
Will choose GitHub Actions + 1-2 người thử Windows because:
- Máy phát triển (Mac M2, ổ còn ~24 GB) không đủ chỗ cho máy ảo Windows 11 (40-60 GB).
- Repo public: runner `windows-latest` (x64) và `windows-11-arm` (ARM64) miễn phí, không giới hạn phút.
- CI build, chạy test, chụp ảnh từng trạng thái giao diện ra PNG (`windows/scripts/snapshots.ps1` mở app bằng cờ `--style`, `--expanded`, `--lang` rồi chụp màn hình, như `scripts/snapshots.sh` bên Mac) để agent tự xem và sửa lỗi bố cục trước khi gửi người thử.
- Mỗi bản thử là một pre-release trên GitHub Releases: người thử tải `.exe` về chạy, không clone, không build.
- Nút "Gửi báo lỗi" trong app gom log + thông tin máy + ảnh chụp notch thành zip để đính vào issue.
- Máy thật đo CPU, độ mượt, nhiều màn hình, DPI chính xác hơn máy ảo.
- Đánh đổi: mỗi vòng sửa giao diện mất vài giờ đến một ngày; lỗi chập chờn cần một buổi chia sẻ màn hình (Chrome Remote Desktop / Parsec). Vòng sửa quá chậm thì mới tính máy ảo trên SSD ngoài hoặc VM cloud.

## Technical Design

### 1. Core Components
```csharp
enum NotchStyle { Notch, Island }                          // = NoNotchStyle.notch / .pill bản macOS

// Cửa sổ notch trên một màn hình; hover/mở/đóng/peek, tương đương NotchController.
// Hình dạng + animation bằng Microsoft.UI.Composition (ShapeVisual, ImplicitAnimation), không timer.
sealed class NotchWindow : Microsoft.UI.Xaml.Window { void Expand(); void Collapse(); void Peek(Alert a); }
sealed class NotchController { void Attach(Screen s); void OnDisplaysChanged(); }   // WM_DISPLAYCHANGE

// Port NotchShape.swift (dòng 4-92): tai góc lõm, đáy bo; Island = bo 4 góc; Pixel = bậc thang.
// Bán kính theo NotchModel.swift dòng 106-115: top 6/14, bottom notch 10/24, island 99/22, khoảng cách mép 5 px.
static class NotchGeometry { CompositionPath Build(Size s, float top, float bottom, NotchStyle st, bool pixel); }

// Claude Code: nghe pipe, giữ hàng đợi yêu cầu, trả lời hook. Tương đương PermissionCenter.
sealed class PermissionCenter : ObservableObject {
    void Start();                                          // NamedPipeServerStream, nhiều kết nối
    void Resolve(PermissionRequest r, Decision d, string note = "");
    void Answer(PermissionRequest r, IReadOnlyDictionary<string,string> answers);
}
static class ClaudeHookInstaller { Outcome Install(); }    // cùng danh sách event như ClaudeRules.swift 317-325

sealed class NowPlaying : ObservableObject { }             // GSMTC
sealed class SoundMixer : ObservableObject { }             // NAudio CoreAudioApi, ISimpleAudioVolume theo app
sealed class SystemWatchers { }                            // pin, Caps Lock (low-level keyboard hook chỉ khi bật), mạng, Downloads
sealed class AlertCenter { void Show(NotchAlert a); }
static class Vault { string? Read(string key); void Write(string key, string? value); }
static class Strings { static string L(string vi, string en); }  // cùng quy ước Settings.swift 305
static class BugReport { string CreateZip(); }             // log + bản Windows, DPI, màn hình, ảnh chụp notch; không token
```

### 2. Data Models
```csharp
record PermissionRequest(string Id, string Session, string Tool, JsonElement Input, string Cwd, DateTime At);
enum Decision { Allow, Deny, AlwaysAllow }
record NotchAlert(string Title, string? Body, string Icon, string Tone, TimeSpan Linger);
record LiveActivity(string Id, string Title, string? State, string? Value, int? Progress, long? Eta);
// Cài đặt: %APPDATA%\Roost\settings.json, khoá giữ tên giống UserDefaults bản macOS khi hợp lý (vd. notch.layout.v1).
```

### 3. Integration Points
- Claude Code trên Windows → `settings.json` hook trỏ `%LOCALAPPDATA%\Roost\current\roost-hook.exe` → Named Pipe → app → trả JSON quyết định.
- `roost.exe live|push ...` (cùng binary hook, như bản macOS) → pipe.
- api.anthropic.com (mức dùng; đọc access token của Claude Code từ `%USERPROFILE%\.claude\.credentials.json`, không đụng refresh token, chỉ gửi tới api.anthropic.com).
- Giai đoạn sau: iPhone → Portal (HTTP + mDNS qua `Makaretu.Dns.Multicast`); TeamLink → server `server/team-link` không đổi (mã hoá dùng `NSec` / libsodium, phải tương thích byte-by-byte với `TeamCrypto.swift`).

### 4. Files Changed
Tạo mới (toàn bộ dưới `windows/`):
- `windows/Roost.sln`, `windows/Directory.Build.props`, `windows/global.json`, `windows/.gitignore` (mới)
- `windows/src/Roost.Core/` (mới, `net8.0`, không phụ thuộc Windows nên test được trên Linux / Mac): `Strings.cs`, `AppPaths.cs`, `Settings.cs`, `Vault.cs` (mã hoá qua `ISecretProtector`), `Log.cs`, `BugReport.cs`, `NotchGeometry.cs`
- `windows/src/Roost/` app WinUI 3 (mới): `App.xaml`, `Core/BugReport.cs`, `Notch/NotchWindow.xaml(.cs)`, `Notch/NotchController.cs`, `Notch/NotchGeometry.cs`, `Notch/Theme.cs`, `Claude/PermissionCenter.cs`, `Claude/PermissionCard.xaml`, `Claude/QuestionCard.xaml`, `Claude/ClaudeHookInstaller.cs`, `Claude/ClaudeUsage.cs`, `Claude/CodexUsage.cs`, `Claude/AITokenStats.cs`, `Media/NowPlaying.cs`, `Sound/SoundMixer.cs`, `System/SystemWatchers.cs`, `Alerts/AlertCenter.cs`, `Live/LiveActivityCenter.cs`, `Settings/SettingsWindow.xaml`, `Core/Vault.cs`, `Core/Strings.cs`, `Core/Settings.cs`
- `windows/src/RoostHook/` (mới): `Program.cs` (hook + `live` + `push`), Native AOT
- `windows/tests/Roost.Tests/` (mới, test `Roost.Core`)
- `windows/build.ps1`, `windows/scripts/snapshots.ps1`, `windows/scripts/perf-check.ps1`, `windows/scripts/demo-claude.ps1` (mới)
- `.github/workflows/windows.yml` (mới): build x64 + ARM64, test, chụp ảnh, upload artifact; tag `windows-v*` thì đóng gói Velopack và tạo pre-release
- `.github/ISSUE_TEMPLATE/windows-bug.yml` (mới): mẫu báo lỗi, đính zip từ nút "Gửi báo lỗi"
- `docs/WINDOWS.md` (mới): cài, quyền, khác biệt với macOS

Sửa:
- `CLAUDE.md` (mục "Build và chạy" dòng 5-17, "Cấu trúc chính" dòng 30-45): thêm lệnh build Windows và cấu trúc `windows/`.
- `README.md` (mục "Bắt đầu trong một phút" dòng 47-56): thêm cài trên Windows.
- `docs/INSTALL.md` (mục "1. Cài" dòng 5-10): trỏ sang `docs/WINDOWS.md`.
- `docs/LIVE-ACTIVITY.md` (mục "Giao thức socket" dòng 69-92): thêm tên pipe trên Windows.

Chỉ tham khảo, không sửa: `Sources/NotchHook/main.swift`, `Sources/NotchHook/Live.swift`, `Sources/Notch/PermissionCenter.swift`, `Sources/Notch/ClaudeRules.swift`, `Sources/Notch/Premium.swift`, `Sources/Notch/TeamCrypto.swift`, `server/team-link`.

## Implementation Plan

1. Phase 0: nền + làm thử phần rủi ro (1 tuần)
   - Tìm 1-2 người thử: một máy Intel/AMD thường, một máy hai màn hình hoặc màn hình độ phân giải cao.
   - Khung solution, `Strings.L`, `Settings`, `Vault`, log ra `%LOCALAPPDATA%\Roost\logs`, `BugReport`.
   - `.github/workflows/windows.yml`: test lõi trên Linux, build x64 + ARM64, chụp ảnh bằng `snapshots.ps1`, upload artifact.
   - Làm thử (2-3 ngày): cửa sổ WinUI 3 trong suốt, không viền, bấm xuyên qua chỗ trống, hover mở ra, một thẻ xin quyền giả, cả hai kiểu notch và đảo. Gửi pre-release `windows-v0.0.1` cho người thử. Không đạt thì đổi cửa sổ notch sang WPF.
   - Chốt cách đo CPU (`Get-Counter '\Process(Roost)\% Processor Time'`), viết `windows/scripts/perf-check.ps1` để người thử chạy.

2. Phase 1: notch + đảo (2 tuần)
   - `NotchWindow`: trong suốt, không viền, topmost, `WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW`, click-through ngoài vùng notch.
   - `NotchGeometry`: kiểu Notch (dính mép trên, tai lõm) và Đảo (cách mép 5 px, bo 4 góc, bóng đổ); đổi kiểu trong Cài đặt có animation, không mở lại app.
   - Hover mở / rời đóng, animation bằng Composition API (không timer), peek thẻ.
   - Nhiều màn hình, đổi DPI (Per-Monitor V2), ẩn khi app toàn màn hình (`SHQueryUserNotificationState`).
   - Hàng tab, nút Cài đặt, giao diện mặc định.

3. Phase 2: Claude Code (2 tuần), lý do chính để có bản Windows
   - `roost-hook.exe` Native AOT, cùng giao thức; `PermissionCenter` nghe pipe.
   - Thẻ quyền + thẻ câu hỏi + phím tắt; "Cài hook" (sao lưu trước khi ghi, chỉ thêm event thiếu).
   - Tab AI: mức dùng Claude, Codex, token / chi phí.
   - `roost live` / `roost push`, `demo-claude.ps1`.

4. Phase 3: nhạc, âm thanh, hệ thống (2 tuần)
   - `NowPlaying` (GSMTC, nhiều nguồn), `SoundMixer` (thiết bị, tổng, mic, từng app).
   - `SystemWatchers` + `AlertCenter`; Cài đặt đủ cho MVP; giao diện Pixel.

5. Phase 4: đóng gói, phát hành 0.1 (1 tuần)
   - Velopack, GitHub Release `windows-v0.1.0`, manifest winget.
   - `docs/WINDOWS.md`, cập nhật `CLAUDE.md`, `README.md`, `docs/INSTALL.md`, `docs/LIVE-ACTIVITY.md`.
   - Thử nhóm nhỏ (5-10 người) trước khi đưa lên site.

6. Phase 5: sau 0.1 (theo phản hồi)
   - Lời bài hát (LRCLIB), hẹn giờ tắt nhạc, Cassette.
   - Portal (mDNS + HTTP), kiểm tra với app iPhone hiện có.
   - TeamLink (test tương thích mã hoá với bản Swift bằng vector cố định).
   - Rái trợ lý (Ctrl+Alt+R, đọc đoạn chọn qua UI Automation, gọi Claude API bằng key người dùng).
   - Mèo trên bàn phím (Premium, kiểm tra key bằng cùng khoá công khai Ed25519).

## Testing Strategy

### Unit Tests
- `ClaudeHookInstaller`: file không có; file rỗng; JSON hỏng thì không sửa; `hooks` dạng lạ thì không sửa; đã có hook Roost thì `alreadyThere`; giữ nguyên hook khác; có bản sao lưu.
- Giao thức hook: parse từng event (PermissionRequest, UserPromptSubmit, PostToolUse, PostToolUseFailure, Stop, SessionEnd, Notification) từ mẫu JSON lấy từ bản macOS; trả lời đúng dạng Claude Code chờ.
- `roost live`: parse cờ dòng lệnh ra JSON giống `Live.swift` (dùng chung bảng mẫu).
- `Vault`: ghi / đọc / xoá, file hỏng thì coi như rỗng.
- `Premium` (khi làm pet): key hợp lệ / sai chữ ký / sai định dạng, cùng key thật đã ký bằng `scripts/premium-key.swift`.
- `TeamCrypto` (khi làm TeamLink): vector cố định sinh từ bản Swift, giải mã và kiểm chữ ký phải khớp.

### Integration Tests
- `roost-hook.exe` thật gửi PermissionRequest tới `PermissionCenter` chạy trong test, trả Allow / Deny, kiểm tra stdout và exit code.
- App tắt: hook thoát 0 ngay, không in gì.
- App chết giữa chừng: hook thoát 0, Claude Code tự hỏi trong terminal.
- Chụp ảnh trên CI (`snapshots.ps1`, runner Windows): notch và đảo thu gọn, mở từng tab (cả hai kiểu), thẻ xin quyền, thẻ câu hỏi, Cài đặt; ở 100% và 150% DPI. Agent xem PNG trong artifact trước mỗi bản thử.
- Thủ công do người thử làm trên máy thật (checklist trong issue template): Claude Code thật, Spotify + YouTube trên Edge cùng phát, cắm / rút tai nghe, hai màn hình khác DPI, game toàn màn hình, CPU lúc rảnh bằng `perf-check.ps1`.

## Observability

### Logging
- File log xoay vòng `%LOCALAPPDATA%\Roost\logs`, mức Info mặc định; ghi lỗi pipe, lỗi cài hook, lỗi GSMTC / Core Audio. Không ghi nội dung lệnh Claude Code hay token.
- Watchdog main thread (bật bằng `ROOST_WATCHDOG=1`): ghi khi UI thread bận quá 50 ms, như bản macOS.

## Future Considerations

### Potential Enhancements
- Tách lớp lõi (giao thức, AI stats) thành thư viện chia sẻ nếu sau này làm bản Linux.
- Windows on ARM tối ưu riêng.

### Known Limitations
- Máy Windows không có notch phần cứng: notch / đảo được vẽ, nằm đè lên vùng trên của cửa sổ app khác (thanh tiêu đề, tab trình duyệt). Có tuỳ chọn thu nhỏ thành vạch mảnh khi không dùng.
- Hai codebase giao diện, tính năng mới phải làm hai lần.
- Bản chưa ký mã bị SmartScreen cảnh báo.

## Dependencies

### Development Dependencies
- GitHub Actions runner `windows-latest` + `windows-11-arm` (miễn phí với repo public): .NET 8 SDK, Windows App SDK. Không cần máy ảo trên Mac.
- NuGet: `Microsoft.WindowsAppSDK`, `WinUIEx` (MIT), `NAudio` (MIT), `Velopack` (MIT), `CommunityToolkit.Mvvm` (MIT), `Microsoft.Graphics.Win2D` (MIT, đường vẽ cho Composition), `System.Drawing.Common` (chụp notch cho gói báo lỗi); giai đoạn sau `Makaretu.Dns.Multicast` (MIT), `NSec.Cryptography` (MIT).
- xUnit cho test.

## Security Considerations
- Pipe chỉ cho người dùng hiện tại (`PipeSecurity` với SID của user), từ chối kết nối từ phiên khác.
- Không mở cổng mạng ở MVP. Portal (giai đoạn sau) giữ token ghép đôi như bản macOS.
- Access token Claude Code chỉ đọc, chỉ gửi tới api.anthropic.com, không đụng refresh token.
- Bí mật trong DPAPI, không hiện trong Cài đặt.
- Không tự sửa `settings.json` của Claude Code ngoài lúc người dùng bấm "Cài hook".

## Rollout Strategy
1. Development: nhánh `feat/windows-port` từ `main`, mỗi phase một PR.
2. Testing: workflow `windows.yml` xanh (test + ảnh chụp đã xem), cộng checklist thủ công của người thử trên máy thật.
3. Pull request + review vào `main`, owner duyệt (không push thẳng).
4. Bản thử: GitHub Release đánh dấu pre-release, gửi nhóm nhỏ.
5. Phát hành chính thức (Release + winget + site): owner tự làm.
6. Theo dõi 2 tuần qua issue / log người dùng gửi.

## References
- `plans/team-link.md`, `docs/TEAM-LINK.md`, `docs/PORTAL.md`, `docs/LIVE-ACTIVITY.md`, `docs/KEYCHAIN.md`
- Claude Code hooks: https://docs.claude.com/en/docs/claude-code/hooks
- GSMTC: `Windows.Media.Control` (Microsoft Learn)
- Velopack: https://velopack.io
