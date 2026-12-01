import SwiftUI

/// Kỹ năng của Rái: một lời dặn có tên, hiện thành nút trong màn Rái (⌃⌥R). Áp lên đoạn đang chọn,
/// không có đoạn chọn thì lên chữ vừa gõ. Người dùng thêm / sửa / xoá ở Cài đặt › Trợ lý Rái.
struct RaiSkill: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var symbol: String
    var prompt: String
    /// Mô hình riêng cho kỹ năng; nil = mô hình chung của Rái.
    var model: String?

    var raiModel: RaiModel? { model.flatMap(RaiModel.init(rawValue:)) }

    static let symbols = [
        "sparkles", "text.badge.minus", "character.bubble", "pencil.line", "envelope", "bubble.left.and.bubble.right",
        "chevron.left.forwardslash.chevron.right", "checklist", "lightbulb", "graduationcap", "briefcase", "face.smiling",
        "person.crop.circle.badge.checkmark", "arrow.down.right.and.arrow.up.left", "hand.raised",
    ]

    static func blank() -> RaiSkill {
        RaiSkill(id: UUID().uuidString, name: L("Kỹ năng mới", "New skill"), symbol: "sparkles", prompt: "", model: nil)
    }

    /// Bộ mặc định: ba việc cũ của Rái + các mẫu giao tiếp, giải thích.
    static var defaults: [RaiSkill] {
        [
            RaiSkill(id: "summarize", name: L("Tóm tắt", "Summarize"), symbol: "text.badge.minus",
                     prompt: L("Tóm tắt đoạn văn bằng tiếng Việt, 3 đến 5 gạch đầu dòng ngắn.",
                               "Summarize the text in English as 3 to 5 short bullet points.")),
            RaiSkill(id: "translate", name: L("Dịch Anh Việt", "Translate"), symbol: "character.bubble",
                     prompt: "Translate the text. If it is Vietnamese, translate it into English; otherwise translate it into Vietnamese. Reply with the translation only and keep the line breaks."),
            RaiSkill(id: "rewrite", name: L("Viết lại", "Rewrite"), symbol: "pencil.line",
                     prompt: "Rewrite the text so it is clear, natural and grammatical, in the same language and with the same meaning. Reply with the rewritten text only."),
            RaiSkill(id: "reply", name: L("Soạn trả lời", "Draft a reply"), symbol: "envelope",
                     prompt: L("Đây là tin nhắn hoặc email tôi nhận được. Soạn giúp tôi một câu trả lời ngắn, lịch sự, cùng ngôn ngữ với tin gốc. Chỉ trả về nội dung trả lời.",
                               "This is a message or email I received. Draft a short, polite reply in the same language as the original. Reply with the draft only.")),
            RaiSkill(id: "customer", name: L("Trả lời khách", "Reply to a customer"), symbol: "person.crop.circle.badge.checkmark",
                     prompt: L("Đây là tin của khách hàng. Soạn câu trả lời lịch sự, rõ ràng, ngắn gọn, xưng \"em\" gọi \"anh/chị\", cùng ngôn ngữ với tin gốc. Nếu khách báo lỗi thì xác nhận đã nhận và hỏi thêm thông tin cần thiết. Chỉ trả về nội dung trả lời.",
                               "This is a message from a customer. Draft a polite, clear, concise reply in the same language. If they report a problem, confirm it was received and ask for any details needed. Reply with the draft only.")),
            RaiSkill(id: "shorten", name: L("Nói gọn lại", "Make it shorter"), symbol: "arrow.down.right.and.arrow.up.left",
                     prompt: L("Viết lại tin nhắn này ngắn còn khoảng một nửa, giữ đủ ý, giọng thân thiện như nói với đồng nghiệp, cùng ngôn ngữ. Chỉ trả về tin đã sửa.",
                               "Rewrite this message at about half the length, keeping every point, in a friendly tone like talking to a colleague, same language. Reply with the edited message only.")),
            RaiSkill(id: "decline", name: L("Từ chối khéo", "Decline politely"), symbol: "hand.raised",
                     prompt: L("Soạn câu trả lời từ chối khéo yêu cầu này: cảm ơn, nêu lý do ngắn gọn, đề xuất phương án khác nếu hợp lý. Cùng ngôn ngữ với tin gốc. Chỉ trả về nội dung trả lời.",
                               "Draft a reply that politely declines this request: thank them, give a short reason, suggest an alternative if it makes sense. Same language as the original. Reply with the draft only.")),
            RaiSkill(id: "explain", name: L("Giải thích", "Explain"), symbol: "lightbulb",
                     prompt: L("Giải thích đoạn này thật dễ hiểu cho người không chuyên, bằng tiếng Việt. Nếu là code hoặc thông báo lỗi, nói nó làm gì và nên sửa thế nào.",
                               "Explain this simply for a non-expert. If it is code or an error message, say what it does and how to fix it.")),
        ]
    }
}

