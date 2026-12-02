import SwiftUI

/// Nhà của Rái (bấm vào Rái trên notch): Rái + cấp độ bên trái; câu Rái nói, ba thanh no / vui / sức,
/// nút cho ăn / chơi / ru ngủ, và ô trò chuyện (cần API key) bên phải.
struct RaiHomeView: View {
    @ObservedObject var care = RaiCare.shared
    @ObservedObject var rai = RaiAssistant.shared
    private var text = State(initialValue: "")
    private var focused = FocusState<Bool>()

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 4) {
                RaiView(pose: care.pose, size: 72, outfit: care.outfit)
                Text(care.levelName).font(.ui(10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                LevelBar(value: care.levelProgress).frame(width: 64, height: 4)
            }
            .frame(width: 84)
            VStack(alignment: .leading, spacing: 9) {
                Text(care.chatting ? L("Rái đang nghĩ…", "Rái is thinking…") : care.line ?? care.mood)
                    .font(.ui(12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(care.chatting ? 0.5 : 0.92))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
                    .textSelection(.enabled)
                HStack(spacing: 12) {
                    StatBar(title: L("No", "Full"), symbol: "fork.knife", value: care.shown.fullness, color: Color(red: 1, green: 0.62, blue: 0.26))
                    StatBar(title: L("Vui", "Happy"), symbol: "heart.fill", value: care.shown.happiness, color: Color(red: 1, green: 0.42, blue: 0.62))
                    StatBar(title: L("Sức", "Energy"), symbol: "bolt.fill", value: care.shown.energy, color: Color(red: 0.3, green: 0.8, blue: 0.7))
                }
                HStack(spacing: 6) {
                    chip(L("Cho ăn", "Feed") + " 🐟 \(care.shown.fish)", "fork.knife") { care.feed() }
                        .disabled(care.shown.asleep)
                    chip(L("Chơi", "Play"), "tennisball.fill") { care.play() }
                        .disabled(care.shown.asleep)
                    chip(care.shown.asleep ? L("Đánh thức", "Wake up") : L("Ru ngủ", "Put to bed"),
                         care.shown.asleep ? "sun.max.fill" : "moon.zzz.fill") { care.toggleSleep() }
                    Spacer(minLength: 0)
                }
                if rai.hasKey {
                    chatRow
                } else {
                    Text(L("Thêm API key ở Cài đặt › Trợ lý Rái để trò chuyện với Rái.", "Add an API key in Settings › Rái assistant to chat with Rái."))
                        .font(.ui(10.5)).foregroundStyle(.white.opacity(0.4))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { focusSoon() }
        .onChange(of: rai.focusToken) { _, _ in focusSoon() }
    }

    private var chatRow: some View {
        HStack(spacing: 6) {
            TextField(L("Nói chuyện với Rái…", "Talk to Rái…"), text: text.projectedValue)
                .textFieldStyle(.plain)
                .font(.ui(12))
                .foregroundStyle(.white)
                .focused(focused.projectedValue)
                .onSubmit(send)
                .onExitCommand { rai.close() }
            Button(action: send) {
                Image(systemName: care.chatting ? "ellipsis" : "arrow.up")
                    .font(.system(size: 10, weight: .bold)).foregroundStyle(.black)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(.white.opacity(text.wrappedValue.isEmpty || care.chatting ? 0.35 : 1)))
            }
            .buttonStyle(.plain)
            .disabled(text.wrappedValue.isEmpty || care.chatting)
        }
        .padding(.leading, 10).padding(.trailing, 4).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.1)))
    }

    private func send() {
        let t = text.wrappedValue
        guard !t.trimmingCharacters(in: .whitespaces).isEmpty, !care.chatting else { return }
        text.wrappedValue = ""
        care.chat(t)
    }

    private func focusSoon() {
        guard rai.hasKey else { return }
        // Đợi panel thành key window rồi mới focus ô nhập.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [focused] in focused.wrappedValue = true }
    }

    private func chip(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.ui(10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(Capsule().fill(.white.opacity(0.12)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Một chỉ số: icon + tên + số, thanh màu bên dưới (dưới 25 thì đỏ).
private struct StatBar: View {
    let title: String
    let symbol: String
    let value: Int
    let color: Color

    var body: some View {
        let low = value < 25
        let tint = low ? Color(red: 1, green: 0.35, blue: 0.35) : color
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 9, weight: .bold)).foregroundStyle(tint)
                Text(title).font(.ui(10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                Spacer(minLength: 2)
                Text("\(value)").font(.ui(10.5, weight: .semibold).monospacedDigit()).foregroundStyle(.white.opacity(0.55))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.1))
                    Capsule().fill(tint).frame(width: geo.size.width * CGFloat(min(max(value, 0), 100)) / 100)
                }
            }
            .frame(height: 5)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct LevelBar: View {
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                Capsule().fill(Color(red: 1, green: 0.78, blue: 0.25)).frame(width: geo.size.width * CGFloat(min(max(value, 0), 1)))
            }
        }
    }
}
