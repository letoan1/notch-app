import AppKit
import SwiftUI

enum Beret {
    static let surface = Color.black
    static let cream = Color(red: 1, green: 0.96, blue: 0.86)
    static let accent = Color(red: 0.53, green: 0.75, blue: 0.93)
    static let blue = Color(red: 0.16, green: 0.33, blue: 0.54)
    static let sage = Color(red: 0.75, green: 0.82, blue: 0.69)
    private static let stamps = [
        "boots", "leaf", "teapot", "hedgehog", "acorn", "mug", "bun", "mushroom",
        "boat", "lantern", "books", "fox", "kite", "apple", "scarf", "moon",
        "cat", "watering-can", "house", "berries"
    ]

    static func stamp(for date: Date, today: Date, calendar: Calendar) -> String? {
        guard date <= today else { return nil }
        let day = calendar.component(.day, from: date)
        return stamps[(day - 1) % stamps.count]
    }
    static let images: [String: NSImage] = Dictionary(uniqueKeysWithValues: (["mascot"] + stamps).compactMap { name in
        guard let url = Bundle.main.url(forResource: "beret-" + name, withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        return (name, image)
    })

    static func font(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        return .custom("PatrickHandSC-Regular", fixedSize: size * 1.12).weight(weight)
    }

    @ViewBuilder static func art(_ name: String) -> some View {
        if let image = images[name] {
            Image(nsImage: image).resizable().interpolation(.high).scaledToFit().accessibilityHidden(true)
        }
    }
}

struct BeretPlayer: View {
    @ObservedObject var media: NowPlaying

