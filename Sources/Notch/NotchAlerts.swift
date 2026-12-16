import AppKit
import SwiftUI

// MARK: - Cài đặt "Thông báo trên notch"

/// Cài đặt riêng cho các thông báo hệ thống và Giữ máy thức (tách khỏi SettingsStore cho gọn).
@MainActor
final class AlertSettings: ObservableObject {
    static let shared = AlertSettings()

    @Published var battery: Bool { didSet { save(battery, "alerts.battery") } }
    @Published var capsLock: Bool { didSet { save(capsLock, "alerts.capsLock") } }
    /// Đổi bộ gõ tiếng Việt / tiếng Anh của macOS: hiện V hoặc E.
    @Published var inputSource: Bool { didSet { save(inputSource, "alerts.inputSource") } }
    @Published var network: Bool { didSet { save(network, "alerts.network") } }
    @Published var downloadsToTray: Bool { didSet { save(downloadsToTray, "alerts.downloadsToTray") } }
    /// Thẻ từ lệnh `roost push` (script, cron, n8n trên máy này).
    @Published var push: Bool { didSet { save(push, "alerts.push") } }
    /// Live Activity từ `roost live` (giao hàng, tỷ số, build…) trên cánh notch.
    @Published var live: Bool { didSet { save(live, "alerts.live"); if !live { LiveActivityCenter.shared.clearAll() } } }
    /// Thay HUD âm lượng / độ sáng / đèn bàn phím của macOS (cần quyền Trợ năng).
    @Published var hud: Bool { didSet { save(hud, "alerts.hud"); SystemHUD.shared.sync() } }
    /// Giờ hết làm, tính bằng phút từ 0:00 (mặc định 18:00).
    @Published var workEndMinutes: Int { didSet { save(workEndMinutes, "awake.workEnd") } }
    @Published var awakeStopOnLowBattery: Bool { didSet { save(awakeStopOnLowBattery, "awake.stopLowBattery") } }
    @Published var awakeStopOnLid: Bool { didSet { save(awakeStopOnLid, "awake.stopLid") } }
    /// Gập máy mà có màn rời: vẫn giữ thức (kể cả chạy pin).
    @Published var awakeClosedLid: Bool { didSet { save(awakeClosedLid, "awake.closedLid"); KeepAwake.shared.syncClosedLid() } }

    private init() {
        let d = UserDefaults.standard
        battery = d.object(forKey: "alerts.battery") as? Bool ?? true
        capsLock = d.object(forKey: "alerts.capsLock") as? Bool ?? true
        inputSource = d.object(forKey: "alerts.inputSource") as? Bool ?? true
        network = d.object(forKey: "alerts.network") as? Bool ?? true
        downloadsToTray = d.object(forKey: "alerts.downloadsToTray") as? Bool ?? true
        push = d.object(forKey: "alerts.push") as? Bool ?? true
        live = d.object(forKey: "alerts.live") as? Bool ?? true
        hud = d.object(forKey: "alerts.hud") as? Bool ?? true
        workEndMinutes = d.object(forKey: "awake.workEnd") as? Int ?? 18 * 60
        awakeStopOnLowBattery = d.object(forKey: "awake.stopLowBattery") as? Bool ?? true
        awakeStopOnLid = d.object(forKey: "awake.stopLid") as? Bool ?? true
        awakeClosedLid = d.object(forKey: "awake.closedLid") as? Bool ?? true
    }

    private func save(_ value: Any, _ key: String) { UserDefaults.standard.set(value, forKey: key) }

    /// Mốc giờ hết làm hôm nay (nil nếu đã qua).
    var workEndToday: Date? {
        let cal = Calendar.current
        guard let end = cal.date(bySettingHour: workEndMinutes / 60, minute: workEndMinutes % 60, second: 0, of: Date()),
              end > Date() else { return nil }
        return end
    }

    var workEndText: String { String(format: "%d:%02d", workEndMinutes / 60, workEndMinutes % 60) }
}

// MARK: - Thông báo dạng thẻ

