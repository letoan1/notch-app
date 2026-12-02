import SwiftUI

/// Một điều Rái nhớ về người dùng.
struct RaiNote: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var text: String
    var created = Date()
    /// true = Rái tự ghi từ cuộc trò chuyện; false = người dùng dặn ("nhớ: …") hoặc thêm ở Cài đặt.
    var auto = false
}

/// Trí nhớ của Rái: lưu trên máy (~/Library/Application Support/Roost/rai-memory.json). Mỗi lượt hỏi chỉ gửi kèm
/// những ghi chú liên quan tới câu hỏi (ít ghi chú thì gửi hết). Xem docs/RAI.md.
@MainActor
final class RaiMemory: ObservableObject {
    static let shared = RaiMemory()

    @Published private(set) var notes: [RaiNote] = []
    /// Rái tự ghi nhớ điều người dùng kể (sở thích, tên người, việc quan trọng).
    @Published var autoRemember: Bool = UserDefaults.standard.object(forKey: "rai.memory.auto") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoRemember, forKey: "rai.memory.auto") }
    }

    static let maxNotes = 300
    static let maxNoteLength = 400
    /// Ít ghi chú (dưới các ngưỡng này) thì gửi hết; nhiều hơn thì chỉ gửi những cái khớp câu hỏi.
    private static let sendAllCount = 25
    private static let sendAllChars = 3000
    private static let pickCount = 15

    private let file: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Roost/rai-memory.json")

    private init() {
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([RaiNote].self, from: data) {
            notes = saved
        }
    }

    // MARK: Ghi / xoá

    /// Thêm một ghi chú; trùng (sau khi bỏ dấu, chữ thường) thì bỏ qua. Trả về ghi chú đã lưu.
    @discardableResult
    func add(_ raw: String, auto: Bool = false) -> RaiNote? {
        let text = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxNoteLength))
        guard !text.isEmpty else { return nil }
        let key = Self.fold(text)
        if let same = notes.first(where: { Self.fold($0.text) == key }) { return same }
        let note = RaiNote(text: text, auto: auto)
        notes.append(note)
        if notes.count > Self.maxNotes { notes.removeFirst(notes.count - Self.maxNotes) }
        save()
        return note
    }

    func remove(_ id: String) {
        notes.removeAll { $0.id == id }
        save()
    }

    /// Quên các ghi chú chứa cụm từ (không phân biệt dấu / hoa thường). Trả về số ghi chú đã xoá.
    func forget(matching phrase: String) -> Int {
        let key = Self.fold(phrase.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !key.isEmpty else { return 0 }
        let before = notes.count
        notes.removeAll { Self.fold($0.text).contains(key) }
        if notes.count != before { save() }
        return before - notes.count
    }

    func clear() {
        notes = []
        save()
    }

    // MARK: Lệnh trong ô hỏi

    enum Command { case remember(String), forget(String) }

    /// "nhớ: …" / "remember: …" / "quên: …" / "forget: …" ở đầu câu.
    static func command(_ input: String) -> Command? {
        let t = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = fold(t)
        for p in ["nho:", "ghi nho:", "remember:"] where lower.hasPrefix(p) {
            return .remember(String(t.dropFirst(p.count)).trimmingCharacters(in: .whitespaces))
        }
        for p in ["quen:", "forget:"] where lower.hasPrefix(p) {
            return .forget(String(t.dropFirst(p.count)).trimmingCharacters(in: .whitespaces))
        }
        return nil
    }

    // MARK: Gửi kèm câu hỏi

    /// Khối <memory> cho system prompt: ghi chú liên quan tới `query` (ít thì gửi hết). Rỗng nếu chưa nhớ gì.
    func context(for query: String) -> String {
        guard !notes.isEmpty else { return "" }
        let picked: [RaiNote]
        let total = notes.reduce(0) { $0 + $1.text.count }
        if notes.count <= Self.sendAllCount, total <= Self.sendAllChars {
            picked = notes
        } else {
            let words = Self.words(query)
            let scored = notes.enumerated().map { i, n -> (Int, Int, RaiNote) in
                (Self.words(n.text).intersection(words).count, i, n)
            }
            picked = scored.filter { $0.0 > 0 }
                .sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 > $1.1 }
                .prefix(Self.pickCount).map(\.2)
        }
        guard !picked.isEmpty else { return "" }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let lines = picked.map { "- (\(df.string(from: $0.created))) \($0.text)" }.joined(separator: "\n")
        return "<memory>\n\(lines)\n</memory>"
    }

    /// Hướng dẫn trí nhớ cho system prompt của trợ lý.
    func instructions(for query: String) -> String {
        let today = DateFormatter.localizedString(from: Date(), dateStyle: .full, timeStyle: .none)
        var s = "Today is \(today)."
        let ctx = context(for: query)
        if !ctx.isEmpty {
            s += " The <memory> block holds notes the user asked you to remember (with the date each was saved). "
                + "Use them when they help answer; do not list or mention them otherwise. If a note conflicts with "
                + "what the user says now, trust the user.\n\(ctx)"
        }
        if autoRemember {
            s += "\nIf the user tells you a lasting fact worth remembering for later (a preference, a person's name or "
                + "role, a deadline, where something is), add one line at the very end of your reply: "
                + "<remember>the fact, short, in the user's language</remember>. Only for facts about the user's own "
                + "life or work that they would want recalled; never for passwords, keys, card or ID numbers, and not "
                + "for things already in <memory>. Most replies need no such line."
        }
        return s
    }

    // MARK: Thẻ <remember> trong câu trả lời

    /// Phần câu trả lời để hiện: bỏ các thẻ <remember> (cả thẻ đang stream dở ở cuối).
    static func visible(_ raw: String) -> String {
        var s = raw
        if let r = s.range(of: "<remember>") { s = String(s[..<r.lowerBound]) }
        let tag = "<remember>"
        for n in stride(from: tag.count - 1, through: 1, by: -1) where s.hasSuffix(String(tag.prefix(n))) {
            s = String(s.dropLast(n))
            break
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Các điều Rái muốn nhớ trong câu trả lời.
    static func extract(_ raw: String) -> [String] {
        var out: [String] = []
        var rest = Substring(raw)
        while let a = rest.range(of: "<remember>"), let b = rest[a.upperBound...].range(of: "</remember>") {
            let fact = rest[a.upperBound..<b.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
            if !fact.isEmpty { out.append(fact) }
            rest = rest[b.upperBound...]
        }
        return out
    }

    // MARK: Nội bộ

    private func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(notes) { try? data.write(to: file, options: [.atomic, .completeFileProtection]) }
    }

    /// Bỏ dấu, chữ thường (đ → d) để so khớp tiếng Việt.
    nonisolated static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi"))
            .replacingOccurrences(of: "đ", with: "d").replacingOccurrences(of: "Đ", with: "d")
    }

    private static let stop: Set<String> = [
        "la", "cua", "va", "co", "khong", "toi", "minh", "ban", "the", "nao", "gi", "nay", "do", "cho", "voi", "o",
        "the", "a", "an", "is", "are", "my", "i", "you", "to", "of", "in", "on", "and", "what", "where", "when",
    ]

    private static func words(_ s: String) -> Set<String> {
        Set(fold(s).components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 2 && !stop.contains($0) })
    }
}