@MainActor
final class RaiSkills: ObservableObject {
    static let shared = RaiSkills()
    private static let key = "rai.skills.v1"

    @Published private(set) var skills: [RaiSkill]

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([RaiSkill].self, from: data) {
            skills = saved
        } else {
            skills = RaiSkill.defaults
        }
        addNewDefaults()
    }

    /// Bản mới có thêm kỹ năng mặc định: thêm vào cuối danh sách đã lưu, mỗi kỹ năng một lần
    /// (người dùng xoá rồi thì không thêm lại).
    private func addNewDefaults() {
        let seenKey = "rai.skills.offered"
        let defaults = RaiSkill.defaults
        guard let offered = UserDefaults.standard.stringArray(forKey: seenKey) else {
            // Lần đầu: coi như đã đưa đủ bộ hiện tại (danh sách cũ, nếu có, là do người dùng sửa).
            if UserDefaults.standard.data(forKey: Self.key) != nil {
                let have = Set(skills.map(\.id))
                skills += defaults.filter { !have.contains($0.id) && ["customer", "shorten", "decline"].contains($0.id) }
                save()
            }
            UserDefaults.standard.set(defaults.map(\.id), forKey: seenKey)
            return
        }
        let fresh = defaults.filter { !offered.contains($0.id) && skill($0.id) == nil }
        if !fresh.isEmpty { skills += fresh; save() }
        UserDefaults.standard.set(Array(Set(offered).union(defaults.map(\.id))), forKey: seenKey)
    }

    /// Kỹ năng dùng được (có tên và lời dặn).
    var usable: [RaiSkill] {
        skills.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty && !$0.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    func skill(_ id: String) -> RaiSkill? { skills.first { $0.id == id } }

    func upsert(_ s: RaiSkill) {
        if let i = skills.firstIndex(where: { $0.id == s.id }) { skills[i] = s } else { skills.append(s) }
        save()
    }

    func remove(_ id: String) {
        skills.removeAll { $0.id == id }
        save()
    }

    func move(_ id: String, by offset: Int) {
        guard let i = skills.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard skills.indices.contains(j) else { return }
        skills.swapAt(i, j)
        save()
    }

    func restoreDefaults() {
        skills = RaiSkill.defaults
        UserDefaults.standard.removeObject(forKey: Self.key)
        UserDefaults.standard.set(RaiSkill.defaults.map(\.id), forKey: "rai.skills.offered")
    }

    private func save() {
        if let data = try? JSONEncoder().encode(skills) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

// MARK: - Cài đặt

/// Danh sách kỹ năng trong Cài đặt › Trợ lý Rái: sửa ngay tại dòng, lên / xuống, xoá, thêm, khôi phục mặc định.
struct RaiSkillsSection: View {
    @ObservedObject var store = RaiSkills.shared
    private var editing = State<RaiSkill?>(initialValue: nil)

    var body: some View {
        SSection(L("Kỹ năng của Rái", "Rái's skills"),
                 note: L("Mỗi kỹ năng là một lời dặn có tên, hiện thành nút khi bạn mở Rái kèm đoạn chọn (hoặc đã gõ chữ). Viết lời dặn như nhờ một người: làm gì, giọng thế nào, trả về dạng gì.",
                         "Each skill is a named instruction that shows up as a button when you open Rái with selected text (or after typing). Write it like asking a person: what to do, which tone, what to return.")) {
            ForEach(Array(store.skills.enumerated()), id: \.element.id) { index, skill in
                if editing.wrappedValue?.id == skill.id {
                    editor
                } else {
                    row(skill, index: index)
                }
            }
            if let e = editing.wrappedValue, store.skill(e.id) == nil {
                editor
            }
            SBlock(divider: !store.skills.isEmpty) {
                HStack(spacing: 8) {
                    Button(L("Thêm kỹ năng", "Add skill")) { editing.wrappedValue = RaiSkill.blank() }
                        .buttonStyle(SButtonStyle(.primary))
                        .disabled(editing.wrappedValue != nil)
                    Spacer()
                    Button(L("Khôi phục mặc định", "Restore defaults")) {
                        editing.wrappedValue = nil
                        store.restoreDefaults()
                    }
                    .buttonStyle(SButtonStyle(.secondary))
                }
            }
        }
    }

    private func row(_ skill: RaiSkill, index: Int) -> some View {
        SBlock(divider: index > 0) {
            HStack(spacing: 10) {
                Image(systemName: skill.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SUI.accent)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(skill.name).font(.system(size: 13, weight: .semibold))
                        if let m = skill.raiModel {
                            Text(m.short).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(Color.primary.opacity(0.07)))
                        }
                    }
                    Text(skill.prompt.isEmpty ? L("Chưa có lời dặn", "No instruction yet") : skill.prompt)
                        .font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 8)
                iconButton("chevron.up", L("Lên", "Move up")) { store.move(skill.id, by: -1) }
                    .disabled(index == 0)
                iconButton("chevron.down", L("Xuống", "Move down")) { store.move(skill.id, by: 1) }
                    .disabled(index == store.skills.count - 1)
                iconButton("pencil", L("Sửa", "Edit")) { editing.wrappedValue = skill }
                    .disabled(editing.wrappedValue != nil)
                iconButton("trash", L("Xoá", "Delete")) { store.remove(skill.id) }
            }
        }
    }

    @ViewBuilder private var editor: some View {
        if let draft = editing.wrappedValue {
            let bind = Binding<RaiSkill>(get: { editing.wrappedValue ?? draft }, set: { editing.wrappedValue = $0 })
            SBlock(divider: !store.skills.isEmpty) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        symbolMenu(bind.symbol)
                        STextField(L("Tên nút", "Button name"), text: bind.name, width: 200)
                        Spacer()
                        SPicker(Binding<String>(get: { bind.wrappedValue.model ?? "" },
                                                set: { bind.wrappedValue.model = $0.isEmpty ? nil : $0 }),
                                [("", L("Mô hình chung", "Default model"))] + RaiModel.allCases.map { ($0.rawValue, $0.title) })
                    }
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: bind.prompt)
                            .font(.system(size: 12.5))
                            .scrollContentBackground(.hidden)
                            .padding(6)
                        if bind.wrappedValue.prompt.isEmpty {
                            Text(L("Ví dụ: Viết lại thành email gửi khách hàng, giọng lịch sự, ký tên AntBuddy.",
                                   "Example: Turn this into an email to a customer, polite tone, signed AntBuddy."))
                                .font(.system(size: 12.5)).foregroundStyle(.tertiary)
                                .padding(.horizontal, 11).padding(.vertical, 6)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(height: 90)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.055)))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.07)))
                    HStack(spacing: 8) {
                        Spacer()
                        Button(L("Huỷ", "Cancel")) { editing.wrappedValue = nil }
                            .buttonStyle(SButtonStyle(.secondary))
                        Button(L("Lưu", "Save")) {
                            var s = bind.wrappedValue
                            s.name = s.name.trimmingCharacters(in: .whitespacesAndNewlines)
                            s.prompt = s.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
                            store.upsert(s)
                            editing.wrappedValue = nil
                        }
                        .buttonStyle(SButtonStyle(.primary))
                        .disabled(bind.wrappedValue.name.trimmingCharacters(in: .whitespaces).isEmpty
                                  || bind.wrappedValue.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }

    private func symbolMenu(_ symbol: Binding<String>) -> some View {
        Menu {
            ForEach(RaiSkill.symbols, id: \.self) { name in
                Button { symbol.wrappedValue = name } label: { Label(name, systemImage: name).labelStyle(.iconOnly) }
            }
        } label: {
            Image(systemName: symbol.wrappedValue)
                .font(.system(size: 13, weight: .medium)).foregroundStyle(SUI.accent)
                .frame(width: 34, height: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.055)))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L("Đổi icon", "Change icon"))
    }

    private func iconButton(_ symbol: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
    }
}

extension RaiModel {
    var short: String {
        switch self {
        case .opus: return "Opus"
        case .sonnet: return "Sonnet"
        case .haiku: return "Haiku"
        }
    }
}
