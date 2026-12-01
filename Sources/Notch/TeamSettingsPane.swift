import SwiftUI

/// Cài đặt TeamLink (bước 2: server, mã team, token dev, tên hiển thị).
struct TeamSettingsPane: View {
    @ObservedObject var team = TeamLink.shared
    private var token = State(initialValue: "")
    private var loaded = State(initialValue: false)

    var body: some View {
        SPage {
            SSection("TeamLink",
                     note: L("Gửi tin lên notch của đồng đội ở bất cứ đâu, qua server relay của team. Bản thử: chưa mã hoá đầu cuối, đừng gửi nội dung nhạy cảm. Máy nhận chỉ hiện thẻ, không chạy gì.",
                             "Send messages to your teammates' notches anywhere, through your team's relay server. Preview: not end-to-end encrypted yet, so don't send anything sensitive. The receiving Mac only shows a card and runs nothing.")) {
                SToggleRow(icon: "person.2", title: L("Bật TeamLink", "Turn on TeamLink"), isOn: $team.enabled)
                SRow("server.rack", L("Server", "Server"),
                     detail: L("Dạng wss://… (thử ở máy: ws://localhost:8787).", "Looks like wss://… (local test: ws://localhost:8787).")) {
                    STextField("wss://…", text: $team.server, width: 260)
                }
                SRow("number", L("Mã team", "Team"),
                     detail: L("Chữ thường, số và gạch nối, 3 đến 64 ký tự.", "Lowercase letters, digits and dashes, 3 to 64 characters.")) {
                    STextField("my-team", text: $team.teamID, width: 180)
                }
                SRow("key", L("Token", "Token"),
                     detail: L("Token chung của server bản thử, nằm trong Keychain.", "The preview server's shared token, kept in the Keychain.")) {
                    STextField(L("token", "token"), text: token.projectedValue, secure: true, width: 260)
                        .onChange(of: token.wrappedValue) { _, v in
                            guard loaded.wrappedValue else { return }
                            team.setToken(v)
                        }
                }
                SRow("person.crop.circle", L("Tên hiển thị", "Display name"),
                     detail: L("Đồng đội thấy tên này.", "What your teammates see.")) {
                    STextField("Mac", text: $team.displayName, width: 180)
                }
                SRow("antenna.radiowaves.left.and.right", L("Trạng thái", "Status"), detail: statusText, divider: false) {
                    Button(L("Kết nối lại", "Reconnect")) { team.sync() }
                        .buttonStyle(SButtonStyle(.primary))
                        .disabled(!team.enabled)
                }
            }
        }
        .onAppear {
            if !loaded.wrappedValue {
                token.wrappedValue = Keychain.read(TeamLink.tokenService) ?? ""
                DispatchQueue.main.async { loaded.wrappedValue = true }
            }
        }
    }

    private var statusText: String {
        switch team.state {
        case .off: return L("Đang tắt.", "Off.")
        case .connecting: return L("Đang nối…", "Connecting…")
        case .online:
            return team.peers.isEmpty
                ? L("Đã kết nối. Chưa ai khác online.", "Connected. No one else online.")
                : L("Đã kết nối. Online: ", "Connected. Online: ") + team.peers.map(\.name).joined(separator: ", ")
        case .offline(let why): return why
        }
    }
}