    var body: some View {
        HStack(spacing: 16) {
            Group {
                if media.track != nil, let artwork = media.artwork {
                    Artwork(image: artwork, corner: 16)
                } else {
                    RoundedRectangle(cornerRadius: 16).fill(Beret.cream.opacity(0.10))
                        .overlay(BeretIcon(symbol: "music.note", size: 32))
                }
            }
            .frame(width: 104, height: 104)
            .contentShape(Rectangle())
            .onTapGesture { if media.track != nil { media.openPlayer() } }
            .overlay(alignment: .bottomTrailing) {
                if let track = media.track {
                    SourceBadges(media: media, bundleID: track.bundleID).offset(x: 7, y: 7)
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .top, spacing: 4) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(media.track?.title ?? L("Chưa phát nhạc", "Nothing playing"))
                            .font(Beret.font(18)).lineLimit(1).truncationMode(.tail)
                            .help(media.track?.title ?? L("Chưa phát nhạc", "Nothing playing"))
                        if let track = media.track {
                            Text(track.artist).font(Beret.font(13)).lineLimit(1)
                                .foregroundStyle(Beret.cream.opacity(0.75))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { if media.track != nil { media.openPlayer() } }

                    if media.track != nil {
                        SleepTimerButton()
                    }
                }

                if let track = media.track {
                    if track.duration > 0 {
                        ProgressRow(track: track, accent: Beret.accent, seek: media.seek, beretStyle: true)
                    } else {
                        Text(L("Trực tiếp", "Live")).font(Beret.font(11)).foregroundStyle(Beret.accent)
                    }
                    HStack(spacing: 7) {
                        if let modes = media.modes {
                            ModeButton(kind: .shuffle, modes: modes, compact: true, action: media.toggleShuffle)
                        }
                        key("backward.fill", L("Bài trước", "Previous"), action: media.previous)
                        key(track.isPlaying ? "pause.fill" : "play.fill", L("Phát / Tạm dừng", "Play / Pause"), action: media.playPause)
                        key("forward.fill", L("Bài sau", "Next"), action: media.next)
                        if let modes = media.modes {
                            ModeButton(kind: .repeatMode, modes: modes, compact: true, action: media.cycleRepeat)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .foregroundStyle(Beret.cream)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { media.refreshModes(force: true) }
    }

    private func key(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            BeretIcon(symbol: symbol, size: 19)
                .frame(width: 25, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label).help(label)
    }
}

struct BeretCalendar: View {
    @ObservedObject var calendar: CalendarStore
    private var agenda = State(initialValue: false)
    private var hoveredDate = State<Date?>(initialValue: nil)

    init(calendar: CalendarStore) { self.calendar = calendar }
    private let cal = Calendar(identifier: .gregorian)

    var body: some View {
        if agenda.wrappedValue {
            dayDetail
        } else if let month = cal.dateInterval(of: .month, for: calendar.selectedDay),
                  let days = cal.range(of: .day, in: .month, for: month.start) {
            let leading = (cal.component(.weekday, from: month.start) + 5) % 7
            let today = cal.startOfDay(for: Date())
            let weekdays = Lang.isVietnamese ? ["T2","T3","T4","T5","T6","T7","CN"] : ["M","T","W","T","F","S","S"]
            VStack(spacing: 1) {
                HStack {
                    arrow("chevron.left", by: -1)
                    Button { agenda.wrappedValue = true } label: {
                        Text(calendar.monthTitle).font(Beret.font(14)).lineLimit(1)
                    }
                    .buttonStyle(.plain).help(L("Xem sự kiện", "Show events"))
                    arrow("chevron.right", by: 1)
                }
                Grid(horizontalSpacing: 1, verticalSpacing: 0) {
                    GridRow {
                        ForEach(0..<7) { index in
                            Text(weekdays[index]).font(Beret.font(9)).frame(maxWidth: .infinity)
                        }
                    }
                    ForEach(0..<((leading + days.count + 6) / 7), id: \.self) { row in
                        GridRow {
                            ForEach(0..<7) { col in
                                let day = row * 7 + col - leading + 1
                                if days.contains(day), let date = cal.date(byAdding: .day, value: day - 1, to: month.start) {
                                    dayButton(day, date, today: today)
                                } else {
                                    Color.clear.frame(height: 15).accessibilityHidden(true)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .foregroundStyle(Beret.cream)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var dayDetail: some View {
        let date = calendar.selectedDay
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 3) {
                Button { agenda.wrappedValue = false } label: {
                    HStack(spacing: 4) {
                        BeretIcon(symbol: "calendar", size: 14)
                        Text(date.formatted(.dateTime.month(.wide).year().locale(Lang.locale)))
                            .font(Beret.font(11))
                    }
                }
                .help(L("Về lịch tháng", "Back to month"))
                Spacer(minLength: 2)
                if !calendar.isTodaySelected {
                    Button(L("Hôm nay", "Today"), action: calendar.resetToToday)
                        .font(Beret.font(10))
                }
                arrow("chevron.left", by: -1)
                arrow("chevron.right", by: 1)
            }
            .foregroundStyle(Beret.accent)
            HStack(spacing: 7) {
                Group {
                    if let stamp = Beret.stamp(for: date, today: cal.startOfDay(for: Date()), calendar: cal) {
                        Beret.art(stamp)
                    } else {
                        BeretIcon(symbol: "calendar", size: 19)
                    }
                }
                .frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(Lang.locale)))
                        .font(Beret.font(16))
                    if Lang.isVietnamese {
                        Text(CalendarWidget.lunarLabel(date)).font(Beret.font(9))
                            .foregroundStyle(Beret.sage)
                    }
                }
            }
            Rectangle().fill(Beret.sage.opacity(0.25)).frame(height: 1)
            switch calendar.access {
            case .granted:
                let items = calendar.selectedEvents
                if items.isEmpty {
                    Text(calendar.isTodaySelected ? L("Hôm nay không còn sự kiện", "No more events today")
                         : L("Không có sự kiện", "No events"))
                        .font(Beret.font(12)).foregroundStyle(Beret.cream.opacity(0.72))
                } else if items.count == 1, let item = items.first {
                    BeretEventRow(item: item, isToday: calendar.isTodaySelected,
                                  openCalendar: calendar.openCalendarApp)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(items) { item in
                                BeretEventRow(item: item, isToday: calendar.isTodaySelected,
                                              openCalendar: calendar.openCalendarApp)
                            }
                        }
                    }
                    .id(date)
                }
            case .notDetermined:
                Button(L("Cho phép đọc lịch", "Allow calendar access"), action: calendar.requestAccess)
                    .font(Beret.font(12)).foregroundStyle(Beret.accent)
            case .denied:
                Button(L("Mở cài đặt quyền lịch", "Open calendar permissions"), action: calendar.openPrivacySettings)
                    .font(Beret.font(12)).foregroundStyle(Beret.accent)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Beret.cream)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func arrow(_ symbol: String, by delta: Int) -> some View {
        Button {
            if let target = cal.date(byAdding: agenda.wrappedValue ? .day : .month, value: delta, to: calendar.selectedDay) {
                calendar.selectDate(target)
            }
        } label: {
            BeretIcon(symbol: symbol, size: 11).frame(width: 22, height: 18)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(agenda.wrappedValue
            ? (delta < 0 ? L("Ngày trước", "Previous day") : L("Ngày sau", "Next day"))
            : (delta < 0 ? L("Tháng trước", "Previous month") : L("Tháng sau", "Next month")))
    }

    private func dayButton(_ day: Int, _ date: Date, today: Date) -> some View {
        let label = date.formatted(.dateTime.weekday(.wide).day().month().year().locale(Lang.locale))
        return Button {
            calendar.selectDate(date)
            agenda.wrappedValue = true
        } label: {
            ZStack {
                if hoveredDate.wrappedValue == date {
                    Text(String(day)).font(Beret.font(11)).foregroundStyle(Beret.accent)
                } else if let stamp = Beret.stamp(for: date, today: today, calendar: cal) {
                    Beret.art(stamp).frame(width: 19, height: 15)
                } else {
                    Circle().fill(Beret.sage).frame(width: 4.5, height: 4.5)
                }
                if date == today {
                    Circle().strokeBorder(Beret.accent, lineWidth: 1).frame(width: 15, height: 15)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 16).contentShape(Rectangle())
        }
        .onHover { inside in
            if inside { hoveredDate.wrappedValue = date }
            else if hoveredDate.wrappedValue == date { hoveredDate.wrappedValue = nil }
        }
        .buttonStyle(.plain).accessibilityLabel(label).help(label)
    }
}

struct BeretEventRow: View {
    let item: CalendarStore.Item
    let isToday: Bool
    let openCalendar: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Button(action: openCalendar) {
                Text(item.title).font(Beret.font(13)).foregroundStyle(Beret.cream)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .help(item.title)
            HStack(spacing: 4) {
                Circle().fill(item.color).frame(width: 5, height: 5)
                Text(item.timeText(isToday: isToday)).font(Beret.font(10))
                    .foregroundStyle(Beret.sage)
                Spacer(minLength: 2)
                if let meeting = item.meeting { JoinButton(meeting: meeting, prominent: false) }
            }
        }
    }
}
