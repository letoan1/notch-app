import AppKit
import SwiftUI

/// Cài đặt TeamLink: tạo team hoặc vào bằng mã mời; khi đã có team thì xem thành viên, mời, duyệt, gỡ.
struct TeamSettingsPane: View {
    @ObservedObject var team = TeamLink.shared
    @ObservedObject private var rai = RaiAssistant.shared
    private var newServer = State(initialValue: "wss://")
    private var useTrial = State(initialValue: true)
    private var cfAccount = State(initialValue: "")
    private var cfToken = State(initialValue: "")
    private var deployStep = State<String?>(initialValue: nil)
    private var deploying = State(initialValue: false)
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
                    SRow("antenna.radiowaves.left.and.right", L("Trạng thái", "Status"), detail: statusText, divider: team.historyError != nil) {
                        Button(L("Kết nối lại", "Reconnect")) { team.sync() }
                            .buttonStyle(SButtonStyle(.secondary))
                            .disabled(!team.enabled)
                    }
                    if let until = team.trialUntil {
                        SRow("hourglass", L("Dùng thử", "Trial"), detail: trialText(until)) { EmptyView() }
                    }
                    if let notice = team.adminNotice {
                        SRow("exclamationmark.circle", L("Lưu ý", "Note"), detail: notice) {
                            Button(L("Đã hiểu", "OK")) { team.adminNotice = nil }.buttonStyle(SButtonStyle(.secondary))
                        }
                    }
                    if let error = team.historyError {
                        SRow("exclamationmark.triangle", L("Lịch sử chat", "Chat history"), detail: error, divider: false) {
                            EmptyView()
                        }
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
                 note: L("Xin mã mời từ admin. Mã hết hạn sau 24 giờ và admin duyệt từng yêu cầu.",
                         "Ask your admin for an invite code. Codes expire after 24 hours, and the admin reviews each request.")) {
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
                 note: L("Máy này thành admin: tạo mã mời, duyệt và gỡ thành viên. Tin luôn mã hoá đầu cuối, server nào cũng không đọc được.",
                         "This Mac becomes the admin: it creates invites and approves or removes members. Messages are always end-to-end encrypted; no server can read them.")) {
            SRow("server.rack", L("Server", "Server"),
                 detail: useTrial.wrappedValue
                    ? L("Dùng thử miễn phí trên server của Roost: 14 ngày, tối đa 5 máy, 100 MB file mỗi ngày.",
                        "Free trial on Roost's server: 14 days, up to 5 Macs, 100 MB of files a day.")
                    : L("Server của bạn, không giới hạn ngày và số máy.", "Your own server, no limit on days or Macs.")) {
                SSegmented(useTrial.projectedValue, [true, false], title: { $0 ? L("Dùng thử", "Trial") : L("Server riêng", "Own server") })
                    .frame(width: 220)
            }
            if !useTrial.wrappedValue {
                SRow("link", L("Địa chỉ server", "Server address"), detail: L("Thử ở máy: ws://localhost:8787", "Local test: ws://localhost:8787")) {
                    STextField("wss://…", text: newServer.projectedValue, width: 240)
                }
                SBlock {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("Chưa có server? Roost dựng giúp vào tài khoản Cloudflare của bạn (gói Free là đủ). Tạo API token với quyền Workers Scripts: Edit và Workers R2 Storage: Edit. Token chỉ dùng cho lần dựng này, Roost không lưu.",
                               "No server yet? Roost can set one up in your Cloudflare account (the Free plan is enough). Create an API token with Workers Scripts: Edit and Workers R2 Storage: Edit. The token is used for this setup only; Roost doesn't keep it."))
                            .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            STextField("Account ID", text: cfAccount.projectedValue, width: 200)
                            STextField("API token", text: cfToken.projectedValue, secure: true, width: 200)
                        }
                        HStack(spacing: 8) {
                            Button(L("Tạo token", "Create a token")) { NSWorkspace.shared.open(CloudflareDeploy.tokenPage) }
                                .buttonStyle(SButtonStyle(.secondary))
                            Button(deploying.wrappedValue ? L("Đang dựng…", "Setting up…") : L("Dựng server", "Set up server")) { deploy() }
                                .buttonStyle(SButtonStyle(.primary))
                                .disabled(deploying.wrappedValue || cfAccount.wrappedValue.isEmpty || cfToken.wrappedValue.isEmpty)
                            if let step = deployStep.wrappedValue {
                                Text(step).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                    }
                }
            }
            SRow("number", L("Mã team", "Team"),
                 detail: L("Chữ thường, số và gạch nối, 3 đến 64 ký tự.", "Lowercase letters, digits and dashes, 3 to 64 characters."),
                 divider: false) {
                HStack(spacing: 6) {
                    STextField("my-team", text: newTeam.projectedValue, width: 150)
                    Button(L("Tạo", "Create")) {
                        let server = useTrial.wrappedValue ? TeamLink.trialServer : newServer.wrappedValue
                        error.wrappedValue = team.createTeam(server: server, team: newTeam.wrappedValue)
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

    private func deploy() {
        deploying.wrappedValue = true
        error.wrappedValue = nil
        let account = cfAccount.wrappedValue, token = cfToken.wrappedValue
        Task { @MainActor in
            do {
                let url = try await CloudflareDeploy.deploy(account: account, token: token) { deployStep.wrappedValue = $0 }
                newServer.wrappedValue = url
                cfToken.wrappedValue = ""
                deployStep.wrappedValue = L("Xong. Server: \(url)", "Done. Server: \(url)")
            } catch {
                deployStep.wrappedValue = nil
                self.error.wrappedValue = error.localizedDescription
            }
            deploying.wrappedValue = false
        }
    }

    private func muteRow(_ peer: String?, _ name: String) -> some View {
        SRow("bell", name) {
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                Menu(team.isMuted(peer) ? L("Đang tắt tiếng", "Muted") : L("Đang bật", "On")) {
                    Button(L("Tắt 1 giờ", "Mute for 1 hour")) { team.mute(peer, until: Date().addingTimeInterval(3600)) }
                    Button(L("Tắt đến ngày mai", "Mute until tomorrow")) {
                        team.mute(peer, until: Calendar.current.dateInterval(of: .day, for: Date())?.end)
                    }
                    Button(L("Bật thông báo", "Unmute")) { team.mute(peer, until: nil) }
                }.fixedSize()
            }
        }
    }

    // MARK: Đã có team

    @ViewBuilder private var teamSection: some View {
        SSection(L("Thông báo", "Notifications")) {
            SToggleRow(icon: "hand.wave", title: L("Cho lời gõ cửa qua khi tắt tiếng", "Allow knocks while muted"), isOn: $team.allowMutedKnocks)
            muteRow(nil, L("Cả team", "Whole team"))
            ForEach(team.members.filter { $0.device != team.device }) { member in muteRow(member.device, member.name) }
        }
        if team.isAdmin {
            SSection(L("Rái cho thành viên", "Team Rái"),
                     note: L("Khi Mac này online, thành viên có thể hỏi @Rái trong Cả team hoặc chat riêng với admin. Mac này gửi câu hỏi tới Anthropic và chịu chi phí API, gồm cả lượt tra web khi cần.",
                             "While this Mac is online, members can ask @Rái in the team chat or a DM with the admin. This Mac sends their questions to Anthropic and pays for API usage, including web searches when needed.")) {
                SToggleRow(icon: "sparkles", title: L("Cho thành viên hỏi @Rái", "Let members ask @Rái"), isOn: $team.hostTeamRai)
                    .disabled(!rai.hasKey && !team.hostTeamRai)
                if !rai.hasKey {
                    Button(L("Thêm API key trên máy admin", "Add an API key on the admin Mac")) { SettingsWindowController.shared.show(pane: "rai") }
                }
            }
            SSection(L("Mời thành viên", "Invite"),
                     note: L("Bạn có thể gửi cùng một mã cho nhiều người. Duyệt từng yêu cầu trên notch sau khi đối chiếu vân tay của máy.",
                             "You can share one code with several people. Check each Mac’s fingerprint before approving its request on the notch.")) {
                SRow("ticket", L("Mã mời", "Invite code"), detail: L("Hết hạn sau 24 giờ.", "Expires after 24 hours.")) {
                    HStack(spacing: 6) {
                        if let inv = team.lastInvite {
                            Text(inv).font(.system(size: 10, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                                .frame(width: 160).textSelection(.enabled)
                            Button(copied.wrappedValue ? L("Đã chép", "Copied") : L("Chép", "Copy")) {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(inv, forType: .string)
                                copied.wrappedValue = true
                            }
                            .buttonStyle(SButtonStyle(.secondary))
                        }
                        Button(team.lastInvite == nil ? L("Tạo mã mời", "Create invite") : L("Tạo mã mới", "Create new code")) {
                            copied.wrappedValue = false
                            team.makeInvite()
                        }
                        .buttonStyle(SButtonStyle(.primary))
                        .disabled(team.state != .online)
                    }
                }
                SRow("clock.arrow.circlepath", L("Chia sẻ lịch sử với người mới", "Share history with new members"),
                     detail: L("Khi duyệt, gửi tối đa 100 tin chữ gần đây trong Cả team từ máy này.",
                               "On approval, share up to 100 recent team messages from this Mac."),
                     divider: !team.joinRequests.isEmpty) {
                    Toggle("", isOn: $team.shareHistoryWithNewMembers)
                        .toggleStyle(.switch).controlSize(.small).tint(SUI.accent)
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
                    : L("Xoá team khỏi máy này.", "Removes the team from this Mac.")) {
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

    private func trialText(_ until: Date) -> String {
        let days = max(0, Int(ceil(until.timeIntervalSinceNow / 86_400)))
        let cap = team.trialMaxMembers.map { L(", tối đa \($0) máy", ", up to \($0) Macs") } ?? ""
        return L("Còn \(days) ngày trên server dùng thử của Roost\(cap). Muốn dùng lâu dài, dựng server riêng (miễn phí) rồi tạo team mới.",
                 "\(days) days left on Roost's trial server\(cap). For long-term use, set up your own server (free) and create a new team.")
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
