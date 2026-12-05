import AppKit
import Combine

@MainActor
final class ProjectWorkspaces: ObservableObject {
    struct Project: Codable, Identifiable {
        let id: UUID
        var name: String
        var folder: URL
        var bookmark: Data?
        var editorID: String?
        var link: URL?
        var task: String?
        var taskLink: URL?

        var currentFolder: URL {
            guard let bookmark else { return folder }
            var stale = false
            return (try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
                             relativeTo: nil, bookmarkDataIsStale: &stale)) ?? folder
        }
    }

    struct Editor: Identifiable {
        let id: String
        let name: String
    }

    struct Draft {
        let id: UUID
        var name: String
        var editorID: String?
        var link: String
        var task: String
        var taskLink: String

        init(_ project: Project) {
            id = project.id
            name = project.name
            editorID = project.editorID
            link = project.link?.absoluteString ?? ""
            task = project.task ?? ""
            taskLink = project.taskLink?.absoluteString ?? ""
        }
    }

    enum Destination {
        case editor, terminal, link, task

        var title: String {
            switch self {
            case .editor: return L("Editor", "Editor")
            case .terminal: return "Terminal"
            case .link: return L("Link dự án", "Project link")
            case .task: return L("Mở việc đang làm", "Open current task")
            }
        }
    }

    enum DraftField: Int, CaseIterable {
        case name, link, task, taskLink
    }

    static let shared = ProjectWorkspaces()
    static let shortcut = "⌃⌥P"
    private static let key = "projects.workspaces.v1"
    private static let editors = [
        Editor(id: "com.microsoft.VSCode", name: "Visual Studio Code"),
        Editor(id: "com.todesktop.230313mzl4w4u92", name: "Cursor"),
        Editor(id: "dev.zed.Zed", name: "Zed"),
        Editor(id: "com.exafunction.windsurf", name: "Windsurf"),
        Editor(id: "com.sublimetext.4", name: "Sublime Text"),
        Editor(id: "com.panic.Nova", name: "Nova"),
        Editor(id: "com.apple.dt.Xcode", name: "Xcode"),
    ]

    @Published private(set) var projects: [Project]
    @Published private(set) var panelOpen = false
    @Published var query = "" {
        didSet {
            guard !matches.contains(where: { $0.id == selection }) else { return }
            selection = matches.first?.id
            keyboardDestination = .editor
        }
    }
    @Published private(set) var selection: UUID?
    @Published private(set) var keyboardDestination: Destination = .editor
    @Published var draft: Draft?
    @Published private(set) var draftField: DraftField = .name
    @Published private(set) var message: String?
    @Published private(set) var launching = false

    var toggleInNotch: (() -> Void)?
    var showInNotch: (() -> Void)?
    var dismissInNotch: (() -> Void)?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        projects = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([Project].self, from: $0) } ?? []
    }

    var matches: [Project] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !search.isEmpty else { return projects }
        return projects.filter {
            $0.name.localizedStandardContains(search) || $0.folder.path.localizedStandardContains(search)
        }
    }

    var selected: Project? { projects.first { $0.id == selection } }

    var installedEditors: [Editor] {
        Self.editors.filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.id) != nil }
    }

    static func editorName(_ id: String?) -> String {
        guard let id else { return L("Chọn editor", "Choose editor") }
        return editors.first { $0.id == id }?.name ?? id
    }

    func present() {
        panelOpen = true
        if selection == nil { selection = matches.first?.id }
    }

    func close() {
        guard panelOpen else { return }
        panelOpen = false
        // Giữ bản nháp nếu người dùng tạm chuyển app để lấy link.
        guard draft == nil else { return }
        query = ""
        selection = projects.first?.id
        keyboardDestination = .editor
        message = nil
    }

    nonisolated static func isProjectFolder(_ url: URL) -> Bool {
        guard url.isFileURL,
              let values = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        else { return false }
        return values.isDirectory == true && values.isPackage != true
    }

    func addFolders(_ folders: [URL]) {
        var updated = projects
        var firstID: UUID?
        let defaultEditor = installedEditors.first?.id
        for url in folders where Self.isProjectFolder(url) {
            let folder = url.standardizedFileURL.resolvingSymlinksInPath()
            if let existing = updated.first(where: { $0.currentFolder.standardizedFileURL == folder }) {
                if firstID == nil { firstID = existing.id }
                continue
            }
            let project = Project(id: UUID(), name: folder.lastPathComponent.isEmpty ? folder.path : folder.lastPathComponent,
                                  folder: folder, bookmark: Self.bookmark(for: folder), editorID: defaultEditor)
            updated.insert(project, at: 0)
            if firstID == nil { firstID = project.id }
        }
        guard let firstID else { return }
        commit(updated)
        query = ""
        select(firstID)
        showInNotch?()
    }

    func select(_ id: UUID) {
        guard projects.contains(where: { $0.id == id }) else { return }
        if selection != id { keyboardDestination = .editor }
        selection = id
        draft = nil
        message = nil
    }

    func moveSelection(_ delta: Int) {
        let rows = matches
        guard !rows.isEmpty else { return }
        let index = rows.firstIndex { $0.id == selection } ?? (delta > 0 ? -1 : rows.count)
        select(rows[min(max(index + delta, 0), rows.count - 1)].id)
    }

    func moveDestination(backwards: Bool) {
        guard let selected else { return }
        let destinations: [Destination] = selected.taskLink == nil
            ? [.editor, .terminal, .link] : [.editor, .terminal, .link, .task]
        let index = destinations.firstIndex(of: keyboardDestination) ?? 0
        let offset = backwards ? -1 : 1
        keyboardDestination = destinations[(index + offset + destinations.count) % destinations.count]
    }

    func edit(field: DraftField = .name) {
        guard let selected else { return }
        message = nil
        focusDraftField(field)
        draft = Draft(selected)
    }

    func focusDraftField(_ field: DraftField) {
        if draftField != field { draftField = field }
    }

    func moveDraftFocus(backwards: Bool) {
        let fields = DraftField.allCases
        let next = draftField.rawValue + (backwards ? -1 : 1)
        focusDraftField(fields[(next + fields.count) % fields.count])
    }

    func cancelEdit() {
        draft = nil
        message = nil
    }

    func saveEdit() {
        guard let draft, let index = projects.firstIndex(where: { $0.id == draft.id }) else { return }
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            message = L("Nhập tên dự án.", "Enter a project name.")
            return
        }
        let link = Self.webURL(draft.link)
        let taskLink = Self.webURL(draft.taskLink)
        guard draft.link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || link != nil,
              draft.taskLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || taskLink != nil else {
            message = L("Nhập link bắt đầu bằng https:// hoặc http://.", "Enter a link starting with https:// or http://.")
            return
        }
        let task = draft.task.trimmingCharacters(in: .whitespacesAndNewlines)
        var updated = projects
        updated[index].name = name
        updated[index].editorID = draft.editorID
        updated[index].link = link
        updated[index].task = task.isEmpty ? nil : task
        updated[index].taskLink = taskLink
        commit(updated)
        query = ""
        keyboardDestination = .editor
        select(draft.id)
    }

    func remove(_ id: UUID) {
        commit(projects.filter { $0.id != id })
        selection = matches.first?.id
        keyboardDestination = .editor
        cancelEdit()
    }

    func open(_ destination: Destination) {
        guard var project = selected, !launching else { return }
        message = nil
        switch destination {
        case .link, .task:
            guard let url = destination == .link ? project.link : project.taskLink else {
                edit(field: destination == .link ? .link : .taskLink)
                return
            }
            completeOpen(NSWorkspace.shared.open(url), project: project)
        case .editor, .terminal:
            let folder = project.currentFolder
            guard Self.isProjectFolder(folder) else {
                message = L("Không tìm thấy thư mục dự án. Hãy kiểm tra ổ đĩa rồi thử lại.",
                            "The project folder is unavailable. Check the drive and try again.")
                return
            }
            let appID = destination == .terminal ? "com.apple.Terminal" : project.editorID
            guard let appID, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: appID) else {
                if destination == .editor {
                    edit()
                    message = L("Chọn một editor đã cài.", "Choose an installed editor.")
                } else {
                    message = L("Không tìm thấy Terminal.", "Terminal couldn't be found.")
                }
                return
            }
            if folder != project.folder {
                project.folder = folder
                project.bookmark = Self.bookmark(for: folder)
            }
            launching = true
            let openedProject = project
            NSWorkspace.shared.open([folder], withApplicationAt: app, configuration: .init()) { [weak self] _, error in
                let succeeded = error == nil
                Task { @MainActor in self?.completeOpen(succeeded, project: openedProject) }
            }
        }
    }

    private func completeOpen(_ succeeded: Bool, project: Project) {
        launching = false
        guard succeeded else {
            message = L("Không mở được mục này. Hãy thử lại.", "Couldn't open this item. Try again.")
            return
        }
        if var current = projects.first(where: { $0.id == project.id }) {
            current.folder = project.folder
            current.bookmark = project.bookmark
            commit([current] + projects.filter { $0.id != project.id })
        }
        if selection == project.id, draft == nil { dismissInNotch?() }
    }

    private func commit(_ updated: [Project]) {
        guard let data = try? JSONEncoder().encode(updated) else { return }
        defaults.set(data, forKey: Self.key)
        projects = updated
    }

    private static func bookmark(for folder: URL) -> Data? {
        try? folder.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    private static func webURL(_ string: String) -> URL? {
        let input = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: input), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), let host = url.host, !host.isEmpty else { return nil }
        return url
    }
}