/// Thẻ thông báo: notch thả xuống thành một thẻ rộng có icon, tiêu đề đậm và 1-2 dòng mô tả.
struct NotchAlert: Equatable, Identifiable {
    enum Kind: String { case lowBattery, batteryFull, engineOn, networkLost, networkBack, awakeEnding, awakeOff, focusEnded, device, keyboardLock, permissionLost, automationDenied, moneyReceived, push, team, lookup, prBase, claudeHook }
    enum Tone { case red, green, yellow, blue, neutral }
    enum Icon: Equatable {
        case battery(Double)
        case symbol(String)
    }
    enum Action: Equatable { case none, batterySettings, networkSettings, extendAwake, startFocusBreak, unlockKeyboard, grantPermission, automationSettings, open(URL), claudeSession(String), openRai, openTeam, teamMessage(String?), reveal(URL), raiLookupMore, raiSettings, openRaiHome, openNotch, retargetPR(repo: String, number: Int, base: String), installClaudeHook, claudeSettings }

    /// Cập nhật thẻ đang hiện (cùng `key`) thì giữ id cũ để SwiftUI chỉ đổi nội dung, không thả lại.
    var id = UUID()
    let kind: Kind
    var title: String
    /// Phần tô màu theo tone ngay sau tiêu đề (ví dụ "10%").
    var highlight: String?
    var subtitle: String
    var icon: Icon
    var tone: Tone
    /// 2 = quan trọng (hiện cả khi toàn màn hình), 1 = thường, 0 = thông tin.
    var priority: Int
    var duration: TimeInterval
    var action: Action
    /// Thẻ thiết bị: % pin vẽ thành vòng bên phải (nil = không đọc được).
    var ring: Int? = nil
    /// Thẻ `roost push`: ID do script đặt (cùng ID thì thay thế nhau).
    var pushID: String? = nil
    /// Thanh tiến độ 0...1 dưới mô tả (nil = không có).
    var progress: Double? = nil
    var liveEnded = false
    var pitTyre: FocusTimer.Compound? = nil
    var nextStint = false
    var podium = false
    var strategyComplete = false
    var radio: RaceCall? = nil
    var radioExpiry: Date? = nil
    var demo: RaceDemo.Scene? = nil
    var purple: [Int] = []
    var lightsAt: Date? = nil
    var broadcastAt: Date? = nil
    /// Nút phụ ở mép phải thẻ (ví dụ "Đổi sang main"); bấm vào nút chạy `buttonAction` thay cho `action`.
    var button: String? = nil
    var buttonAction: Action = .none

    static func == (a: NotchAlert, b: NotchAlert) -> Bool { a.id == b.id }

    /// Khoá thay thế: cùng loại thì thay nhau, riêng thẻ push theo ID của script.
    var key: String {
        kind == .push ? "push:" + (pushID ?? id.uuidString)
            : kind == .team ? "team:" + (pushID ?? id.uuidString)
            : kind == .prBase ? "pr:" + (pushID ?? id.uuidString) : kind.rawValue
    }

    static let cardHeight: CGFloat = 62
    /// Thẻ thiết bị chỉ có một dòng tên + vòng pin nhỏ: thấp hơn. Có thanh tiến độ: cao hơn chút.
    var height: CGFloat {
        if let demo { return demo.cardHeight }
        if broadcastAt != nil { return progress != nil ? 91 : 83 }
        return kind == .device ? 46 : kind == .lookup ? 112 : progress != nil ? 70 : Self.cardHeight
    }
    static let cardWidth: CGFloat = 420
}

/// Hàng đợi thẻ thông báo: mỗi lúc một thẻ, thẻ quan trọng chen lên trước, cùng loại thì thay thế.
@MainActor
final class AlertCenter {
    static let shared = AlertCenter()