// MARK: - Cài đặt

/// Cài đặt › Trợ lý Rái › Rái nhớ: bật tự ghi nhớ, thêm / xoá ghi chú.
struct RaiMemorySection: View {
    @ObservedObject var memory = RaiMemory.shared
    private var draft = State(initialValue: "")

    var body: some View {
        SSection(L("Rái nhớ", "Rái remembers"),
                 note: L("Gõ \"nhớ: …\" trong ô hỏi để Rái ghi lại, \"quên: …\" để xoá. Ghi chú lưu trên máy này; mỗi lần hỏi Rái chỉ gửi kèm những ghi chú liên quan tới câu hỏi (khi còn ít ghi chú thì gửi hết). Đừng nhờ Rái nhớ mật khẩu hay số thẻ.",
                         "Type \"remember: …\" in the ask box to save a note, \"forget: …\" to delete. Notes stay on this Mac; each question sends only the notes related to it (all of them while there are few). Don't ask Rái to remember passwords or card numbers.")) {
            SToggleRow(icon: "brain", title: L("Rái tự ghi nhớ", "Rái remembers on its own"),
                       detail: L("Khi bạn kể điều đáng nhớ (sở thích, tên người, hạn chót), Rái tự ghi lại và báo dưới câu trả lời.",
                                 "When you mention something worth keeping (a preference, a name, a deadline), Rái saves it and says so under the answer."),
                       divider: false, isOn: $memory.autoRemember)
            SBlock {
                HStack(spacing: 8) {
                    STextField(L("Thêm điều Rái cần nhớ…", "Add something for Rái to remember…"), text: draft.projectedValue, width: 340)
                        .onSubmit(addDraft)
                    Button(L("Thêm", "Add"), action: addDraft)
                        .buttonStyle(SButtonStyle(.primary))
                        .disabled(draft.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
                    Spacer()
                    if !memory.notes.isEmpty {
                        Button(L("Xoá hết", "Clear all")) { memory.clear() }
                            .buttonStyle(SButtonStyle(.secondary))
                    }
                }
            }
            if memory.notes.isEmpty {
                SBlock {
                    Text(L("Rái chưa nhớ gì.", "Rái doesn't remember anything yet."))
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }
            } else {
                ForEach(memory.notes.reversed()) { note in
                    SBlock(padding: 10) {
                        HStack(spacing: 10) {
                            Image(systemName: note.auto ? "sparkles" : "pin")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(SUI.accent).frame(width: 20)
                                .help(note.auto ? L("Rái tự ghi", "Saved by Rái") : L("Bạn dặn", "You asked"))
                            Text(note.text).font(.system(size: 12.5)).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(note.created, format: .dateTime.day().month())
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                            Button { memory.remove(note.id) } label: {
                                Image(systemName: "trash").font(.system(size: 11, weight: .semibold))
                                    .frame(width: 24, height: 24).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                            .help(L("Quên điều này", "Forget this"))
                        }
                    }
                }
            }
        }
    }

    private func addDraft() {
        guard memory.add(draft.wrappedValue) != nil else { return }
        draft.wrappedValue = ""
    }
}
