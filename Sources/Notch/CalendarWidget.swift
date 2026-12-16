import SwiftUI

/// Màu kiểu app Calendar của macOS: hôm nay đỏ, chọn ngày khác thì vòng xám.
private let calendarRed = Color(red: 1.0, green: 0.27, blue: 0.23)

/// Chữ trên nền tối: trắng (mặc định) hoặc kem (Van Gogh).
private func tone(_ opacity: Double) -> Color { Theme.isVanGogh ? VG.cream.opacity(min(1, opacity + 0.1)) : .white.opacity(opacity) }

struct CalendarWidget: View {
    @ObservedObject var calendar: CalendarStore
    @ObservedObject var media: NowPlaying

    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Lang.locale
        return c
    }

    /// "9/10 ÂL", "Mùng 1/10", "Rằm tháng 10"; Tết còn ≤ 60 ngày thì thêm "· còn 12 ngày Tết".
    static func lunarLabel(_ day: Date) -> String {
        let l = LunarDate(solar: day)
        let month = "\(l.month)" + (l.leap ? " nhuận" : "")
        var text = l.day == 1 ? "Mùng 1/\(month)" : l.day == 15 ? "Rằm tháng \(month)" : "\(l.day)/\(month) ÂL"
        let tet = LunarDate.daysUntilTet(from: day)
        if tet == 0 { text = "Mùng 1 Tết" } else if tet <= 60 { text += " · còn \(tet) ngày Tết" }
        return text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.isF1 ? 5 : 6) {
            HStack(spacing: 4) {
                if Theme.isF1 {
                    PitIcon(kind: .flag, side: 17)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(calendar.monthTitle)
                        .font(.ui(12, weight: .bold))
                        .foregroundStyle(tone(0.85))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    // Âm lịch: dòng nhỏ dưới tên tháng, không giành chỗ với tên tháng và nút điều hướng.
                    if Lang.isVietnamese {
                        Text(Self.lunarLabel(calendar.selectedDay))
                            .font(.ui(9.5, weight: .medium))
                            .foregroundStyle(tone(0.45))
                            .lineLimit(1)
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                if calendar.weekOffset != 0 || (Theme.isF1 && !calendar.isTodaySelected) {
                    Button { calendar.resetToToday() } label: {
                        if Theme.isF1 {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Racing.accent)
                                .frame(width: 20, height: 18)
                                .contentShape(Rectangle())
                        } else {
                            Text(L("Hôm nay", "Today"))
                                .font(.ui(10.5, weight: .semibold))
                                .foregroundStyle(tone(0.85))
                                .lineLimit(1)
                                .fixedSize()
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(.white.opacity(0.12)))
                                .contentShape(Capsule())
                        }
                    }
                    .buttonStyle(.plain)
                    .help(L("Về hôm nay", "Back to today"))
                    .transition(.opacity)
                }
                NavButton(symbol: "chevron.left") { flip(-1) }
                NavButton(symbol: "chevron.right") { flip(1) }
            }
            .padding(.leading, 4)

            WeekPager(calendar: calendar, cal: cal)
                // Kéo chuột ngang trên dải ngày cũng lật tuần (minimumDistance để click ngày vẫn ăn).
                .simultaneousGesture(DragGesture(minimumDistance: 20).onEnded { value in
                    if value.translation.width < -30 { flip(1) }
                    if value.translation.width > 30 { flip(-1) }
                })

            switch calendar.access {
            case .granted:
                if Theme.isF1, calendar.isTodaySelected, let event = calendar.meetingRadio, let meeting = event.meeting {
                    RacingMeetingRadioCard(event: event, meeting: meeting, media: media)
                } else if Theme.isF1 {
                    RacingAgenda(items: calendar.selectedEvents, isToday: calendar.isTodaySelected,
                                 openCalendar: calendar.openCalendarApp)
                } else {
                    events
                }
            case .notDetermined:
                prompt(L("Cho phép đọc lịch", "Allow calendar access"), action: calendar.requestAccess)
            case .denied:
                prompt(L("Mở Cài đặt để cấp quyền lịch", "Open Settings to allow calendar access"), action: calendar.openPrivacySettings)
            }
        }
        .padding(.horizontal, Theme.isF1 ? 3 : 14)
        .padding(.top, Theme.isF1 ? 4 : 0)
        .padding(.bottom, Theme.isF1 ? 4 : 12)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func flip(_ dir: Int) {
        let calendar = calendar
        WeekDrag.shared.page(dir) { calendar.shiftWeek(dir) }
    }

    @ViewBuilder
    private var events: some View {
        let items = calendar.selectedEvents
        if items.isEmpty {
            Text(calendar.isTodaySelected ? L("Hôm nay không còn sự kiện", "No more events today") : L("Không có sự kiện", "No events"))
                .font(.ui(11))
                .foregroundStyle(tone(0.45))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 4)
        } else {
            // Cuộn dọc trong phần còn lại: nhiều sự kiện không đẩy tiêu đề tháng ra ngoài.
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(items) { item in
                        EventRow(item: item, isToday: calendar.isTodaySelected)
                    }
                }
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { calendar.openCalendarApp() }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func prompt(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                RacingSymbol(symbol: "calendar.badge.plus", side: 14)
            }
                .font(.ui(11, weight: .semibold))
                .foregroundStyle(tone(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }
}