    /// Đặt thẻ lên các notch (nil = gỡ). Trả false nếu chưa hiện được (notch đang mở).
    var apply: ((NotchAlert?) -> Bool)?
    /// NotchController gắn vào: mở notch (thẻ Claude Code đang chờ hiện trong đó).
    var openNotch: (() -> Void)?
    private(set) var current: NotchAlert?
    private var queue: [NotchAlert] = []
    private var timer: Timer?
    private var hovering = false

    func post(_ alert: NotchAlert) {
        var alert = alert
        if RaceEngineer.on && alert.demo == nil { alert.radio = RaceCall.forAlert(alert) }
        if Theme.isF1 && !RaceOptions.shared.minimal && alert.demo == nil && [.push,.focusEnded,.lowBattery,.batteryFull,.networkLost,.networkBack,.engineOn].contains(alert.kind) &&
            (PitWall.shared.broadcast || alert.lightsAt != nil || !alert.purple.isEmpty) {
            alert.broadcastAt = .now
        }
        queue.removeAll { $0.key == alert.key }
        if let c = current {
            if c.key == alert.key || alert.priority > c.priority {
                if c.key == alert.key {
                    if alert.demo == nil && alert.radio == nil { alert.id = c.id }
                } else { queue.insert(c, at: 0) }
                show(alert)
            } else {
                queue.append(alert)
                queue.sort { $0.priority > $1.priority }
            }
        } else {
            show(alert)
        }
    }

    /// Gỡ thẻ của một loại (đang hiện hoặc đang chờ), ví dụ có mạng lại thì bỏ thẻ mất mạng.
    func dismiss(_ kind: NotchAlert.Kind) {
        queue.removeAll { $0.kind == kind }
        if current?.kind == kind { finish() }
    }

    /// Gỡ thẻ theo khoá (thẻ `roost push --clear --id …`).
    func dismiss(key: String) {
        queue.removeAll { $0.key == key }
        if current?.key == key { finish() }
    }

    /// Chuột trên thẻ: giữ thẻ mở.
    func setHovering(_ value: Bool) { hovering = value }

    /// Bấm vào thẻ: chạy hành động (hoặc hành động của nút phụ) rồi đóng.
    func activate(onButton: Bool = false) {
        guard let alert = current else { return }
        switch onButton && alert.button != nil ? alert.buttonAction : alert.action {
        case .none: break
        case .batterySettings:
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!)
        case .networkSettings:
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension")!)
        case .extendAwake:
            KeepAwake.shared.extend(minutes: 15)
        case .startFocusBreak:
            FocusTimer.shared.beginBreak()
        case .unlockKeyboard:
            KeyboardCleaner.shared.unlock()
        case .grantPermission:
            PermissionWatch.shared.grantFirstMissing()
        case .automationSettings:
            openPrivacyPane("Privacy_Automation")
        case let .open(url):
            NSWorkspace.shared.open(url)
        case let .claudeSession(session):
            PermissionCenter.active?.openStalled(session)
        case .openRai:
            RaiAssistant.shared.home = false
            RaiAssistant.shared.showInNotch?()
        case .openRaiHome:
            RaiAssistant.shared.openHome()
        case .openTeam:
            TeamLink.shared.showInNotch?()
        case let .teamMessage(peer):
            TeamLink.shared.openConversation(peer)
        case let .reveal(url):
            NSWorkspace.shared.activateFileViewerSelecting([url])
        case .raiLookupMore:
            RaiLookup.shared.more()
        case .raiSettings:
            SettingsWindowController.shared.show(pane: "rai")
        case .openNotch:
            openNotch?()
        case let .retargetPR(repo, number, base):
            PRBaseWatch.shared.retarget(repo: repo, number: number, to: base)
        case .installClaudeHook:
            ClaudeHookNudge.install()
            hovering = false
            return
        case .claudeSettings:
            SettingsWindowController.shared.show(pane: "claude")
        }
        hovering = false
        finish()
    }

    /// Notch vừa mở: thẻ đang hiện nhường chỗ (bỏ luôn, không hiện lại).
    func notchExpanded() {
        timer?.invalidate()
        current = nil
    }

    /// Notch vừa thu lại: hiện thẻ đang chờ.
    func notchCollapsed() {
        KeyboardCleaner.shared.repostIfLocked()
        guard current == nil, !queue.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            MainActor.assumeIsolated { self?.next() }
        }
    }

    private func show(_ alert: NotchAlert) {
        var alert = alert
        if alert.broadcastAt != nil { alert.broadcastAt = .now }
        current = alert
        guard apply?(alert) == true else {
            current = nil
            queue.insert(alert, at: 0)
            return
        }
        RaceEngineer.shared.play(alert)
        schedule(alert.duration)
    }

    private func schedule(_ seconds: TimeInterval) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.hovering { self.schedule(1) } else { self.finish() }
            }
        }
        timer?.tolerance = 0.2
    }

    private func finish() {
        timer?.invalidate()
        current = nil
        _ = apply?(nil)
        guard !queue.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            MainActor.assumeIsolated { self?.next() }
        }
    }

    private func next() {
        guard current == nil, !queue.isEmpty else { return }
        queue.removeAll { item in
            if let expiry = item.radioExpiry { return !RaceEngineer.on || expiry <= Date() }
            return item.demo != nil && !Theme.isF1
        }
        if !queue.isEmpty { show(queue.removeFirst()) }
    }
}

