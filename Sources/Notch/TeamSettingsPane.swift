import AppKit
import SwiftUI

/// Cài đặt TeamLink: tạo team hoặc vào bằng mã mời; khi đã có team thì xem thành viên, mời, duyệt, gỡ.
struct TeamSettingsPane: View {
    @ObservedObject var team = TeamLink.shared
    private var newServer = State(initialValue: "wss://")
    private var newTeam = State(initialValue: "")
    private var code = State(initialValue: "")
    private var error = State<String?>(initialValue: nil)
    private var copied = State(initialValue: false)

    var body: some View {
        SPage {
            SSection("TeamLink",
                     note: L("Gửi tin lên notch của đồng đội ở bất cứ đâu, qua server relay của team. Tin được mã hoá đầu cuối: server chỉ chuyển gói, không đọc được nội dung. Máy nhận chỉ hiện thẻ, không chạy gì.",
                             "Send messages to your teammates' notches anywhere, through your team's relay server. Messages are end-to-end encrypted: the server only relays them and can't read them. The receiving Mac only shows a card and runs nothing.")) {
                SRow("person.crop.circle", L("Tên hiển thị", "Display name"),
                     detail: L("Đồng đội thấy tên này. Đổi tên có hiệu lực khi vào team.", "What your teammates see. Takes effect when you join a team.")) {
                    STextField("Mac", text: $team.displayName, width: 180)
                }
                SRow("touchid", L("Vân tay máy này", "This Mac's fingerprint"),
                     detail: L("Đọc cho admin khi xin vào team để đối chiếu.", "Read it to the admin when joining so they can check it."),
                     divider: team.hasTeam) {
                    Text(team.fingerprint).font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .textSelection(.enabled)
                }
                if team.hasTeam {
                    SToggleRow(icon: "power", title: L("Bật TeamLink", "Turn on TeamLink"), isOn: $team.enabled)
                    SRow("antenna.radiowaves.left.and.right", L("Trạng thái", "Status"), detail: statusText, divider: false) {
                        Button(L("Kết nối lại", "Reconnect")) { team.sync() }
                            .buttonStyle(SButtonStyle(.secondary))
                            .disabled(!team.enabled)
                    }
                }
            }
            if team.hasTeam { teamSection } else { startSections }
        }
        .onAppear { team.prepareIdentity() }
    }

    // MARK: Chưa có team

    @ViewBuilder private var startSections: some View {
        SSection(L("Vào team bằng mã mời", "Join with an invite code"),
                 note: L("Admin của team tạo mã trong Cài đặt TeamLink của họ. Mã dùng một lần, hết hạn sau 24 giờ.",
                         "The team's admin creates a code in their TeamLink settings. Each code works once and expires after 24 hours.")) {
            SRow("ticket", L("Mã mời", "Invite code"), divider: false) {
                HStack(spacing: 6) {
                    STextField("roost-team:…", text: code.projectedValue, width: 220)
                    Button(L("Vào", "Join")) {
                        error.wrappedValue = team.join(code: code.wrappedValue)
                        if error.wrappedValue == nil { code.wrappedValue = "" }
                    }
                    .buttonStyle(SButtonStyle(.primary))
                    .disabled(code.wrappedValue.isEmpty)
                }
            }
        }
        SSection(L("Tạo team mới", "Create a team"),
                 note: L("Máy này thành admin: tạo mã mời, duyệt và gỡ thành viên. Cần một server relay (xem server/team-link trong repo).",
                         "This Mac becomes the admin: it creates invites and approves or removes members. Needs a relay server (see server/team-link in the repo).")) {
            SRow("server.rack", L("Server", "Server"), detail: L("Thử ở máy: ws://localhost:8787", "Local test: ws://localhost:8787")) {
                STextField("wss://…", text: newServer.projectedValue, width: 240)
            }
            SRow("number", L("Mã team", "Team"),
                 detail: L("Chữ thường, số và gạch nối, 3 đến 64 ký tự.", "Lowercase letters, digits and dashes, 3 to 64 characters."),
                 divider: false) {
                HStack(spacing: 6) {
                    STextField("my-team", text: newTeam.projectedValue, width: 150)
                    Button(L("Tạo", "Create")) {
                        error.wrappedValue = team.createTeam(server: newServer.wrappedValue, team: newTeam.wrappedValue)
                    }
                    .buttonStyle(SButtonStyle(.primary))
                    .disabled(newTeam.wrappedValue.isEmpty)
                }
            }
        }
        if let e = error.wrappedValue {
            Text(e).font(.ui(12)).foregroundStyle(.red)
        }
    }