private struct NavButton: View {
    let symbol: String
    let action: () -> Void
    private var hover = State(initialValue: false)

    init(symbol: String, action: @escaping () -> Void) {
        self.symbol = symbol
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.ui(10, weight: .semibold))
                .foregroundStyle(Theme.isVanGogh ? VG.cream.opacity(hover.wrappedValue ? 1 : 0.8) : .white.opacity(hover.wrappedValue ? 0.95 : 0.55))
                .frame(width: 20, height: 18)
                .background(RoundedRectangle(cornerRadius: 5).fill(.white.opacity(hover.wrappedValue ? 0.12 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.wrappedValue = $0 }
    }
}

/// Ba tuần cạnh nhau (trước, hiện tại, sau) trượt theo ngón tay; chỉ view này theo dõi vị trí kéo.
private struct WeekPager: View {
    @ObservedObject var calendar: CalendarStore
    let cal: Calendar
    @ObservedObject var drag = WeekDrag.shared

    var body: some View {
        ZStack {
            WeekStrip(calendar: calendar, cal: cal, days: calendar.days(week: calendar.weekOffset))
                .background(GeometryReader { g in
                    Color.clear
                        .onAppear { drag.width = g.size.width }
                        .onChange(of: g.size.width) { _, w in drag.width = w }
                })
                .overlay {
                    WeekStrip(calendar: calendar, cal: cal, days: calendar.days(week: calendar.weekOffset - 1))
                        .offset(x: -drag.width).allowsHitTesting(false)
                }
                .overlay {
                    WeekStrip(calendar: calendar, cal: cal, days: calendar.days(week: calendar.weekOffset + 1))
                        .offset(x: drag.width).allowsHitTesting(false)
                }
                .offset(x: drag.offset)
        }
        .clipped()
    }
}

private struct WeekStrip: View {
    @ObservedObject var calendar: CalendarStore
    let cal: Calendar
    let days: [Date]

    var body: some View {
        let today = cal.startOfDay(for: Date())
        if Theme.isF1 {
            RacingWeekCourse(calendar: calendar, cal: cal, days: days)
        } else {
            HStack(spacing: 2) {
                ForEach(days, id: \.self) { day in
                    DayCell(
                        weekday: cal.veryShortWeekdaySymbols[cal.component(.weekday, from: day) - 1],
                        number: cal.component(.day, from: day),
                        isWeekend: cal.isDateInWeekend(day),
                        isToday: day == today,
                        isSelected: day == calendar.selectedDay,
                        isBusy: calendar.busyDays.contains(day),
                        load: calendar.dayLoad[day] ?? 0
                    ) {
                        calendar.selectedDay = day
                    }
                }
            }
            .animation(.easeOut(duration: 0.15), value: calendar.selectedDay)
        }
    }
}

private struct RacingWeekCourse: View {
    @ObservedObject var calendar: CalendarStore
    let cal: Calendar
    let days: [Date]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                let selected = day == calendar.selectedDay
                let busy = calendar.busyDays.contains(day)
                Button { calendar.selectedDay = day } label: {
                    VStack(spacing: 2) {
                        let today = cal.isDateInToday(day)
                        let weekday = cal.veryShortWeekdaySymbols[cal.component(.weekday, from: day) - 1]
                        Text(weekday)
                            .font(.system(size: 8, weight: .semibold, design: .monospaced))
                            .foregroundStyle(selected ? Racing.accent : Racing.silver.opacity(0.7))
                        Text(String(cal.component(.day, from: day)))
                            .font(.system(size: 13, weight: .heavy).italic().monospacedDigit())
                            .foregroundStyle(today ? Racing.ink : selected ? Racing.accent : Racing.primary.opacity(0.85))
                            .frame(width: 24, height: 19)
                            .background(PitPlate(rake: 3).fill(today ? Racing.accent : .clear))
                        Circle()
                            .fill(selected || busy ? Racing.accent : Racing.graphite)
                            .overlay(Circle().strokeBorder(selected || busy ? Racing.accent : Racing.silver.opacity(0.55)))
                            .frame(width: 6, height: 6)
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(day.formatted(.dateTime.weekday(.wide).day().month().locale(Lang.locale)))
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month().locale(Lang.locale)))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .background(alignment: .bottom) {
            Canvas { context, size in
                guard days.count > 1 else { return }
                let pitch = size.width / CGFloat(days.count)
                let trace = Path { path in
                    path.move(to: CGPoint(x: pitch / 2, y: 5))
                    for index in 1..<days.count {
                        let x = (CGFloat(index) + 0.5) * pitch
                        path.addQuadCurve(to: CGPoint(x: x, y: 5),
                                          control: CGPoint(x: x - pitch / 2, y: index.isMultiple(of: 2) ? 1 : 9))
                    }
                }
                context.stroke(trace, with: .color(Racing.silver.opacity(0.35)),
                               style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
            }
            .frame(height: 8)
            .allowsHitTesting(false)
        }
    }
}

struct RacingAgenda: View {
    let items: [CalendarStore.Item]
    let isToday: Bool
    let openCalendar: () -> Void