// MARK: - Giao diện thẻ

/// Thẻ thông báo vẽ theo từng giao diện. Nằm dưới phần notch thật (camera) để chữ không bị che.
struct AlertCard: View {
    let alert: NotchAlert
    let notchHeight: CGFloat

    var body: some View {
        if let start = alert.broadcastAt, Theme.isF1 {
            content.padding(.top,16).padding(.bottom,5)
                .overlay {
                    RaceBroadcast(start:start,duration:alert.duration,flag:alert.radio?.flag ?? RaceControlFlag.forAlert(alert),
                                  lights:alert.lightsAt,sectors:alert.purple)
                        .padding(.horizontal,22).padding(.top,notchHeight+1).padding(.bottom,4)
                }
        } else { content }
    }

    @ViewBuilder private var content: some View {
        if let scene = alert.demo, Theme.isF1 {
            RaceShowcase(scene: scene, sampleCall: alert.radio, sampleTitle: alert.title)
                .id(alert.id)
                .padding(.horizontal, 27)
                .padding(.top, notchHeight + 2)
                .padding(.bottom, 10)
        } else if let call = alert.radio, RaceEngineer.on {
            let title = alert.pitTyre.map { "PIT  5:00  /  " + $0.rawValue } ?? alert.title
            let meta = [title, alert.highlight, alert.liveEnded && alert.highlight == nil ? alert.subtitle : nil]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "  ")
            HStack(spacing:4) {
                RaceRadioCard(call: call, detail: meta, tyre: alert.pitTyre)
                if let button = alert.button { AlertButton(title:button,tone:alert.tone,ink:ink) }
                else if alert.action != .none { Image(systemName:"chevron.right").font(.caption).foregroundStyle(Racing.silver) }
            }
                .padding(.horizontal, 22).padding(.top, notchHeight).padding(.bottom, 5)
                .id(alert.id)
        } else if alert.kind == .device {
            deviceBody
        } else if alert.kind == .lookup {
            LookupCardBody(notchHeight: notchHeight, ink: ink, titleFont: titleFont, bodyFont: subtitleFont)
        } else {
            standardBody
                .overlay(alignment: .bottom) {
                    if Theme.isF1, RaceControlFlag.forAlert(alert) == .finish {
                        RacingSweep(finish: true).frame(height: 6).padding(.horizontal, 24)
                    }
                }
        }
    }

    /// Thiết bị vừa kết nối: icon trái, "Đã kết nối" + tên ở giữa, vòng pin phải.
    private var deviceBody: some View {
        HStack(spacing: 0) {
            Group {
                if case let .symbol(name) = alert.icon {
                    RacingSymbol(symbol: name, side: 25).font(.system(size: 24, weight: .regular)).foregroundStyle(ink)
                }
            }
            .frame(width: 36, height: 36)
            Spacer(minLength: 8)
            VStack(spacing: 3) {
                Text(alert.subtitle).font(.ui(11.5, weight: .semibold)).foregroundStyle(ink.opacity(0.55))
                Text(alert.title).font(titleFont).foregroundStyle(ink).lineLimit(1)
            }
            Spacer(minLength: 8)
            Group {
                if let level = alert.ring { DeviceBatteryRing(level: level, ink: ink) }
            }
            .frame(width: 36, height: 36)
        }
        .padding(.horizontal, 24)
        .padding(.top, notchHeight + 2)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            if Theme.isVanGogh { VGPanelBackground().overlay(VG.night.opacity(0.55)) }
        }
        .clipped()
    }

    private var standardBody: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                if Theme.isF1, let tyre = alert.pitTyre {
                    if RaceOptions.active.pit { PitService(compound:tyre).frame(width:96,height:48) }
                    else { RacingTyreChange(compound:tyre) }
                } else {
                    AlertIcon(icon: alert.icon, tone: alert.tone,
                              flag: Theme.isF1 ? RaceControlFlag.forAlert(alert) : nil)
                        .frame(width: 40, height: 40)
                }
                VStack(alignment: .leading, spacing: 3) {
                    (Text(Theme.isF1 && alert.liveEnded && alert.tone == .green ? L("Về đích  /  ", "Chequered flag  /  ") + alert.title : alert.title) + Text(alert.highlight.map { " " + $0 } ?? "").foregroundColor(Self.color(alert.tone)))
                        .font(titleFont)
                        .foregroundStyle(ink)
                        .lineLimit(1)
                    if !alert.subtitle.isEmpty {
                        Text(alert.subtitle)
                            .font(subtitleFont)
                            .foregroundStyle(ink.opacity(Theme.isCassette ? 0.75 : 0.62))
                            .lineLimit(alert.progress == nil ? 2 : 1)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let progress = alert.progress {
                        AlertProgressBar(value: progress, color: Self.color(alert.tone), ink: ink)
                            .frame(height: Theme.isPixel ? 6 : 5)
                            .padding(.top, 4)
                    }
                }
                Spacer(minLength: 0)
                if let button = alert.button {
                    AlertButton(title: button, tone: alert.tone, ink: ink)
                } else if alert.action != .none {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(ink.opacity(0.35))
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, notchHeight + 6)
            .padding(.bottom, 10)
            .background(alignment: .bottom) {
                if Theme.isCassette, alert.progress == nil {
                    // Tờ giấy dán: mép dưới hơi lệch như nhãn băng.
                    Rectangle().fill(CassettePalette.marker.opacity(0.85)).frame(height: 3)
                        .padding(.horizontal, 30).offset(y: -4)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Van Gogh: nền tranh nằm sau, không làm giãn bố cục.
        .background {
            if Theme.isVanGogh {
                VGPanelBackground().overlay(VG.night.opacity(0.55))
            }
        }
        .clipped()
    }

    private var ink: Color {
        switch Theme.current {
        case .cassette: return CassettePalette.label
        case .pixel: return PixelPalette.border
        case .vangogh: return VG.cream
        case .standard, .beret, .f1: return .white
        }
    }
    private var titleFont: Font {
        switch Theme.current {
        case .cassette: return .hand(17)
        case .pixel: return .ui(13)
        default: return .ui(14, weight: .bold)
        }
    }
    private var subtitleFont: Font {
        switch Theme.current {
        case .cassette: return .typewriter(11)
        case .pixel: return .ui(10)
        case .vangogh: return .ui(12).italic()
        case .standard, .beret, .f1: return .ui(12)
        }
    }

    static func color(_ tone: NotchAlert.Tone) -> Color {
        switch tone {
        case .red: return Color(red: 1, green: 0.27, blue: 0.27)
        case .green: return Color(red: 0.3, green: 0.85, blue: 0.4)
        case .yellow: return Theme.isVanGogh ? VG.yellow : Color(red: 1, green: 0.78, blue: 0.25)
        case .blue: return Color(red: 0.4, green: 0.7, blue: 1)
        case .neutral: return .white.opacity(0.8)
        }
    }
}

/// Vùng bấm của nút phụ, tính từ mép phải (trong phần đệm).
enum AlertButtonZone { static let width: CGFloat = 150 }

/// Nút phụ trên thẻ. Chỉ để nhìn: NotchController xác định cú bấm theo vị trí chuột (vùng `width` ở mép phải).
private struct AlertButton: View {
    let title: String
    let tone: NotchAlert.Tone
    let ink: Color

    var body: some View {
        let color = AlertCard.color(tone)
        Text(title)
            .font(Theme.isCassette ? .hand(14) : Theme.isPixel ? .ui(10) : .ui(11.5, weight: .bold))
            .foregroundStyle(Theme.isCassette ? CassettePalette.label : Theme.isPixel ? color : .black)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .frame(maxWidth: AlertButtonZone.width - 16)
            .frame(height: 26)
            .background {
                if Theme.isPixel {
                    Rectangle().fill(color.opacity(0.18)).overlay(Rectangle().strokeBorder(color, lineWidth: 2))
                } else if Theme.isCassette {
                    RoundedRectangle(cornerRadius: 4).fill(CassettePalette.marker.opacity(0.85))
                } else {
                    Capsule().fill(color)
                }
            }
            .fixedSize()
    }
}

/// Vòng pin thiết bị: xanh, dưới 20% thì đỏ, số % ở giữa.
private struct DeviceBatteryRing: View {
    let level: Int
    let ink: Color

    var body: some View {
        let color = AlertCard.color(level <= 20 ? .red : .green)
        ZStack {
            Circle().stroke(ink.opacity(0.15), lineWidth: 3)
            Circle().trim(from: 0, to: CGFloat(min(max(level, 0), 100)) / 100)
                .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: Theme.isPixel ? .butt : .round))
                .rotationEffect(.degrees(-90))
            Text("\(level)").font(.ui(11, weight: .bold).monospacedDigit()).foregroundStyle(color)
        }
        .frame(width: 30, height: 30)
    }
}

