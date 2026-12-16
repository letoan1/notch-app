import SwiftUI

/// Vệt sáng chỉ chạy một lần khi view xuất hiện hoặc đổi id.
struct RacingSweep: View {
    var tint = Racing.accent
    var finish = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var moved = State(initialValue: false)

    var body: some View {
        GeometryReader { proxy in
            if !reduce && RaceOptions.motion {
                let width = proxy.size.width
                Group {
                    if finish {
                        RacingChecks()
                    } else {
                        PitPlate(rake: 12).fill(LinearGradient(colors: [.clear, tint.opacity(0.36), tint],
                                                              startPoint: .leading, endPoint: .trailing))
                    }
                }
                .frame(width: width * 0.32)
                .offset(x: width * (moved.wrappedValue ? 1 : -0.32))
                .onAppear {
                    withAnimation(.easeOut(duration: finish ? 0.85 : 0.45)) { moved.wrappedValue = true }
                }
            }
        }
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct RacingSectorStrip: View {
    let progress: Double

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { index in
                let fraction = min(1, max(0, 3 * progress - Double(index)))
                let tint = fraction == 1 ? Color.green : Racing.accent
                VStack(spacing: 3) {
                    Text("S\(index + 1)").font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(fraction > 0 ? .white : Racing.silver.opacity(0.6))
                    RacingMeter(value: fraction, count: 6, tint: tint).frame(width: 32, height: 4)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(progress, format: .percent.precision(.fractionLength(0))))
    }
}

/// Cùng một nguồn cho hàng hạn mức và nhãn trên đồng hồ.
struct RacingQuota {
    let brand: AIBrandIcon.Brand
    let short: ClaudeUsage.Limit?
    let week: ClaudeUsage.Limit?

    var name: String { brand == .claude ? "Claude" : "Codex" }
    var tint: Color {
        brand == .claude ? Color(red: 1, green: 0.54, blue: 0.36) : Color(red: 0.39, green: 0.72, blue: 1)
    }
    var deadlines: [Date] { [short?.resetsAt, week?.resetsAt].compactMap { $0 } }

    func label(at deadline: Date) -> String? {
        var periods: [String] = []
        if short?.resetsAt == deadline { periods.append("5H") }
        if week?.resetsAt == deadline { periods.append("7D") }
        return periods.isEmpty ? nil : name + " " + periods.joined(separator: "/")
    }
}

struct RacingQuotaRow: View {
    let quota: RacingQuota
    let position: Int
    private var tint: Color { quota.tint }
    let show: ClaudeExtras.UsageShow
    let detail: String
    let now: Date
    var refresh: (() -> Void)?

    var body: some View {
        HStack(spacing: 7) {
            Text("0\(position)").font(.system(size: 13, weight: .black).italic().monospacedDigit()).frame(width: 19)
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(quota.name.uppercased()).font(.system(size: 12, weight: .heavy).italic()).foregroundStyle(tint)
                Text(detail).font(.ui(10)).foregroundStyle(Racing.silver).lineLimit(1)
            }.frame(width: 84, alignment: .leading).help(detail)
            if let refresh {
                Button(action: refresh) { Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .bold)) }
                    .buttonStyle(.plain).frame(width: 14).help(L("Làm mới", "Refresh"))
            } else { Color.clear.frame(width: 14, height: 1) }
            if [quota.short, quota.week].compactMap({ $0 }).contains(where: { $0.usedPercent >= 80 && $0.resetsAt > now }) {
                RaceControlGlyph(flag: .caution, side: 16)
            } else { Color.clear.frame(width: 16, height: 1) }
            window(quota.short, label: L("5 giờ", "5H"))
            Rectangle().fill(.white.opacity(0.13)).frame(width: 1, height: 19).padding(.horizontal, 3)
            window(quota.week, label: L("7 ngày", "7D"))
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(Racing.graphite, in: RoundedRectangle(cornerRadius: 5))
    }

    private func window(_ limit: ClaudeUsage.Limit?, label: String) -> some View {
        let level = limit.map { current in
            current.resetsAt <= now ? (show == .used ? 0.0 : 1.0) : ClaudeUsage.fraction(current, show: show)
        }
        return VStack(spacing: 3) {
            HStack(spacing: 3) {
                Text(label).foregroundStyle(Racing.silver)
                Spacer(minLength: 1)
                Text(level.map { "\(Int(($0 * 100).rounded()))%" } ?? "–").foregroundStyle(.white)
            }.font(.system(size: 11, weight: .bold, design: .monospaced))
            GeometryReader { g in
                Capsule().fill(.white.opacity(0.13))
                    .overlay(alignment: .leading) {
                        Capsule().fill(tint).frame(width: g.size.width * min(1, max(0, level ?? 0)))
                    }
            }.frame(height: 3)
        }
        .frame(maxWidth: .infinity)
        .help(limit.map { ClaudeUsage.resetText($0.resetsAt, now: now) } ?? L("Không có dữ liệu", "No data"))
    }
}

/// Không đánh thức view sau khi đồng hồ đã về 0.
struct RaceCountdownTicks: TimelineSchedule {
    let end: Date

    func entries(from start: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        var next = start
        return AnyIterator {
            guard next < self.end.addingTimeInterval(1) || next == start else { return nil }
            defer { next = next.addingTimeInterval(1) }
            return next
        }
    }
}

struct RacingResetClock: View {
    let quotas: [RacingQuota]
    private var windows: [Date] { quotas.flatMap(\.deadlines) }

    func nextReset(after now: Date) -> Date? {
        windows.filter { $0 > now }.min()
    }

    var body: some View {
        if let last = windows.max(), last > Date().addingTimeInterval(-1) {
            TimelineView(RaceCountdownTicks(end: last.addingTimeInterval(1))) { tick in
                header(now: tick.date)
            }
        } else {
            header(now: Date())
        }
    }

    private func header(now: Date) -> some View {
        let next = nextReset(after: now)
        return HStack(spacing: 5) {
            RacingLabel(text: "Timing Tower")
            Spacer(minLength: 2)
            Text(L("Đặt lại", "Next reset")).foregroundStyle(Racing.silver)
            if let next {
                ForEach(quotas, id: \.name) { quota in
                    if let label = quota.label(at: next) {
                        Text(label)
                            .font(.system(size: 11, weight: .heavy).italic())
                            .foregroundStyle(quota.tint)
                            .padding(.horizontal, 6)
                            .background(PitPlate(rake: 2).fill(quota.tint.opacity(0.14)))
                    }
                }
            }
            Text(Self.clock(next, now: now)).foregroundStyle(.white).fixedSize()
        }
        .font(.system(size: 11, weight: .bold, design: .monospaced))
        .lineLimit(1).minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
        .overlay {
            if let last = windows.filter({ $0 <= now }).max(), now.timeIntervalSince(last) < 1 {
                RacingSweep(tint: .green).id(last)
            }
        }
    }

    static func clock(_ next: Date?, now: Date) -> String {
        guard let next else { return "--:--:--" }
        let delta = next.timeIntervalSince(now)
        guard delta.isFinite && delta < Double(Int32.max) else { return "--:--:--" }
        let seconds = Int(ceil(max(0, delta)))
        return String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
}