    var body: some View {
        if items.isEmpty {
            Button(action: openCalendar) {
                HStack(spacing: 7) {
                    Image(systemName: "calendar").font(.system(size: 11, weight: .semibold))
                    Text(isToday ? L("Hôm nay không còn lịch", "No more events today") : L("Không có lịch", "No events"))
                        .font(.ui(10, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 2)
                    Image(systemName: "arrow.up.right").font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(Racing.silver.opacity(0.85))
                .padding(.horizontal, 8)
                .frame(height: 29)
                .background(Racing.graphite.opacity(0.65), in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("Mở Lịch", "Open Calendar"))
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 3) {
                    ForEach(items) { item in
                        HStack(spacing: 3) {
                            event(item)
                            if let meeting = item.meeting {
                                JoinButton(meeting: meeting, prominent: false)
                            }
                        }
                        .padding(.trailing, 3)
                        .background(Racing.graphite.opacity(0.88), in: RoundedRectangle(cornerRadius: 5))
                    }
                }
            }
        }
    }

    private func event(_ item: CalendarStore.Item) -> some View {
        let now = Date()
        let live = isToday && !item.allDay && item.start <= now && item.end > now
        let label = item.allDay ? L("CẢ NGÀY", "ALL DAY") : live ? L("ĐANG DIỄN", "NOW") : item.startClock
        return Button(action: openCalendar) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: item.allDay || live ? 8 : 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Racing.accent)
                    .frame(width: 47, height: 32)
                    .background(.black.opacity(0.45))
                Capsule().fill(item.color).frame(width: 2, height: 14)
                Text(item.title).font(.ui(11, weight: .bold)).foregroundStyle(.white)
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.title + " · " + item.timeText(isToday: isToday))
        .accessibilityLabel(item.title + " · " + item.timeText(isToday: isToday))
    }
}

private struct DayCell: View {
    let weekday: String
    let number: Int
    let isWeekend: Bool
    let isToday: Bool
    let isSelected: Bool
    let isBusy: Bool
    var load = 0
    let select: () -> Void
    private var hover = State(initialValue: false)

    init(weekday: String, number: Int, isWeekend: Bool, isToday: Bool,
         isSelected: Bool, isBusy: Bool, load: Int = 0, select: @escaping () -> Void) {
        self.weekday = weekday
        self.number = number
        self.isWeekend = isWeekend
        self.isToday = isToday
        self.isSelected = isSelected
        self.isBusy = isBusy
        self.load = load
        self.select = select
    }