private struct AlertIcon: View {
    let icon: NotchAlert.Icon
    let tone: NotchAlert.Tone
    let flag: RaceControlFlag?

    var body: some View {
        let color = AlertCard.color(tone)
        ZStack {
            if let flag {
                RoundedRectangle(cornerRadius: 6).fill(flag.color.opacity(0.15))
            } else if Theme.isF1 {
                RoundedRectangle(cornerRadius: 5).fill(Racing.graphite)
                    .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: 3) }
            } else if Theme.isPixel {
                Rectangle().fill(color.opacity(0.18))
                Rectangle().strokeBorder(color.opacity(0.8), lineWidth: 2)
            } else if Theme.isCassette {
                RoundedRectangle(cornerRadius: 4).fill(CassettePalette.shell)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(CassettePalette.shellEdge, lineWidth: 1))
            } else {
                Circle().fill(color.opacity(0.16))
            }
            if let flag {
                RaceControlGlyph(flag: flag, side: 28)
            } else {
                switch icon {
                case let .battery(level):
                    AlertBatteryGlyph(level: level, color: color).frame(width: 26, height: 13)
                case let .symbol(name):
                    RacingSymbol(symbol: name, side: 25)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(color)
                }
            }
        }
    }
}

/// Thanh tiến độ của thẻ push: ô vuông ở Pixel, vạch bút dạ ở Cassette, bo tròn ở các theme còn lại.
private struct AlertProgressBar: View {
    let value: Double
    let color: Color
    let ink: Color

