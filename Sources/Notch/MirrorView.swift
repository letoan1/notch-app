import SwiftUI

/// Tab gương: soi webcam + cuộc họp sắp tới + đèn viền màn hình (rọi sáng mặt khi gọi video).
struct MirrorView: View {
    @ObservedObject var camera: CameraMirror
    @ObservedObject var calendar: CalendarStore
    @ObservedObject var edge = EdgeLight.shared

    var body: some View {
        HStack(spacing: 16) {
            preview
                .frame(width: 300)
                .overlay(alignment: .topLeading) {
                    if Theme.isF1 {
                        let driver = Racing.driver
                        let code = driver.name.split(separator: " ").last?.prefix(3).uppercased() ?? ""
                        HStack {
                            RacingLabel(text: "Onboard  /  \(driver.id) \(code)")
                                .padding(5).background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 3))
                            Spacer()
                            if camera.frameState == .live && camera.framed {
                                RacingLabel(text: L("Sẵn sàng", "Ready"), color: .green)
                                    .padding(5).background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 3))
                            }
                        }.padding(9).allowsHitTesting(false)
                    }
                }
            VStack(alignment: .leading, spacing: 8) {
                if Theme.isF1 {
                    HStack {
                        RacingLabel(text: Racing.driver.team)
                        Spacer()
                        if let event = calendar.meetingRadio {
                            RacingMeetingCountdown(start: event.start, compact: true)
                        }
                    }
                } else {
                    Text(L("Sẵn sàng họp?", "Ready for the call?"))
                        .font(.ui(15, weight: .bold))
                        .foregroundStyle(.white)
                }
                meeting
                Spacer(minLength: 0)
                MirrorButton(title: camera.mirrored ? L("Lật: gương", "Flip: mirror") : L("Lật: thật", "Flip: true view"),
                             symbol: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                             active: false) {
                    camera.mirrored.toggle()
                }
                .help(camera.mirrored ? L("Đang soi kiểu gương (như Photo Booth)", "Mirrored, like Photo Booth") : L("Đang hiện như người khác nhìn thấy", "As others see you"))
                MirrorButton(title: edge.level.title,
                             symbol: edge.isOn ? "lightbulb.fill" : "lightbulb",
                             active: edge.isOn) {
                    edge.cycle()
                }
                .overlay(alignment: .trailing) {
                    if Theme.isF1 {
                        RacingMeter(value: Double(edge.level.rawValue) / 3, count: 9, tint: edge.isOn ? Racing.ink : Racing.silver)
                            .frame(width: 46, height: 6).padding(.trailing, 12).allowsHitTesting(false)
                    }
                }
                .help(L("Viền sáng quanh màn hình để rọi mặt khi gọi video · bấm để đổi mức / tắt", "A glowing screen border that lights your face on calls · click to change level / turn off"))
            }
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .onAppear { camera.start() }
        .onDisappear { camera.stop() }
    }

    @ViewBuilder
    private var preview: some View {
        switch camera.access {
        case .granted:
            CameraPreview(session: camera.session, cornerRadius: 18, mirrored: camera.mirrored)
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.15), lineWidth: 1))
                .overlay { MirrorGuideOverlay(hint: camera.guide) }
        case .notDetermined:
            placeholder(icon: "camera.fill", text: L("Bật camera để soi gương", "Turn on the camera"), action: camera.requestAccess)
        case .denied:
            placeholder(icon: "camera.badge.ellipsis", text: L("Mở Cài đặt để cấp quyền camera", "Open Settings to allow camera access"),
                        action: camera.openPrivacySettings)
        }
    }

    private func placeholder(icon: String, text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 18)
                .fill(.white.opacity(0.07))
                .overlay(
                    VStack(spacing: 8) {
                        RacingSymbol(symbol: icon, side: 30).font(.ui(24))
                        Text(text).font(.ui(12, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(0.8))
                )
                .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var meeting: some View {
        if let next = Theme.isF1 ? calendar.meetingRadio ?? calendar.nextEvent : calendar.nextEvent {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5).fill(next.color).frame(width: 3, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(next.title)
                        .font(.ui(12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                    Text(Self.timeText(next))
                        .font(.ui(11).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                if let link = next.meeting {
                    Spacer(minLength: 4)
                    JoinButton(meeting: link, prominent: true)
                }
            }
        } else {
            Text(calendar.access == .granted ? L("Hôm nay không còn cuộc họp nào", "No more meetings today") : L("Soi lại trước khi lên hình", "Check yourself before going on camera"))
                .font(.ui(12))
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private static func timeText(_ item: CalendarStore.Item) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        let minutes = Int(item.start.timeIntervalSinceNow / 60)
        if minutes <= 0 { return L("Đang diễn ra · đến \(f.string(from: item.end))", "Now · until \(f.string(from: item.end))") }
        if minutes < 60 { return L("Sau \(minutes) phút · \(f.string(from: item.start))", "In \(minutes) min · \(f.string(from: item.start))") }
        return "\(f.string(from: item.start)) – \(f.string(from: item.end))"
    }
}

private struct MirrorButton: View {
    let title: String
    let symbol: String
    let active: Bool
    let action: () -> Void

    private let warm = Color(red: 1.0, green: 0.86, blue: 0.55)

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                RacingSymbol(symbol: symbol, side: 15)
            }
                .font(.ui(12, weight: .semibold))
                .foregroundStyle(active ? Color(white: 0.12) : .white.opacity(0.9))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ThemedBackground(fill: active ? warm : .white.opacity(0.12)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Gợi ý trên khung gương: oval căn mặt khi lệch / gần / xa, nút bật đèn viền khi mặt tối.
struct MirrorGuideOverlay: View {
    let hint: FaceGuide.Hint?
    var bottomInset: CGFloat = 8
    @ObservedObject var edge = EdgeLight.shared

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                if let hint, hint != .dark, hint != .noFace {
                    // Vị trí mặt lý tưởng: giữa ngang, hơi cao hơn tâm.
                    Ellipse()
                        .stroke(Color.white.opacity(0.55), style: StrokeStyle(lineWidth: Theme.isPixel ? 2 : 1.4, dash: [5, 4]))
                        .frame(width: geo.size.height * 0.5, height: geo.size.height * 0.66)
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.45)
                        .transition(.opacity)
                }
                if let hint {
                    chip(hint)
                        .padding(.bottom, bottomInset)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .animation(.easeOut(duration: 0.25), value: hint)
    }

    @ViewBuilder private func chip(_ hint: FaceGuide.Hint) -> some View {
        let cassette = Theme.isCassette, pixel = Theme.isPixel
        HStack(spacing: 6) {
            Image(systemName: Self.symbol(hint)).font(.system(size: 10, weight: .bold))
            Text(Self.text(hint)).lineLimit(1)
            if hint == .dark, edge.level != .strong {
                Button {
                    edge.set(edge.isOn ? .strong : .medium)
                } label: {
                    Text(edge.isOn ? L("Đèn mạnh hơn", "Brighter") : L("Bật đèn viền", "Edge light"))
                        .foregroundStyle(cassette ? CassettePalette.ink : Color(white: 0.12))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(ThemedBackground(fill: Color(red: 1.0, green: 0.86, blue: 0.55)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .font(cassette ? .typewriter(11, bold: true) : .ui(11, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 9).padding(.vertical, 4)
        .background {
            if pixel {
                Rectangle().fill(Color.black.opacity(0.7)).overlay(Rectangle().strokeBorder(PixelPalette.border, lineWidth: 2))
            } else if cassette {
                RoundedRectangle(cornerRadius: 3).fill(Color.black.opacity(0.55))
            } else {
                Capsule().fill(.black.opacity(0.55))
            }
        }
    }

    private static func symbol(_ hint: FaceGuide.Hint) -> String {
        switch hint {
        case .moveLeft: return "arrow.left"
        case .moveRight: return "arrow.right"
        case .tooHigh: return "arrow.down"
        case .tooLow: return "arrow.up"
        case .tooClose: return "arrow.down.right.and.arrow.up.left"
        case .tooFar: return "arrow.up.left.and.arrow.down.right"
        case .noFace: return "person.crop.circle.badge.questionmark"
        case .dark: return "sun.min"
        }
    }

    private static func text(_ hint: FaceGuide.Hint) -> String {
        switch hint {
        case .moveLeft: return L("Dịch sang trái một chút", "Move a little to your left")
        case .moveRight: return L("Dịch sang phải một chút", "Move a little to your right")
        case .tooHigh: return L("Mặt hơi cao trong khung", "Face sits high in the frame")
        case .tooLow: return L("Nâng camera ngang tầm mắt", "Raise the camera to eye level")
        case .tooClose: return L("Lùi ra xa một chút", "Move back a little")
        case .tooFar: return L("Ngồi gần lại", "Move closer")
        case .noFace: return L("Chưa thấy mặt bạn", "Can't see your face")
        case .dark: return L("Mặt hơi tối", "Your face is dark")
        }
    }
}
