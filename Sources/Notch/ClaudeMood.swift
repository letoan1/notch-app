import Combine
import Foundation

/// Gộp hook Claude Code / Codex thành một tâm trạng cho mèo trên bàn phím: đang nghĩ, đang chờ bạn, rảnh.
/// Chỉ chạy theo sự kiện; một timer một lần để bỏ phiên chết (không có Stop) sau `staleAfter`.
@MainActor
final class ClaudeMood: ObservableObject {
    enum Mood: Equatable { case idle, thinking, needsYou }

    static let shared = ClaudeMood()
    /// Phiên im lặng lâu hơn mức này (Claude Code bị kill, mất hook Stop) thì thôi coi là đang chạy.
    static let staleAfter: TimeInterval = 15 * 60

    @Published private(set) var mood: Mood = .idle
    /// Một lượt vừa xong (Stop): mèo ăn mừng.
    let finished = PassthroughSubject<Void, Never>()

    private var working: [String: Date] = [:]
    private var noticed: Set<String> = []
    private var permissionSessions: Set<String> = []
    private var staleTimer: Timer?

    private init() {}

    func hookEvent(_ event: String, _ obj: [String: Any]) {
        let session = obj["session_id"] as? String ?? ""
        guard !session.isEmpty else { return }
        switch event {
        case "UserPromptSubmit", "PostToolUse", "PostToolUseFailure":
            working[session] = Date()
            noticed.remove(session)
        case "Notification":
            // idle_prompt: Claude Code đã xong và đang chờ câu mới, không phải "cần bạn" gấp.
            let type = obj["notification_type"] as? String ?? ""
            if type != "idle_prompt" && type != "auth_success" { noticed.insert(session) }
        case "Stop":
            noticed.remove(session)
            if working.removeValue(forKey: session) != nil { finished.send() }
        case "SessionEnd":
            noticed.remove(session)
            working.removeValue(forKey: session)
        default:
            return
        }
        update()
    }

    /// Phiên đang có thẻ xin quyền / câu hỏi chờ trả lời (PermissionCenter gọi mỗi khi danh sách đổi).
    func setWaiting(_ sessions: Set<String>) {
        guard sessions != permissionSessions else { return }
        for session in sessions.subtracting(permissionSessions) { working[session] = Date() }
        permissionSessions = sessions
        update()
    }

    private func update() {
        let now = Date()
        working = working.filter { now.timeIntervalSince($0.value) < Self.staleAfter }
        noticed.formIntersection(Set(working.keys).union(permissionSessions))
        let next: Mood = !permissionSessions.isEmpty || !noticed.isEmpty ? .needsYou
            : working.isEmpty ? .idle : .thinking
        if next != mood { mood = next }
        scheduleStaleCheck()
    }

    private func scheduleStaleCheck() {
        staleTimer?.invalidate()
        staleTimer = nil
        guard let oldest = working.values.min() else { return }
        let timer = Timer(fire: oldest.addingTimeInterval(Self.staleAfter + 1), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        timer.tolerance = 30
        staleTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
}
