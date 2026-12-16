import AppKit
import SwiftUI

// Màn chi tiết của thẻ Claude: diff của Edit/Write, cả kế hoạch, cả lệnh, kèm ô nhắn Claude khi từ chối.
// Thêm: đánh dấu yêu cầu rủi ro (ClaudeRisk). Dùng chung cho cả 4 giao diện.

// MARK: - Diff

struct ClaudeDiffLine: Identifiable {
    enum Kind { case add, remove, context, gap, header }
    let id: Int
    let kind: Kind
    let text: String
}

enum ClaudeDiff {
    /// Giới hạn để thẻ không phải vẽ file khổng lồ.
    static let maxLines = 400
    static let tools: Set = ["Edit", "MultiEdit", "Write", "apply_patch"]

    /// Số dòng thêm / bớt cho dòng phụ trên thẻ.
    static func counts(tool: String, input: [String: Any]) -> (Int, Int) {
        let lines = self.lines(tool: tool, input: input) ?? []
        return (lines.filter { $0.kind == .add }.count, lines.filter { $0.kind == .remove }.count)
    }

    /// Các dòng diff; nil khi tool không sửa file.
    static func lines(tool: String, input: [String: Any]) -> [ClaudeDiffLine]? {
        var out: [(ClaudeDiffLine.Kind, String)] = []
        switch tool {
        case "Edit":
            out = pair(input["old_string"] as? String ?? "", input["new_string"] as? String ?? "")
            if input["replace_all"] as? Bool == true {
                out.insert((.header, L("Thay tất cả chỗ giống thế này trong file", "Replaces every match in the file")), at: 0)
            }
        case "MultiEdit":
            let edits = input["edits"] as? [[String: Any]] ?? []
            for (i, e) in edits.enumerated() {
                if edits.count > 1 { out.append((.header, L("Chỗ sửa \(i + 1)/\(edits.count)", "Edit \(i + 1)/\(edits.count)"))) }
                out += pair(e["old_string"] as? String ?? "", e["new_string"] as? String ?? "")
            }
        case "Write":
            let content = input["content"] as? String ?? ""
            out.append((.header, FileManager.default.fileExists(atPath: input["file_path"] as? String ?? "")
                        ? L("Ghi đè toàn bộ file", "Overwrites the whole file") : L("File mới", "New file")))
            out += split(content).map { (.add, $0) }
        case "apply_patch":
            for line in split(input["command"] as? String ?? "") {
                if line.hasPrefix("***") { out.append((.header, String(line.drop { $0 == "*" || $0 == " " }))) }
                else if line.hasPrefix("@@") { out.append((.gap, line)) }
                else if line.hasPrefix("+") { out.append((.add, String(line.dropFirst()))) }
                else if line.hasPrefix("-") { out.append((.remove, String(line.dropFirst()))) }
                else { out.append((.context, line.hasPrefix(" ") ? String(line.dropFirst()) : line)) }
            }
        default:
            return nil
        }
        if out.count > maxLines {
            let more = out.count - maxLines
            out = Array(out.prefix(maxLines))
            out.append((.gap, L("… còn \(more) dòng", "… \(more) more lines")))
        }
        return out.enumerated().map { ClaudeDiffLine(id: $0.offset, kind: $0.element.0, text: $0.element.1) }
    }

    private static func split(_ s: String) -> [String] {
        guard !s.isEmpty else { return [] }
        var lines = s.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        return lines
    }

    /// Diff theo dòng giữa chuỗi cũ và mới; đoạn giữ nguyên dài thì rút gọn còn 2 dòng mỗi đầu.
    private static func pair(_ old: String, _ new: String) -> [(ClaudeDiffLine.Kind, String)] {
        let a = split(old), b = split(new)
        // Chuỗi quá dài: không chạy diff (chậm), hiện bớt rồi thêm.
        guard a.count * b.count < 250_000 else { return a.map { (.remove, $0) } + b.map { (.add, $0) } }
        let diff = b.difference(from: a)
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in diff {
            switch change {
            case let .remove(offset, _, _): removed.insert(offset)
            case let .insert(offset, _, _): inserted.insert(offset)
            }
        }
        var raw: [(ClaudeDiffLine.Kind, String)] = []
        var i = 0, j = 0
        while i < a.count || j < b.count {
            if i < a.count, removed.contains(i) { raw.append((.remove, a[i])); i += 1 }
            else if j < b.count, inserted.contains(j) { raw.append((.add, b[j])); j += 1 }
            else if i < a.count, j < b.count { raw.append((.context, a[i])); i += 1; j += 1 }
            else if i < a.count { raw.append((.remove, a[i])); i += 1 }
            else { raw.append((.add, b[j])); j += 1 }
        }
        // Rút gọn các đoạn context dài.
        var out: [(ClaudeDiffLine.Kind, String)] = []
        var k = 0
        while k < raw.count {
            guard raw[k].0 == .context else { out.append(raw[k]); k += 1; continue }
            var end = k
            while end < raw.count, raw[end].0 == .context { end += 1 }
            let run = Array(raw[k..<end])
            let keepHead = k == 0 ? 0 : 2, keepTail = end == raw.count ? 0 : 2
            if run.count > keepHead + keepTail + 1 {
                out += run.prefix(keepHead)
                out.append((.gap, L("… \(run.count - keepHead - keepTail) dòng giữ nguyên", "… \(run.count - keepHead - keepTail) unchanged lines")))
                out += run.suffix(keepTail)
            } else {
                out += run
            }
            k = end
        }
        return out
    }
}