    var body: some View {
        GeometryReader { geo in
            let fill = geo.size.width * CGFloat(min(max(value, 0), 1))
            ZStack(alignment: .leading) {
                if Theme.isF1 {
                    RacingMeter(value: value, count: 36, tint: color)
                } else if Theme.isPixel {
                    Rectangle().fill(ink.opacity(0.15))
                    Rectangle().fill(color).frame(width: (fill / 6).rounded(.down) * 6)
                } else if Theme.isCassette {
                    Rectangle().fill(CassettePalette.label.opacity(0.15))
                    Rectangle().fill(CassettePalette.marker).frame(width: fill)
                } else {
                    Capsule().fill(ink.opacity(0.15))
                    Capsule().fill(color).frame(width: max(fill, geo.size.height))
                }
            }
        }
        .animation(.easeOut(duration: 0.35), value: value)
    }
}

/// Pin vẽ tay: viền mờ, ruột theo mức pin.
struct AlertBatteryGlyph: View {
    let level: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width - 3, h = geo.size.height
            HStack(spacing: 1) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: Theme.isPixel ? 0 : 3).stroke(color.opacity(0.55), lineWidth: 1.4)
                    RoundedRectangle(cornerRadius: Theme.isPixel ? 0 : 1.6).fill(color)
                        .frame(width: max(2, (w - 4) * level), height: h - 4)
                        .padding(.leading, 2)
                }
                .frame(width: w, height: h)
                RoundedRectangle(cornerRadius: 0.6).fill(color.opacity(0.55)).frame(width: 2, height: h * 0.4)
            }
        }
    }
}