    // MARK: Đã có team

    @ViewBuilder private var teamSection: some View {
        if team.isAdmin {
            SSection(L("Mời thành viên", "Invite"),
                     note: L("Gửi mã cho người cần vào (Slack, tin nhắn…). Họ dán vào Cài đặt TeamLink, bạn duyệt trên notch sau khi đối chiếu vân tay.",
                             "Send the code to the person (Slack, a message…). They paste it in their TeamLink settings, and you approve on the notch after checking their fingerprint.")) {
                SRow("ticket", L("Mã mời", "Invite code"),
                     detail: team.lastInvite == nil ? L("Dùng một lần, hết hạn sau 24 giờ.", "Works once, expires after 24 hours.") : nil,
                     divider: !team.joinRequests.isEmpty) {
                    if let inv = team.lastInvite {
                        HStack(spacing: 6) {
                            Text(inv).font(.system(size: 10, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                                .frame(width: 200).textSelection(.enabled)
                            Button(copied.wrappedValue ? L("Đã chép", "Copied") : L("Chép", "Copy")) {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(inv, forType: .string)
                                copied.wrappedValue = true
                            }
                            .buttonStyle(SButtonStyle(.secondary))
                        }
                    } else {
                        Button(L("Tạo mã mời", "Create invite")) { copied.wrappedValue = false; team.makeInvite() }
                            .buttonStyle(SButtonStyle(.primary))
                            .disabled(team.state != .online)
                    }
                }
                ForEach(team.joinRequests) { req in
                    SRow("person.badge.plus", req.name,
                         detail: L("Vân tay \(TeamCrypto.fingerprint(req.device))", "Fingerprint \(TeamCrypto.fingerprint(req.device))"),
                         divider: req != team.joinRequests.last) {
                        HStack(spacing: 6) {
                            Button(L("Từ chối", "Decline")) { team.deny(req) }.buttonStyle(SButtonStyle(.secondary))
                            Button(L("Duyệt", "Approve")) { team.approve(req) }.buttonStyle(SButtonStyle(.primary))
                        }
                    }
                }
            }
        }
        SSection(L("Thành viên", "Members"), note: L("Team \(team.teamID).", "Team \(team.teamID).")) {
            if team.members.isEmpty {
                Text(team.state == .waiting ? L("Đang chờ admin duyệt.", "Waiting for the admin to approve.")
                                            : L("Chưa có danh sách.", "No list yet."))
                    .font(.ui(12)).foregroundStyle(.secondary).padding(.vertical, 6)
            }
            ForEach(team.members) { m in
                SRow(m.device == team.root ? "crown" : "person", memberTitle(m),
                     detail: TeamCrypto.fingerprint(m.device), divider: m != team.members.last) {
                    if team.isAdmin && m.device != team.device {
                        Button(L("Gỡ", "Remove")) { team.remove(m) }.buttonStyle(SButtonStyle(.secondary))
                    }
                }
            }
        }
        SSection(L("Rời team", "Leave team"),
                 note: team.isAdmin
                    ? L("Bạn là admin: rời team thì không còn ai mời hay duyệt được nữa.", "You're the admin: if you leave, no one can invite or approve anymore.")
                    : L("Xoá team khỏi máy này. Muốn vào lại thì cần mã mời mới.", "Removes the team from this Mac. You'll need a new invite to rejoin.")) {
            SRow("rectangle.portrait.and.arrow.right", L("Rời team \(team.teamID)", "Leave \(team.teamID)"), divider: false) {
                Button(L("Rời team", "Leave")) { team.leaveTeam() }.buttonStyle(SButtonStyle(.secondary))
            }
        }
    }

    private func memberTitle(_ m: TeamMember) -> String {
        var t = m.name
        if m.device == team.device { t += L(" (máy này)", " (this Mac)") }
        if m.device == team.root { t += L(", admin", ", admin") }
        return t
    }

    private var statusText: String {
        switch team.state {
        case .off: return L("Đang tắt.", "Off.")
        case .connecting: return L("Đang nối…", "Connecting…")
        case .waiting: return L("Đã gửi yêu cầu, chờ admin duyệt.", "Request sent, waiting for the admin.")
        case .online:
            return team.peers.isEmpty
                ? L("Đã kết nối. Chưa ai khác online.", "Connected. No one else online.")
                : L("Đã kết nối. Online: ", "Connected. Online: ") + team.peers.map(\.name).joined(separator: ", ")
        case .offline(let why): return why
        }
    }
}
