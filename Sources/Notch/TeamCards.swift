import SwiftUI

/// Màn TeamLink trong notch: cuộc trò chuyện bên trái, tin nhắn + ô gửi bên phải.
struct TeamPanel: View {
    @ObservedObject var team = TeamLink.shared
    private var focused = FocusState<Bool>()

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            peerColumn.frame(width: 120)
            if team.enabled && team.hasTeam { main } else { setup }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { focusSoon() }
        .onChange(of: team.focusToken) { _, _ in focusSoon() }
    }

    private func focusSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [focused] in focused.wrappedValue = true }
    }

    // MARK: Cột trái

    private var peerColumn: some View {
        let online = Set(team.peers.map(\.device))
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Circle().fill(statusColor).frame(width: 6, height: 6)
                Text(statusText).font(.ui(10, weight: .semibold)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            }
            .padding(.bottom, 3)
            peerRow(nil, L("Cả team", "Whole team"), symbol: "person.2.fill")
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(team.members.filter { $0.device != team.device }) { member in
                        peerRow(member.device, member.name, symbol: nil, online: online.contains(member.device))
                    }
                }
            }
            if team.state == .online && team.peers.isEmpty {
                Text(L("Chưa ai khác online", "No one else online"))
                    .font(.ui(9.5)).foregroundStyle(.white.opacity(0.35))
            }
        }
    }

    private func peerRow(_ device: String?, _ name: String, symbol: String?, online: Bool = true) -> some View {
        let selected = team.target == device
        return Button { team.target = device; focusSoon() } label: {
            HStack(spacing: 6) {
                ZStack {
                    Circle().fill(.white.opacity(selected ? 0.9 : 0.14))
                    if let symbol {
                        Image(systemName: symbol).font(.system(size: 8, weight: .bold))
                    } else {
                        Text(String(name.prefix(1)).uppercased()).font(.ui(9, weight: .bold))
                    }
                }
                .foregroundStyle(selected ? .black : .white.opacity(0.85))
                .frame(width: 18, height: 18)
                // Font Pixel to hơn: thu nhỏ chữ thay vì cắt "Cả te…".
                Text(name).font(.ui(11, weight: selected ? .semibold : .regular))
                    .foregroundStyle(.white.opacity(selected ? 0.95 : 0.7)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(selected ? 0.1 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(online || selected ? 1 : 0.6)
    }

    private var statusColor: Color {
        switch team.state {
        case .online: return AlertCard.color(.green)
        case .connecting, .waiting: return AlertCard.color(.yellow)
        case .offline: return AlertCard.color(.red)
        case .off: return .white.opacity(0.3)
        }
    }

    private var statusText: String {
        switch team.state {
        case .online: return team.teamID
        case .connecting: return L("Đang nối…", "Connecting…")
        case .waiting: return L("Chờ admin duyệt", "Waiting for approval")
        case .offline(let why): return why
        case .off: return L("Đang tắt", "Off")
        }
    }

    // MARK: Cột phải

    private var main: some View {
        let messages = team.visibleMessages
        let latestKnock = messages.last(where: { $0.knock && !$0.mine })?.id
        return VStack(alignment: .leading, spacing: 7) {
            if let req = team.joinRequests.first { joinBanner(req) }
            if team.state == .waiting {
                Text(L("Đã gửi yêu cầu vào team. Đọc vân tay này cho admin để đối chiếu: \(team.fingerprint)",
                       "Request sent. Read this fingerprint to the admin so they can check it: \(team.fingerprint)"))
                    .font(.ui(11.5)).foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, minHeight: 60, maxHeight: .infinity, alignment: .topLeading)
            } else if messages.isEmpty {
                Text(team.target == nil ? L("Chưa có tin nhắn chung.", "No team messages yet.")
                                        : L("Chưa có tin nhắn riêng.", "No private messages yet."))
                    .font(.ui(11.5)).foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity, minHeight: 60, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(messages) { messageRow($0, isLatestKnock: $0.id == latestKnock) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(team.target)
                .defaultScrollAnchor(.bottom)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            inputRow
        }
    }

    /// Admin: có người xin vào team. Đối chiếu vân tay với người đó trước khi duyệt.
    private func joinBanner(_ req: TeamJoinRequest) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "person.badge.plus").font(.system(size: 11, weight: .semibold))
            VStack(alignment: .leading, spacing: 1) {
                Text(L("\(req.name) muốn vào team", "\(req.name) wants to join")).font(.ui(11, weight: .semibold))
                Text(L("Vân tay \(TeamCrypto.fingerprint(req.device))", "Fingerprint \(TeamCrypto.fingerprint(req.device))"))
                    .font(.ui(10).monospacedDigit()).foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 4)
            pill(L("Từ chối", "Decline"), fill: .white.opacity(0.14), ink: .white) { team.deny(req) }
            pill(L("Duyệt", "Approve"), fill: .white, ink: .black) { team.approve(req) }
        }
        .foregroundStyle(.white.opacity(0.9))
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.08)))
    }

    private func pill(_ title: String, fill: Color, ink: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.ui(10.5, weight: .bold)).foregroundStyle(ink)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(fill)).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func messageRow(_ m: TeamMessage, isLatestKnock: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                if m.knock { Image(systemName: "hand.wave.fill").font(.system(size: 9)).foregroundStyle(AlertCard.color(.yellow)) }
                Text(m.mine ? L("Bạn", "You") : m.fromName).font(.ui(10, weight: .semibold))
                    .foregroundStyle(.white.opacity(m.mine ? 0.4 : 0.6))
                Text(m.date, style: .time).font(.ui(9.5)).foregroundStyle(.white.opacity(0.3))
                if m.sharedByAdmin {
                    Text(L("Do admin chia sẻ", "Shared by admin"))
                        .font(.ui(9.5)).foregroundStyle(.white.opacity(0.35))
                } else if m.mine && m.fileState == nil {
                    deliveryLabel(m)
                }
            }
            if let name = m.fileName {
                fileRow(m, name: name)
            } else {
                Text(m.text).font(.ui(12)).foregroundStyle(.white.opacity(m.mine ? 0.7 : 0.92))
                    .textSelection(.enabled)
            }
            if isLatestKnock {
                HStack(spacing: 5) {
                    ForEach(TeamLink.quickReplies, id: \.self) { r in
                        smallChip(r, symbol: nil) { team.quickReply(r, to: m.from) }
                    }
                }
            }
            if !m.mine && m.fileName == nil && m.text.count > 600 {
                smallChip(L("Rái tóm tắt", "Rái, summarize"), symbol: "text.bubble") { team.summarize(m) }
                    .help(L("Gửi nội dung tin tới Claude bằng key của bạn để tóm tắt.", "Sends this message to Claude with your key to summarize it."))
            }
        }
    }

    private func fileRow(_ m: TeamMessage, name: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "doc.fill").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
            Text(name).font(.ui(12, weight: .medium)).foregroundStyle(.white.opacity(0.9)).lineLimit(1).truncationMode(.middle)
            Group {
                switch m.fileState {
                case .uploading: Text(L("đang mã hoá và tải lên…", "encrypting and uploading…"))
                case .downloading: Text(L("đang tải về…", "downloading…"))
                case .sent: deliveryLabel(m)
                case .failed(let why): Text(why).foregroundStyle(AlertCard.color(.red))
                case .saved, .none: EmptyView()
                }
            }
            .font(.ui(9.5)).foregroundStyle(.white.opacity(0.35))
            if m.fileState == .saved, let url = m.fileURL {
                smallChip(L("Mở", "Open"), symbol: nil) { NSWorkspace.shared.open(url) }
                smallChip(L("Hiện trong Finder", "Show in Finder"), symbol: nil) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
        }
    }

    private func smallChip(_ title: String, symbol: String?, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                if let symbol { Image(systemName: symbol).font(.system(size: 8.5, weight: .semibold)) }
                Text(title).font(.ui(10, weight: .semibold))
            }
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(.white.opacity(0.12)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func deliveryLabel(_ m: TeamMessage) -> some View {
        Group {
            if let d = m.delivered {
                let q = m.queued
                if d.isEmpty && q.isEmpty { Text(L("không ai nhận", "no recipients")) }
                else if q.isEmpty {
                    if d.count == 1 { Text(L("đã tới \(team.name(of: d[0]))", "delivered to \(team.name(of: d[0]))")) }
                    else { Text(L("đã tới \(d.count) máy", "delivered to \(d.count) Macs")) }
                } else if d.isEmpty {
                    Text(L("sẽ tới khi \(q.count == 1 ? team.name(of: q[0]) : "\(q.count) máy") online", "will arrive when \(q.count == 1 ? team.name(of: q[0]) : "\(q.count) Macs") come online"))
                } else {
                    Text(L("đã tới \(d.count), chờ \(q.count) máy offline", "delivered to \(d.count), \(q.count) offline"))
                }
            } else {
                Text(L("đang gửi", "sending"))
            }
        }
        .font(.ui(9.5)).foregroundStyle(.white.opacity(0.3))
    }

    private var inputRow: some View {
        HStack(spacing: 6) {
            Button { team.chooseFile() } label: {
                Image(systemName: "paperclip").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(team.canSendFile ? 0.75 : 0.25))
            }
            .buttonStyle(.plain)
            .disabled(!team.canSendFile)
            .help(L("Gửi file (mã hoá đầu cuối, tối đa 90 MB)", "Send a file (end-to-end encrypted, up to 90 MB)"))
            TextField(placeholder, text: $team.input)
                .textFieldStyle(.plain)
                .font(.ui(12))
                .foregroundStyle(.white)
                .focused(focused.projectedValue)
                .onSubmit { team.sendInput() }
                .onExitCommand { team.dismiss() }
            if team.target != nil {
                Button { team.knock() } label: {
                    Image(systemName: "hand.wave.fill").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(team.canKnock ? AlertCard.color(.yellow) : .white.opacity(0.25))
                }
                .buttonStyle(.plain)
                .disabled(!team.canKnock)
                .help(L("Gõ cửa: thẻ nổi hơn, có nút trả lời nhanh", "Knock: a more noticeable card with quick replies"))
            }
            Button { team.sendInput() } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 10, weight: .bold)).foregroundStyle(.black)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(.white.opacity(team.canSend ? 1 : 0.35)))
            }
            .buttonStyle(.plain)
            .disabled(!team.canSend)
        }
        .padding(.leading, 10).padding(.trailing, 4).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.1)))
    }

    private var placeholder: String {
        if team.state != .online { return L("Chưa kết nối", "Not connected") }
        if let t = team.target { return L("Gửi riêng cho \(team.name(of: t))…", "Message \(team.name(of: t))…") }
        return L("Gửi cả team…", "Message the team…")
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(team.hasTeam
                 ? L("TeamLink đang tắt. Bật lại trong Cài đặt.", "TeamLink is off. Turn it back on in Settings.")
                 : L("Chưa có team. Tạo team mới hoặc dán mã mời trong Cài đặt.", "No team yet. Create one or paste an invite code in Settings."))
                .font(.ui(12)).foregroundStyle(.white.opacity(0.7))
            Button { SettingsWindowController.shared.show(pane: "team") } label: {
                Text(L("Thiết lập", "Set up")).font(.ui(11, weight: .bold)).foregroundStyle(.black)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Capsule().fill(.white))
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
    }
}
