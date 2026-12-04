import Foundation

struct TeamMention: Identifiable, Equatable {
    let id: String
    let handle: String
    static let rai = TeamMention(id: "rai", handle: "Rái")

    static func folded(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "vi"))
    }

    /// Handles form a single token so names containing spaces can be completed and edited.
    static func choices(_ members: [(id: String, name: String)]) -> [Self] {
        let named = members.map { member in
            let words = member.name.components(separatedBy: CharacterSet.alphanumerics.union(.nonBaseCharacters).inverted)
            let handle = words.filter { !$0.isEmpty }.joined(separator: "_")
            return Self(id: member.id, handle: handle.isEmpty ? "Mac" : handle)
        }
        let groups = Dictionary(grouping: named + [.rai]) { folded($0.handle) }
        return [.rai] + named.map {
            guard (groups[folded($0.handle)]?.count ?? 0) > 1 else { return $0 }
            return Self(id: $0.id, handle: $0.handle + "#" + $0.id)
        }
    }

    static func matches(in text: String) -> [(handle: String, range: Range<String.Index>)] {
        let whole = NSRange(text.startIndex..., in: text)
        return pattern.matches(in: text, range: whole).compactMap {
            guard let range = Range($0.range, in: text) else { return nil }
            return (String(text[range].dropFirst()), range)
        }
    }

    private static let pattern = try! NSRegularExpression(pattern: #"(?<![\w@])@[\w#]*"#)
}