    var body: some View {
        Button(action: select) {
            VStack(spacing: 3) {
                Text(weekday)
                    .font(.ui(9, weight: .medium))
                    .foregroundStyle(Theme.isVanGogh ? VG.muted.opacity(isWeekend ? 0.6 : 0.95) : .white.opacity(isWeekend ? 0.3 : 0.45))
                Text("\(number)")
                    .font(.ui(13, weight: isToday || isSelected ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(numberColor)
                    .frame(width: 22, height: 22)
                    .background(Theme.isPixel
                    ? AnyView(Rectangle().fill(isToday ? Color(red: 1, green: 0.3, blue: 0.3) : (isSelected ? PixelPalette.pink : Color(red: 0.1, green: 0.09, blue: 0.2)))
                        .overlay(Rectangle().strokeBorder(isToday || isSelected ? PixelPalette.border : PixelPalette.dim, lineWidth: 2)))
                    : Theme.isVanGogh ? AnyView(vgMark)
                    : AnyView(RoundedRectangle(cornerRadius: 11).fill(circleFill)))
                    // Pixel: các ô ngày nối bằng đường chấm như bản đồ chọn màn; hôm nay cắm cờ nhấp nháy.
                    .background { if Theme.isPixel { PixelMapPath().frame(width: 60) } }
                    .overlay(alignment: .topTrailing) { if Theme.isPixel && isToday { PixelTodayFlag().offset(x: 7, y: -8) } }
                if Theme.isPixel {
                    PixelMonsters(load: load)
                } else if Theme.isVanGogh {
                    // Ngày có sự kiện: hoa hướng dương, càng nhiều sự kiện hoa càng to.
                    let side = load == 0 ? 0 : load == 1 ? 11 : load == 2 ? 14 : 17
                    Group {
                        if side > 0 { Image(nsImage: VGArt.sunflower(side)) } else { Color.clear }
                    }
                    .frame(width: 17, height: 13)
                } else {
                Circle()
                    .fill(.white.opacity(isBusy ? 0.55 : 0))
                    .frame(width: 3, height: 3)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(hover.wrappedValue && !isSelected ? 0.07 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Bấm chọn ngày thì macOS vẽ vòng focus theo khung nút, lệch so với vòng tròn ngày.
        .focusEffectDisabled()
        .onHover { hover.wrappedValue = $0 }
    }

    @ViewBuilder private var vgMark: some View {
        if isToday {
            VGSwirlHalo().frame(width: 28, height: 28)
        } else if isSelected {
            Circle().stroke(VG.yellow, lineWidth: 1.6)
        }
    }

    private var numberColor: Color {
        if Theme.isPixel { return isToday || isSelected ? .white : .white.opacity(0.85) }
        if Theme.isVanGogh { return isToday ? VG.ink : VG.cream.opacity(isWeekend && !isSelected ? 0.65 : 1) }
        if isSelected { return .white }
        if isToday { return calendarRed }
        return .white.opacity(isWeekend ? 0.5 : 0.8)
    }

    private var circleFill: Color {
        guard isSelected else { return .clear }
        return isToday ? calendarRed : .white.opacity(0.22)
    }
}

struct JoinButton: View {
    let meeting: CalendarStore.Meeting
    let prominent: Bool

    private let blue = Color(red: 0.04, green: 0.52, blue: 1.0)

    var body: some View {
        Button { NSWorkspace.shared.open(meeting.url) } label: {
            HStack(spacing: 3) {
                if Theme.isBeret { BeretIcon(symbol: "camera.fill", size: 13) }
                else { RacingSymbol(symbol: "video.fill", side: 14) }
                Text(meeting.provider)
            }
            .font(.ui(10, weight: .semibold))
            .foregroundStyle(Theme.isBeret ? Beret.cream : Theme.isVanGogh ? VG.ink : prominent ? .white : blue)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Theme.isBeret ? AnyView(Capsule().fill(Beret.sage.opacity(0.13)))
                        : Theme.isVanGogh ? AnyView(Capsule().fill(VG.yellow).overlay(Capsule().stroke(VG.ink, lineWidth: 1.2)))
                        : AnyView(ThemedBackground(fill: prominent ? blue : blue.opacity(0.18))))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(meeting.url.absoluteString)
        .roostContextMenu {
            [.item(L("Mở cuộc họp", "Join meeting"), symbol: "video") { NSWorkspace.shared.open(meeting.url) },
             .item(L("Sao chép link", "Copy link"), symbol: "link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(meeting.url.absoluteString, forType: .string)
            }]
        }
    }
}

private struct EventRow: View {
    let item: CalendarStore.Item
    let isToday: Bool

    var body: some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 1.5).fill(item.color).frame(width: 3, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.ui(12, weight: .bold))
                    .foregroundStyle(tone(0.9))
                    .lineLimit(1)
                Text(item.timeText(isToday: isToday))
                    .font(.ui(11).monospacedDigit())
                    .foregroundStyle(tone(0.5))
            }
            Spacer(minLength: 4)
            if let meeting = item.meeting {
                JoinButton(meeting: meeting, prominent: true)
            }
        }
        .padding(.leading, 4)
    }

    /// Sắp bắt đầu trong 10 phút hoặc đang diễn ra.
    private var isSoon: Bool {
        let now = Date()
        return !item.allDay && item.start.addingTimeInterval(-600) <= now && item.end > now
    }

}

extension CalendarStore.Item {
    private static let clockFormat: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    var startClock: String { Self.clockFormat.string(from: start) }

    func timeText(isToday: Bool) -> String {
        if allDay { return L("Cả ngày", "All day") }
        let endClock = Self.clockFormat.string(from: end)
        if isToday, start <= Date() { return L("Đang diễn ra · đến \(endClock)", "Now · until \(endClock)") }
        return "\(startClock) – \(endClock)"
    }
}
