import SwiftUI

struct RacingLyricCue {
    let status: LyricsStore.Status
    let current: LyricLine?
    let next: LyricLine?
    let delay: Double
}

extension RacingLyricCue {
    @MainActor init(store: LyricsStore, track: Track) {
        status = store.status(for: track)
        delay = store.audioDelay
        switch status {
        case .synced:
            let index = store.current.flatMap { store.lines.indices.contains($0) ? $0 : nil }
            current = index.map { store.lines[$0] }
            next = store.lines.dropFirst(index.map { $0 + 1 } ?? 0).first { $0.time != nil }
        case .idle, .loading, .missing, .plain:
            current = nil
            next = nil
        }
    }

    func progress(position: Double) -> Double {
        guard let start = current?.time else { return 0 }
        let end = next?.time ?? start + 4
        guard end > start else { return 1 }
        return min(1, max(0, (position - delay - start) / (end - start)))
    }

    func gate(for line: LyricLine?, duration: Double) -> Double? {
        guard let time = line?.time else { return nil }
        let position = time + delay
        guard position >= 0, position < duration else { return nil }
        return position / duration
    }
}

struct RacingLyricReadout: View {
    let cue: RacingLyricCue
    let track: Track
    let seek: (LyricLine) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var system = SystemMonitor.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let line = cue.current {
                if track.isPlaying, !reduceMotion, !system.lowPower {
                    TimelineView(.animation(minimumInterval: 1.0 / 15)) { tick in
                        lineText(line, at: tick.date)
                    }
                } else {
                    TimelineView(SecondTicks(track: track)) { tick in lineText(line, at: tick.date) }
                }
            } else if cue.status == .loading || cue.status == .idle {
                caption(L("Đang tìm lời…", "Looking for lyrics…"))
            } else if cue.status == .missing {
                caption(L("Chưa có lời bài này", "Lyrics unavailable"))
            }
            if let next = cue.next {
                Button { seek(next) } label: {
                    caption(next.text).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L("Tua tới câu này", "Seek to this line"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lineText(_ line: LyricLine, at now: Date) -> some View {
        let progress = cue.progress(position: track.position(at: now))
        return Text(line.text)
            .font(.ui(12, weight: .bold))
            .foregroundStyle(LinearGradient(stops: [.init(color: Racing.accent, location: progress),
                                                    .init(color: .white, location: progress)],
                                            startPoint: .leading, endPoint: .trailing))
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 10, weight: .medium)).foregroundStyle(Racing.silver.opacity(0.8)).lineLimit(1)
    }
}

struct RacingFullscreenLyricsButton: View {
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(Racing.silver)
                .frame(width: 16, height: 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("Xem lời toàn màn hình", "Full-screen lyrics"))
        .accessibilityLabel(L("Xem lời toàn màn hình", "Full-screen lyrics"))
    }
}
