import SwiftUI

/// Tính năng chưa mở cho mọi người (Portal cần app iPhone chưa phát hành, Chirp cần tài khoản riêng).
/// Máy đang dùng sẵn (đã bật Portal, đã có token Chirp) hoặc bật cờ `roost.labs` thì vẫn thấy đầy đủ.
enum Labs {
    @MainActor static func ready(_ pane: SettingsWindowController.PaneID) -> Bool {
        if UserDefaults.standard.bool(forKey: "roost.labs") { return true }
        switch pane {
        case .portal: return PortalSettings.shared.enabled || !PortalSettings.shared.devices.isEmpty
        case .chirp: return ChirpClient.shared.hasToken
        default: return true
        }
    }

    @MainActor static func comingSoon(_ pane: SettingsWindowController.PaneID) -> Bool { !ready(pane) }
}

/// Nhãn nhỏ "Sắp có" cạnh tên mục.
struct SoonBadge: View {
    var body: some View {
        Text(L("Sắp có", "Soon"))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.primary.opacity(0.08)))
    }
}

/// Trang thay cho mục chưa mở.
struct ComingSoonPane: View {
    let pane: SettingsWindowController.PaneID

    private var text: (String, String) {
        switch pane {
        case .portal:
            return (L("Gửi ảnh, file và link từ iPhone sang khay của notch qua Wi-Fi, kèm máy bay giấy đáp vào notch.",
                      "Send photos, files and links from your iPhone to the notch tray over Wi-Fi, with a paper plane landing in the notch."),
                    L("Cần app Roost cho iPhone, hiện chưa lên App Store. Khi phát hành, mục này sẽ tự mở.",
                      "It needs the Roost iPhone app, which isn't on the App Store yet. This section opens once it ships."))
        case .chirp:
            return (L("Ôn từ vựng ngay trên notch: thẻ đến hạn hiện lên, bấm Nhớ hoặc Quên.",
                      "Review vocabulary right on the notch: due cards show up, tap Remember or Forget."),
                    L("Chirp đang chạy thử với một nhóm nhỏ và chưa mở đăng ký.",
                      "Chirp is in a small private test and isn't open for sign-ups yet."))
        default:
            return ("", "")
        }
    }

    var body: some View {
        SPage {
            SSection(nil) {
                SBlock(divider: false, padding: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            SIconTile(symbol: pane.symbol, color: pane.tint)
                            Text(pane.title).font(.system(size: 17, weight: .semibold))
                            SoonBadge()
                        }
                        Text(text.0).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                        Text(text.1).font(.system(size: 12.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}
