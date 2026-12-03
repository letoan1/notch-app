import SwiftUI

/// Màn TeamLink trong notch: cuộc trò chuyện bên trái, tin nhắn + ô gửi bên phải.
struct TeamPanel: View {
    @ObservedObject var team = TeamLink.shared
    private var confirmingKnockState = State<String?>(initialValue: nil)
    private var confirmingKnock: String? {
        get { confirmingKnockState.wrappedValue }
        nonmutating set { confirmingKnockState.wrappedValue = newValue }
    }
    private var dropTargetState = State<String?>(initialValue: nil)
    private var dropTarget: String? {
        get { dropTargetState.wrappedValue }
        nonmutating set { dropTargetState.wrappedValue = newValue }
    }
    private var reactionPicker = State<String?>(initialValue: nil)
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
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 3) {
                        if let device {
                            Circle().fill(online ? (team.activities[device]?.active == true ? Color.orange : .green) : .gray)
                                .frame(width: 5, height: 5)
                        }
                        Text(name).font(.ui(11, weight: selected ? .semibold : .regular))
                            .foregroundStyle(.white.opacity(selected ? 0.95 : 0.7)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    if let device, let activity = team.activities[device], activity.active {
                        Text(activity.label).font(.ui(9)).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(selected ? 0.1 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(online || selected ? 1 : 0.6)
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(dropTarget == (device ?? "*") ? Color.accentColor : .clear))
        .onDrop(of: [.fileURL], isTargeted: Binding(get: { dropTarget == (device ?? "*") }, set: {
            if $0 { dropTarget = device ?? "*" } else if dropTarget == (device ?? "*") { dropTarget = nil }
        })) { providers in
            guard team.state == .online, !providers.isEmpty else { return false }
            let scope = (team.root, team.teamID, team.server)
            team.target = device
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url, url.isFileURL else { return }
                    Task { @MainActor in
                        guard scope == (team.root, team.teamID, team.server) else { return }
                        team.sendFile(url, peer: device)
                    }
                }
            }
            return true
        }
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
                GeometryReader { viewport in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            ForEach(messages) { message in
                                messageRow(message, isLatestKnock: message.id == latestKnock)
                                    .onGeometryChange(for: Bool.self) { proxy in
                                        let frame = proxy.frame(in: .named("teamMessages"))
                                        return frame.maxY > 0 && frame.minY < viewport.size.height
                                    } action: { visible in
                                        if visible { team.seen(message.id) }
                                    }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .coordinateSpace(name: "teamMessages")
                    .id(team.target)
                    .defaultScrollAnchor(.bottom)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            raiComposer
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
                if m.bot == "rai" { Image(systemName: "sparkles").font(.system(size: 10)).foregroundStyle(.mint) }
                Text(m.bot == "rai" ? L("Rái trả lời ", "Rái replied to ") + m.fromName : (m.mine ? L("Bạn", "You") : m.fromName)).font(.ui(10, weight: .semibold))
                    .foregroundStyle(.white.opacity(m.mine ? 0.4 : 0.6))
                Text(m.date, style: .time).font(.ui(9.5)).foregroundStyle(.white.opacity(0.3))
                if m.sharedByAdmin {
                    Text(L("Do admin chia sẻ", "Shared by admin"))
                        .font(.ui(9.5)).foregroundStyle(.white.opacity(0.35))
                } else if m.mine && m.fileState == nil {
                    deliveryLabel(m)
                } else if !m.mine {
                    Button {
                        reactionPicker.wrappedValue = reactionPicker.wrappedValue == m.id ? nil : m.id
                    } label: {
                        Image(systemName: "face.smiling")
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                            .frame(width: 20, height: 18).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(team.state != .online)
                    .help(L("Thả cảm xúc", "React"))
                    .accessibilityLabel(L("Thả cảm xúc", "React"))
                    if reactionPicker.wrappedValue == m.id {
                        HStack(spacing: 1) {
                            ForEach(TeamLink.emoji, id: \.self) { emoji in
                                Button {
                                    team.react(emoji, to: m)
                                    reactionPicker.wrappedValue = nil
                                } label: {
                                    Text(emoji).font(.system(size: 12)).frame(width: 21, height: 18)
                                }
                                .buttonStyle(.plain)
                                .disabled(team.state != .online)
                            }
                        }
                        .padding(.horizontal, 3).background(.white.opacity(0.09), in: Capsule())
                    }
                }
            }
            if let name = m.fileName {
                fileRow(m, name: name)
            } else {
                Text(m.bot == "rai" ? Self.linkedAnswer(m.text) : AttributedString(m.text)).font(.ui(12)).foregroundStyle(.white.opacity(m.mine ? 0.7 : 0.92))
                    .textSelection(.enabled)
                    .padding(.horizontal, m.bot == "rai" ? 7 : 0)
                    .padding(.vertical, m.bot == "rai" ? 4 : 0)
                    .background(RoundedRectangle(cornerRadius: 7).fill(m.bot == "rai" ? Color.mint.opacity(0.1) : .clear))
            }
            if let reactions = m.reactions, !reactions.isEmpty {
                HStack(spacing: 4) {
                    ForEach(TeamLink.emoji, id: \.self) { emoji in
                        let people = reactions.filter { $0.value == emoji }.keys.sorted().map(team.name(of:))
                        if !people.isEmpty {
                            HStack(spacing: 3) {
                                Text(emoji)
                                if people.count > 1 { Text(String(people.count)).monospacedDigit() }
                            }
                            .font(.ui(10)).padding(.horizontal, 5).padding(.vertical, 2)
                            .background(.white.opacity(0.08), in: Capsule())
                            .help(people.joined(separator: ", "))
                        }
                    }
                }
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
        .contextMenu {
            if !m.mine && !m.sharedByAdmin {
                ForEach(TeamLink.emoji, id: \.self) { emoji in
                    Button(emoji) { team.react(emoji, to: m) }.disabled(team.state != .online)
                }
            }
        }
    }

    private static func linkedAnswer(_ text: String) -> AttributedString {
        var result = AttributedString()
        for (index, line) in text.components(separatedBy: "\n").enumerated() {
            if index > 0 { result += AttributedString("\n") }
            if let url = URL(string: line), ["https", "http"].contains(url.scheme?.lowercased() ?? ""), let host = url.host {
                var link = AttributedString(host)
                link.link = url
                result += link
            } else {
                result += AttributedString(line)
            }
        }
        return result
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
            if let seen = m.seenBy, !seen.isEmpty {
                Label(L("Đã xem", "Seen"), systemImage: "eye")
                    .help(seen.map(team.name(of:)).joined(separator: ", "))
                    .foregroundStyle(.white.opacity(0.85))
            } else if let d = m.delivered {
                let q = m.queued
                if d.isEmpty && q.isEmpty { Text(L("không ai nhận", "no recipients")) }
                else if q.isEmpty {
                    Text(L("Đã tới", "Delivered")).help(d.map(team.name(of:)).joined(separator: ", "))
                } else if d.isEmpty {
                    Text(L("sẽ tới khi \(q.count == 1 ? team.name(of: q[0]) : "\(q.count) máy") online", "will arrive when \(q.count == 1 ? team.name(of: q[0]) : "\(q.count) Macs") come online"))
                } else {
                    Text(L("đã tới \(d.count), chờ \(q.count) máy offline", "delivered to \(d.count), \(q.count) offline"))
                }
            } else {
                Text(L("đang gửi", "sending"))
            }
        }
        .font(.ui(9.5)).foregroundStyle(.white.opacity(0.62))
    }

    @ViewBuilder private var raiComposer: some View {
        if let error = team.raiError {
            HStack {
                Text(error).font(.ui(10)).foregroundStyle(.orange)
                if !RaiAssistant.shared.hasKey {
                    smallChip(L("Thêm key", "Add key"), symbol: "key") { SettingsWindowController.shared.show(pane: "rai") }
                }
            }
        }
        if team.raiThinking {
            Label(L("Rái đang nghĩ…", "Rái is thinking…"), systemImage: "sparkles")
                .font(.ui(10)).foregroundStyle(.mint)
        }
        if team.raiQuestion != nil {
            if team.raiConsentPending {
                Text(team.usesTeamRai ? L("Mac admin sẽ gửi câu hỏi này tới api.anthropic.com bằng key của admin. Rái có thể tra web để kiểm chứng thông tin mới.", "The admin Mac will send this question to api.anthropic.com using its API key and may search the web for current information.") : L("Roost sẽ gửi câu hỏi này tới api.anthropic.com bằng API key Rái của bạn. Rái có thể tra web để kiểm chứng thông tin mới.",
                       "Roost will send this question to api.anthropic.com using your Rái API key. Rái may search the web for current information."))
                    .font(.ui(10)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 5) {
                if !team.usesTeamRai && team.raiContextCount > 0 {
                    smallChip(L("Gửi kèm \(team.raiContextCount) tin gần nhất", "Include \(team.raiContextCount) recent messages"),
                              symbol: team.raiContext == nil ? "square" : "checkmark.square.fill") { team.toggleRaiContext() }
                }
                if team.raiConsentPending {
                    smallChip(L("Đồng ý gửi", "Agree and send"), symbol: nil) { team.confirmRaiConsent() }
                    smallChip(L("Huỷ", "Cancel"), symbol: nil) { team.resetRaiOptions() }
                }
            }
        } else if let token = team.input.components(separatedBy: .whitespacesAndNewlines).last,
                  token.hasPrefix("@"), "@rai".hasPrefix(token.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)) {
            smallChip("@Rái", symbol: "sparkles") {
                team.input = String(team.input.dropLast(token.count)) + "@Rái "
                focusSoon()
            }
        }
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
                Button {
                    if let peer = team.target, let activity = team.activities[peer], activity.kind == "focus", activity.active {
                        confirmingKnock = peer
                    } else { team.knock() }
                } label: {
                    Image(systemName: "hand.wave.fill").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(team.canKnock ? AlertCard.color(.yellow) : .white.opacity(0.25))
                }
                .buttonStyle(.plain)
                .confirmationDialog(L("Đồng đội đang tập trung", "Your teammate is focusing"),
                                    isPresented: Binding(get: { confirmingKnock != nil }, set: { if !$0 { confirmingKnock = nil } }),
                                    presenting: confirmingKnock) { peer in
                    Button(L("Vẫn gõ cửa", "Knock anyway")) { if team.target == peer { team.knock() } }
                    Button(L("Huỷ", "Cancel"), role: .cancel) {}
                }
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