// MARK: - Caps Lock (thông báo nhỏ ở 2 cánh)

struct CapsLockWings: View {
    let on: Bool
    let wing: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: on ? "capslock.fill" : "capslock")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(on ? AlertCard.color(.green) : ink.opacity(0.6))
                .frame(width: wing)
            Spacer(minLength: 0)
            Text(on ? "ON" : "OFF")
                .font(Theme.isCassette ? .hand(14) : .ui(12, weight: .bold))
                .foregroundStyle(on ? AlertCard.color(.green) : ink.opacity(0.6))
                .frame(width: wing)
        }
    }

    private var ink: Color {
        Theme.isCassette ? CassettePalette.label : Theme.isVanGogh ? VG.cream : .white
    }
}

/// Đổi bộ gõ: bàn phím bên trái, chữ V (tiếng Việt) hoặc E (tiếng Anh) bên phải.
struct InputSourceWings: View {
    let vietnamese: Bool
    let wing: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            RacingSymbol(symbol: "keyboard", side: 16)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: wing)
            Spacer(minLength: 0)
            Text(vietnamese ? "V" : "E")
                .font(Theme.isCassette ? .hand(16) : .ui(14, weight: .heavy))
                .foregroundStyle(tint)
                .frame(width: wing)
        }
    }

    private var tint: Color { vietnamese ? AlertCard.color(.green) : ink.opacity(0.75) }

    private var ink: Color {
        Theme.isCassette ? CassettePalette.label : Theme.isVanGogh ? VG.cream : .white
    }
}

// MARK: - Chặn click xuyên qua thẻ

/// Lớp trong suốt đúng bằng thẻ đang hiện: notch thu gọn bỏ qua chuột (để không chặn menu bar),
/// nên cú bấm vào thẻ rơi xuống app bên dưới. Lớp này nuốt cú bấm; hành động của thẻ vẫn do
/// NotchController chạy theo vị trí chuột như cũ.
@MainActor
final class AlertClickShield {
    static let shared = AlertClickShield()

    private final class Swallow: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {}
        override func mouseUp(with event: NSEvent) {}
        override func rightMouseDown(with event: NSEvent) {}
    }

    private lazy var panel: NSPanel = {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.isOpaque = false
        p.backgroundColor = NSColor.black.withAlphaComponent(0.001)
        p.hasShadow = false
        p.ignoresMouseEvents = false
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 4)
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.sharingType = .none
        p.contentView = Swallow()
        return p
    }()

    func show(_ rect: NSRect) {
        if panel.frame != rect { panel.setFrame(rect, display: false) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        if panel.isVisible { panel.orderOut(nil) }
    }
}
