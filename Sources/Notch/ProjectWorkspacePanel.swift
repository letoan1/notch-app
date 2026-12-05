import SwiftUI

struct ProjectWorkspacePanel: View {
    @ObservedObject private var workspaces = ProjectWorkspaces.shared
    private var searchFocused = FocusState<Bool>()
    private var palette: HeaderPalette { .current }

    var body: some View {
        HStack(spacing: 14) {
            sidebar.frame(width: 180)
            Rectangle().fill(palette.border).frame(width: 1)
            Group {
                if let draft = workspaces.draft {
                    ProjectWorkspaceForm(draft: binding(for: draft))
                } else if let project = workspaces.selected {
                    details(project)
                } else {
                    emptyState
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 18)
        .padding(.top, 5)
        .padding(.bottom, 13)
        .foregroundStyle(palette.text)
        .onAppear { focusSearch() }
        .onChange(of: workspaces.draft?.id) { _, id in
            if id == nil { focusSearch() }
        }
    }

    private func focusSearch() {
        DispatchQueue.main.async { [searchFocused] in searchFocused.wrappedValue = true }
    }

    private func binding(for draft: ProjectWorkspaces.Draft) -> Binding<ProjectWorkspaces.Draft> {
        // SwiftUI còn đọc ô nhập khi màn sửa đang biến mất.
        Binding {
            guard let current = workspaces.draft, current.id == draft.id else { return draft }
            return current
        } set: { updated in
            guard workspaces.draft?.id == draft.id else { return }
            workspaces.draft = updated
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ThemedIcon(symbol: "magnifyingglass")
                    .font(.ui(11, weight: .semibold))
                    .foregroundStyle(palette.secondary)
                let title = L("Tìm dự án", "Find a project")
                TextField(title, text: $workspaces.query, prompt: Text(title).foregroundStyle(palette.secondary))
                    .textFieldStyle(.plain)
                    .font(.ui(12))
                    .focused(searchFocused.projectedValue)
                    .disabled(workspaces.draft != nil)
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(palette.fill, in: RoundedRectangle(cornerRadius: palette.radius))
            .overlay(RoundedRectangle(cornerRadius: palette.radius).stroke(
                searchFocused.wrappedValue ? palette.secondary : palette.border))

            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(workspaces.matches) { project in
                            projectRow(project).id(project.id)
                        }
                    }
                }
                .onChange(of: workspaces.selection) { _, id in
                    if let id { scroll.scrollTo(id) }
                }
            }
            Text(workspaces.draft != nil
                 ? L("Tab Đổi ô   ↩︎ Lưu", "Tab Next field   ↩︎ Save")
                 : L("↑ ↓ Dự án   Tab Chọn nút   ↩︎ Mở", "↑ ↓ Projects   Tab Action   ↩︎ Open"))
                .font(.ui(10))
                .foregroundStyle(palette.secondary)
        }
    }

    private func projectRow(_ project: ProjectWorkspaces.Project) -> some View {
        let isSelected = project.id == workspaces.selection
        return Button {
            workspaces.select(project.id)
            focusSearch()
        } label: {
            HStack(spacing: 7) {
                ThemedIcon(symbol: isSelected ? "folder.fill" : "folder")
                    .font(.ui(11, weight: .semibold))
                Text(project.name).font(.ui(12, weight: isSelected ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 0)
                if project.task != nil || project.taskLink != nil {
                    ThemedIcon(symbol: "pin.fill").font(.ui(9)).foregroundStyle(palette.secondary)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 27)
            .background(isSelected ? palette.track : .clear, in: RoundedRectangle(cornerRadius: palette.radius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .disabled(workspaces.draft != nil)
        .help(project.folder.path)
        .roostContextMenu {
            [.item(L("Gỡ khỏi Bàn làm việc", "Remove from workspaces"), symbol: "minus.circle", destructive: true) {
                workspaces.remove(project.id)
            }]
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 7) {
            ThemedIcon(symbol: "folder.badge.plus").font(.ui(24)).foregroundStyle(palette.secondary)
            Text(workspaces.projects.isEmpty ? L("Kéo thư mục lên notch", "Drop a folder onto the notch")
                 : L("Không thấy dự án phù hợp", "No matching projects"))
                .font(.ui(15, weight: .semibold))
            if workspaces.projects.isEmpty {
                Text(L("Roost dùng tên thư mục để tạo bàn làm việc.",
                       "Roost uses the folder name to create a workspace."))
                    .font(.ui(11))
                    .foregroundStyle(palette.secondary)
            }
        }
        .padding(.top, 14)
    }

    private func details(_ project: ProjectWorkspaces.Project) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(project.name).font(.ui(16, weight: .semibold)).lineLimit(1)
                    Text((project.folder.path as NSString).abbreviatingWithTildeInPath)
                        .font(.ui(10)).foregroundStyle(palette.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 8)
                Button { workspaces.edit() } label: {
                    ThemedIcon(symbol: "pencil").font(.ui(12, weight: .semibold)).frame(width: 26, height: 26)
                        .background(palette.fill, in: RoundedRectangle(cornerRadius: palette.radius))
                }
                .buttonStyle(.plain)
                .help(L("Sửa dự án (⌘E)", "Edit project (⌘E)"))
                .accessibilityLabel(L("Sửa dự án", "Edit project"))
            }

            HStack(spacing: 5) {
                launchButton(.editor, symbol: "chevron.left.forwardslash.chevron.right", key: "1")
                launchButton(.terminal, symbol: "terminal", key: "2")
                launchButton(.link, symbol: "link", key: "3")
            }

            HStack(alignment: .top, spacing: 7) {
                ThemedIcon(symbol: "pin.fill").font(.ui(11)).foregroundStyle(palette.secondary)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Đang làm", "In progress")).font(.ui(10, weight: .semibold))
                        .foregroundStyle(palette.secondary)
                    if let note = project.task {
                        Text(note).font(.ui(12)).lineLimit(3)
                    } else if let url = project.taskLink {
                        Text(url.host ?? url.absoluteString).font(.ui(12)).lineLimit(1)
                    } else {
                        Button(L("Ghim một việc…", "Pin a task…")) { workspaces.edit(field: .task) }
                            .font(.ui(12, weight: .semibold)).buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 4)
                if project.taskLink != nil {
                    launchButton(.task, symbol: "arrow.up.right", key: "4")
                        .fixedSize()
                }
            }
            .padding(8)
            .background(palette.fill, in: RoundedRectangle(cornerRadius: palette.radius))

            if let message = workspaces.message {
                Text(message).font(.ui(11)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func launchButton(_ destination: ProjectWorkspaces.Destination, symbol: String, key: String) -> some View {
        let focused = workspaces.keyboardDestination == destination
        let title: String
        switch destination {
        case .link: title = L("Link", "Link")
        case .task: title = L("Mở", "Open")
        default: title = destination.title
        }
        return Button { workspaces.open(destination) } label: {
            HStack(spacing: 4) {
                ThemedIcon(symbol: symbol)
                Text(title).lineLimit(1)
                Spacer(minLength: 1)
                Text("⌘\(key)").foregroundStyle(palette.secondary)
            }
            .font(.ui(10, weight: .semibold))
            .padding(.horizontal, 6)
            .frame(height: 27)
            .background(focused ? palette.track : palette.fill,
                        in: RoundedRectangle(cornerRadius: palette.radius))
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: palette.radius).stroke(palette.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(focused ? .isSelected : [])
        .help(destination.title)
        .disabled(workspaces.launching)
    }
}

private struct ProjectWorkspaceForm: View {
    private typealias Field = ProjectWorkspaces.DraftField

    @Binding var draft: ProjectWorkspaces.Draft
    @ObservedObject private var workspaces = ProjectWorkspaces.shared
    private var focused = FocusState<Field?>()
    private var palette: HeaderPalette { .current }
    private var inputShape: RoundedRectangle { RoundedRectangle(cornerRadius: palette.radius) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                field(L("Tên dự án", "Project name"), text: $draft.name, id: .name)
                RoostMenuButton(key: "projects.editor", items: editorItems) {
                    HStack(spacing: 4) {
                        Text(ProjectWorkspaces.editorName(draft.editorID)).lineLimit(1)
                        ThemedIcon(symbol: "chevron.down").font(.ui(9))
                    }
                    .font(.ui(11, weight: .semibold))
                    .padding(.horizontal, 8)
                    .frame(height: 27)
                    .background(palette.track.opacity(0.3), in: inputShape)
                    .overlay { inputShape.strokeBorder(palette.border).allowsHitTesting(false) }
                }
                .help(L("Chọn editor", "Choose editor"))
            }
            field(L("Link dự án", "Project link"), text: $draft.link, id: .link, hint: "https://…")
            field(L("Việc đang làm", "Current task"), text: $draft.task, id: .task,
                  hint: L("Nhập việc cần ghim", "Enter a task"))
            field(L("Link của việc đang làm", "Current task link"), text: $draft.taskLink, id: .taskLink, hint: "https://…")

            if let message = workspaces.message {
                Text(message).font(.ui(10)).lineLimit(2)
            }

            HStack(spacing: 12) {
                Button(L("Huỷ", "Cancel")) { workspaces.cancelEdit() }.foregroundStyle(palette.secondary)
                Button(L("Lưu ↩︎", "Save ↩︎")) { workspaces.saveEdit() }
            }
            .font(.ui(11, weight: .semibold))
            .buttonStyle(.plain)
        }
        .onAppear {
            DispatchQueue.main.async { [focused, workspaces] in focused.wrappedValue = workspaces.draftField }
        }
        .onChange(of: workspaces.draftField) { _, field in
            if focused.wrappedValue != field { focused.wrappedValue = field }
        }
        .onChange(of: focused.wrappedValue) { _, field in
            if let field { workspaces.focusDraftField(field) }
        }
    }

    private func field(_ title: String, text: Binding<String>, id: Field, hint: String? = nil) -> some View {
        let active = focused.wrappedValue == id
        return HStack(spacing: 7) {
            Text(title).font(.ui(10)).foregroundStyle(palette.secondary)
                .frame(width: 100, height: 27, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { focused.wrappedValue = id }
                .accessibilityHidden(true)
            TextField("", text: text, prompt: Text(hint ?? title).foregroundStyle(palette.secondary))
                .textFieldStyle(.plain)
                .font(.ui(12))
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 27, alignment: .leading)
                .background {
                    inputShape.fill(palette.track.opacity(active ? 0.52 : 0.3))
                        .onTapGesture { focused.wrappedValue = id }
                }
                .overlay {
                    inputShape.strokeBorder(active ? palette.secondary : palette.border)
                        .allowsHitTesting(false)
                }
                .focused(focused.projectedValue, equals: id)
                .accessibilityLabel(title)
        }
        .padding(.horizontal, 8)
    }

    private func editorItems() -> [RoostMenuItem] {
        let editors = workspaces.installedEditors
        guard !editors.isEmpty else { return [.header(L("Chưa tìm thấy editor", "No supported editor found"))] }
        return editors.map { editor in
            .item(editor.name, symbol: draft.editorID == editor.id ? "checkmark" : nil) { draft.editorID = editor.id }
        }
    }
}