// MARK: - Rủi ro

enum ClaudeRisk {
    /// Lý do ngắn nếu yêu cầu đáng xem kỹ; nil = bình thường.
    static func check(tool: String, input: [String: Any], projectDir: String) -> String? {
        switch tool {
        case "Bash":
            return command(input["command"] as? String ?? "")
        case "Edit", "MultiEdit", "Write", "NotebookEdit":
            let path = (input["file_path"] as? String) ?? (input["notebook_path"] as? String) ?? ""
            return outside(path, projectDir: projectDir)
        default:
            return nil
        }
    }

    private static let rules: [(String, String, String)] = [
        (#"(^|[\s;&|/])rm\s"#, "Xoá đệ quy", "Recursive delete"),
        (#"(^|[;&|]\s*|\s)sudo\s"#, "Chạy với quyền quản trị", "Runs as administrator"),
        (#"\bgit\s+push\b.*(--force\b|--force-with-lease\b|\s-f\b|\s\+\S)"#, "Ghi đè lịch sử trên remote", "Rewrites history on the remote"),
        (#"\bgit\s+(reset\s+--hard|clean\s+-[a-zA-Z]*f|checkout\s+--\s+\.|restore\s+\.)"#, "Bỏ thay đổi chưa commit", "Discards uncommitted changes"),
        (#"\b(curl|wget)\b[^|]*\|\s*(sudo\s+)?(sh|bash|zsh|python3?)\b"#, "Tải và chạy script từ mạng", "Downloads and runs a script"),
        (#"\b(mkfs(\.\w+)?|diskutil\s+erase\w*)\b|\bdd\s+[^|]*of=/dev/"#, "Ghi thẳng vào ổ đĩa", "Writes directly to a disk"),
        (#"\bchmod\s+(-R\s+)?777\b|\bch(own|mod)\s+-R\s+\S+\s+/(\s|$)"#, "Đổi quyền hàng loạt", "Changes permissions broadly"),
        (#"(?i)\b(drop\s+(table|database|schema)|truncate\s+table)\b"#, "Xoá dữ liệu trong cơ sở dữ liệu", "Deletes database data"),
        (#"\b(npm|pnpm|yarn)\s+publish\b|\bcargo\s+publish\b|\bgh\s+release\s+create\b"#, "Phát hành công khai", "Publishes a release"),
    ]

    private static func command(_ cmd: String) -> String? {
        // rm chỉ tính khi có cờ đệ quy.
        for (pattern, vi, en) in rules {
            guard cmd.range(of: pattern, options: .regularExpression) != nil else { continue }
            if vi == "Xoá đệ quy", !recursiveRm(cmd) { continue }
            return L(vi, en)
        }
        return nil
    }

    /// `rm` có cờ đệ quy (-r, -R, -rf, --recursive).
    private static func recursiveRm(_ cmd: String) -> Bool {
        let words = cmd.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).map(String.init)
        for (i, w) in words.enumerated() where w == "rm" || w.hasSuffix("/rm") {
            for flag in words.dropFirst(i + 1) {
                if [";", "&&", "||", "|"].contains(flag) { break }
                if flag == "--recursive" { return true }
                if flag.hasPrefix("-"), !flag.hasPrefix("--"), flag.contains("r") || flag.contains("R") { return true }
            }
        }
        return false
    }

    private static func outside(_ path: String, projectDir: String) -> String? {
        guard path.hasPrefix("/"), !projectDir.isEmpty else { return nil }
        let p = (path as NSString).standardizingPath, root = (projectDir as NSString).standardizingPath
        if p == root || p.hasPrefix(root + "/") { return nil }
        // Thư mục tạm và cài đặt riêng của Claude Code thì không cảnh báo.
        for safe in ["/tmp/", "/private/tmp/", "/var/folders/", NSHomeDirectory() + "/.claude/"] where p.hasPrefix(safe) {
            return nil
        }
        return L("Ghi ra ngoài thư mục project", "Writes outside the project folder")
    }
}

// MARK: - Nhãn trên thẻ

extension PermissionRequest {
    /// Có nội dung đáng mở màn chi tiết.
    var detailTitle: String {
        if kind == .plan { return L("Đọc cả kế hoạch", "Read the plan") }
        if ClaudeDiff.tools.contains(rawTool) { return L("Xem thay đổi", "See changes") }
        return L("Chi tiết", "Details")
    }
}

/// Cảnh báo rủi ro trên thẻ (thay dòng Luôn cho phép, vì yêu cầu rủi ro không có nút đó).
struct RiskLine: View {
    let request: PermissionRequest
    var paper = false

    var body: some View {
        if let risk = request.risk, request.state.isWaiting {
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text(risk + L(". Xem kỹ trước khi cho phép.", ". Look closely before allowing."))
            }
            .font(paper ? .typewriter(10.5, bold: true) : .ui(10, weight: .semibold))
            .foregroundStyle(paper ? Color(red: 0.75, green: 0.15, blue: 0.12) : Color(red: 1, green: 0.42, blue: 0.38))
            .lineLimit(1)
        }
    }
}

/// Nút mở màn chi tiết, dạng chữ gạch dưới cho thẻ giấy / Pixel.
struct DetailLink: View {
    let request: PermissionRequest
    var font: Font = .ui(10)
    var color: Color = .white.opacity(0.65)

    var body: some View {
        if request.state.isWaiting {
            Button { PermissionCenter.active?.showDetail(request) } label: {
                Text(request.detailTitle).font(font).underline().foregroundStyle(color)
            }
            .buttonStyle(.plain)
            .help(L("Xem đầy đủ, hoặc từ chối kèm lời nhắn cho Claude", "See everything, or deny with a note for Claude"))
        }
    }
}

// MARK: - Màn chi tiết

struct ClaudeDetailPanel: View {
    let request: PermissionRequest
    let decide: (PermissionDecision, String) -> Void
    let back: () -> Void

    private var note = State(initialValue: "")
    private var focused = FocusState<Bool>()
    private let claude = ClaudeInk.claude

    init(request: PermissionRequest, decide: @escaping (PermissionDecision, String) -> Void, back: @escaping () -> Void) {
        self.request = request
        self.decide = decide
        self.back = back
    }

    private var waiting: Bool { request.state.isWaiting }
    private var trimmed: String { note.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var diff: [ClaudeDiffLine]? { ClaudeDiff.lines(tool: request.rawTool, input: request.toolInput) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button(action: back) {
                    Image(systemName: "chevron.left").font(.system(size: 10, weight: .bold))
                        .frame(width: 18, height: 18).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.7))
                .help(L("Về thẻ (Esc)", "Back to the card (Esc)"))
                PermissionRequestGlyph(request: request).foregroundStyle(claude)
                Text(request.kindTitle).foregroundStyle(.white).fixedSize()
                Text(request.summary)
                    .font(.ui(10.5, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.6))
                    .truncationMode(.middle)
                    .help(request.summary)
                Spacer(minLength: 6)
                CountdownBadge(request: request)
            }
            .font(.ui(12, weight: .semibold))
            .lineLimit(1)

            RiskLine(request: request)

            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: Theme.isPixel ? 0 : 8).fill(Color.black.opacity(0.45)))
            .overlay(RoundedRectangle(cornerRadius: Theme.isPixel ? 0 : 8)
                .stroke(request.risk != nil ? Color(red: 1, green: 0.42, blue: 0.38).opacity(0.7) : .white.opacity(0.1), lineWidth: 1))

            HStack(spacing: 6) {
                if waiting {
                    TextField(request.kind == .plan ? L("Góp ý cho kế hoạch…", "Feedback on the plan…")
                                                    : L("Nhắn Claude nên làm gì thay vào đó…", "Tell Claude what to do instead…"),
                              text: note.projectedValue)
                        .textFieldStyle(.plain)
                        .font(.ui(11.5))
                        .foregroundStyle(.white)
                        .focused(focused.projectedValue)
                        .onSubmit { if !trimmed.isEmpty { decide(.deny, trimmed) } }
                        .onExitCommand(perform: back)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: Theme.isPixel ? 0 : 7).fill(.white.opacity(0.1)))
                    Button(denyTitle) { decide(.deny, trimmed) }
                        .buttonStyle(PillButtonStyle(fill: .white.opacity(0.1), text: .white.opacity(0.85)))
                        .help(trimmed.isEmpty ? "" : L("Claude nhận được lời nhắn này (Enter)", "Claude receives this note (Enter)"))
                    Button(request.kind == .plan ? L("Duyệt", "Approve") : L("Cho phép", "Allow")) { decide(.allow, "") }
                        .buttonStyle(PillButtonStyle(fill: claude, text: .white))
                        .keyboardShortcut(.return, modifiers: .command)
                        .help("⌘↩")
                } else {
                    Spacer()
                    StateBanner(state: request.state)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 12)
        .onAppear {
            // Panel nhận bàn phím (allowsKey khi màn chi tiết mở) mà không kích hoạt app: app đang dùng giữ nguyên.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [focused] in
                MainActor.assumeIsolated {
                    NSApp.windows.first { ($0 as? NotchPanel)?.allowsKey == true }?.makeKey()
                    focused.wrappedValue = true
                }
            }
        }
    }

    private var denyTitle: String {
        if request.kind == .plan { return trimmed.isEmpty ? L("Chưa duyệt", "Keep planning") : L("Gửi góp ý", "Send feedback") }
        return trimmed.isEmpty ? L("Từ chối", "Deny") : L("Từ chối và nhắn", "Deny with note")
    }

    @ViewBuilder private var content: some View {
        if let diff {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(diff) { line in diffRow(line) }
            }
        } else if request.kind == .plan {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(planLines.enumerated()), id: \.offset) { _, line in
                    if line.hasPrefix("#") {
                        Text(line.trimmingCharacters(in: CharacterSet(charactersIn: "# ")))
                            .font(.ui(12, weight: .bold)).foregroundStyle(.white)
                            .padding(.top, 3)
                    } else {
                        Text(RaiAssistantPanel.rich(line)).font(.ui(11.5)).foregroundStyle(.white.opacity(0.88))
                    }
                }
            }
            .textSelection(.enabled)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(mainText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.92))
                    .textSelection(.enabled)
                if let detail = request.detail, !detail.isEmpty, request.rawTool == "Bash" {
                    Text(detail).font(.ui(10.5)).foregroundStyle(.white.opacity(0.55))
                }
            }
        }
    }

    private var planLines: [String] {
        (request.toolInput["plan"] as? String ?? request.summary)
            .components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// Lệnh Bash nguyên văn; tool khác thì JSON gọn của input.
    private var mainText: String {
        if request.rawTool == "Bash" { return request.toolInput["command"] as? String ?? request.summary }
        guard let data = try? JSONSerialization.data(withJSONObject: request.toolInput, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return request.summary }
        return String(text.prefix(6000))
    }

    private func diffRow(_ line: ClaudeDiffLine) -> some View {
        let (mark, color, fill): (String, Color, Color) = switch line.kind {
        case .add: ("+", Color(red: 0.55, green: 0.9, blue: 0.6), Color.green.opacity(0.13))
        case .remove: ("−", Color(red: 1, green: 0.55, blue: 0.52), Color.red.opacity(0.13))
        case .context: (" ", .white.opacity(0.6), .clear)
        case .gap: ("", .white.opacity(0.35), .clear)
        case .header: ("", claude, .clear)
        }
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(mark).frame(width: 8, alignment: .center)
            Text(line.text.isEmpty ? " " : line.text)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .font(line.kind == .header ? .ui(10.5, weight: .semibold) : .system(size: 10.5, design: .monospaced))
        .italic(line.kind == .gap)
        .foregroundStyle(color)
        .padding(.vertical, 0.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill)
    }
}

// MARK: - Nền cho thẻ cao (câu hỏi, chi tiết) theo giao diện

extension View {
    func claudeTallBackground() -> some View {
        background {
            if Theme.isCassette { Corkboard().padding(.horizontal, 10).padding(.bottom, 6) }
            if Theme.isPixel { PixelDialogFrame().padding(.horizontal, 10).padding(.bottom, 6) }
            if Theme.isVanGogh {
                RoundedRectangle(cornerRadius: 14).fill(VG.night.opacity(0.72))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(VG.yellow.opacity(0.5), lineWidth: 1.2))
                    .padding(.horizontal, 10).padding(.bottom, 6)
            }
        }
    }
}
