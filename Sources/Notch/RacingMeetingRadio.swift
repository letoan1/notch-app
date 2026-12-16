import SwiftUI

enum MeetingRadioWindow {
    static let leadTime: TimeInterval = 600
    private static let joinGrace: TimeInterval = 300

    static func closes(_ event: CalendarStore.Item) -> Date {
        min(event.end, event.start.addingTimeInterval(joinGrace))
    }

    static func pick(from events: [CalendarStore.Item], now: Date) -> CalendarStore.Item? {
        let available = events.filter {
            !$0.allDay && $0.meeting != nil && now >= $0.start.addingTimeInterval(-leadTime) && now < closes($0)
        }
        return available.filter { $0.start <= now }.max(by: { $0.start < $1.start })
            ?? available.min(by: { $0.start < $1.start })
    }
}

struct RacingMeetingCountdown: View {
    let start: Date
    var compact = false

    var body: some View {
        if start > Date() {
            TimelineView(RaceCountdownTicks(end: start)) { tick in
                countdown(at: tick.date)
            }
        } else {
            countdown(at: Date())
        }
    }

    private func countdown(at now: Date) -> some View {
        let seconds = start.timeIntervalSince(now)
        let time = RacingCountdownFace.timeLabel(seconds)
        return Text(seconds > 0 ? time : L("ĐẾN GIỜ", "JOIN NOW"))
            .font(.system(size: seconds <= 0 ? 9 : compact ? 12 : 16, weight: .heavy, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(Racing.accent)
            .lineLimit(1)
            .fixedSize()
            .accessibilityLabel(seconds > 0 ? L("Cuộc họp bắt đầu sau \(time)", "Meeting starts in \(time)")
                                : L("Đã đến giờ họp", "Meeting is ready"))
    }
}

struct RacingMeetingRadioCard: View {
    let event: CalendarStore.Item
    let meeting: CalendarStore.Meeting
    @ObservedObject var media: NowPlaying
    @ObservedObject private var sound = SoundCenter.shared
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                PitIcon(kind: .radio, side: 17)
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.title)
                        .font(.ui(12, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                    Text(meeting.provider).font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Racing.silver).lineLimit(1)
                }
                Spacer(minLength: 3)
                RacingMeetingCountdown(start: event.start)
            }
            HStack(spacing: 5) {
                radioButton(audioTitle, symbol: audioSymbol) { changeMusic() }
                    .disabled(sound.meetingDuckedApp == nil && !media.isPlaying)
                    .help(audioTitle)
                radioButton(L("Vào họp", "Join meeting"), symbol: "video.fill", primary: true) {
                    openURL(meeting.url)
                }
                .help(L("Mở link \(meeting.provider)", "Open the \(meeting.provider) link"))
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(Racing.graphite.opacity(0.9), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Racing.accent.opacity(0.35)))
    }

    private var canLowerMusic: Bool {
        guard let track = media.track, track.isPlaying, !track.isBrowser else { return false }
        return sound.canDuckMeetingMusic(track.bundleID)
    }

    private var audioTitle: String {
        if sound.meetingDuckedApp != nil { return L("Trả âm lượng", "Restore volume") }
        if !media.isPlaying || canLowerMusic { return L("Hạ nhạc", "Lower music") }
        return L("Dừng nhạc", "Pause music")
    }

    private var audioSymbol: String {
        media.isPlaying && !canLowerMusic && sound.meetingDuckedApp == nil ? "pause.fill" : "speaker.wave.2"
    }

    private func changeMusic() {
        if sound.meetingDuckedApp != nil {
            sound.restoreMeetingMusic()
        } else if let track = media.track, track.isPlaying {
            if canLowerMusic {
                sound.duckMeetingMusic(track.bundleID, until: event.end)
            } else {
                media.playPause()
            }
        }
    }

    private func radioButton(_ title: String, symbol: String, primary: Bool = false,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                Text(title).lineLimit(1).minimumScaleFactor(0.75)
            } icon: {
                if primary {
                    Image(systemName: symbol).font(.system(size: 9, weight: .bold))
                } else {
                    RacingSymbol(symbol: symbol, side: 12)
                }
            }
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(primary ? Racing.ink : .white)
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity)
            .frame(height: 21)
            .background(PitPlate().fill(primary ? Racing.accent : .white.opacity(0.09)))
            .contentShape(Rectangle())
        }
        .buttonStyle(MeetingRadioButtonStyle())
    }
}

private struct MeetingRadioButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(!enabled ? 0.42 : configuration.isPressed ? 0.72 : 1)
    }
}
