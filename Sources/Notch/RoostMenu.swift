import AppKit
import SwiftUI

// Menu tự vẽ thay NSMenu / Menu / contextMenu của macOS: cửa sổ nổi riêng (ra được ngoài notch),
// vẽ theo giao diện đang dùng, hoặc theo sáng / tối của hệ thống trong cửa sổ Cài đặt.

/// Một mục của menu Roost.
struct RoostMenuItem: Identifiable {
    enum Kind {
        case action(() -> Void)
        case header
        case separator
        case submenu([RoostMenuItem])
        case chips([Chip], perRow: Int)
    }

    /// Nút nhỏ trong một hàng nút (mốc thời gian, icon).
    struct Chip: Identifiable {
        let id = UUID()
        var title = ""
        var symbol: String?
        var on = false
        let action: () -> Void
    }

    let id = UUID()
    var title = ""
    var kind: Kind
    var symbol: String?
    var image: NSImage?
    var checked = false
    var enabled = true
    var destructive = false

    static func item(_ title: String, symbol: String? = nil, image: NSImage? = nil, checked: Bool = false,
                     enabled: Bool = true, destructive: Bool = false, _ action: @escaping () -> Void) -> Self {
        .init(title: title, kind: .action(action), symbol: symbol, image: image,
              checked: checked, enabled: enabled, destructive: destructive)
    }
    static func header(_ title: String, symbol: String? = nil) -> Self { .init(title: title, kind: .header, symbol: symbol) }
    static var separator: Self { .init(kind: .separator) }
    static func submenu(_ title: String, symbol: String? = nil, _ items: [RoostMenuItem]) -> Self {
        .init(title: title, kind: .submenu(items), symbol: symbol, enabled: !items.isEmpty)
    }
    static func chips(_ chips: [Chip], perRow: Int = 3) -> Self { .init(kind: .chips(chips, perRow: perRow)) }
}

/// `.notch`: theo giao diện của notch. `.window`: theo sáng / tối hệ thống (cửa sổ Cài đặt).
enum RoostMenuStyle { case notch, window }

// MARK: - Điều khiển

@MainActor
final class RoostMenu: ObservableObject {
    static let shared = RoostMenu()

    private var panel: RoostMenuPanel?
    private var monitors: [Any] = []
    @Published private(set) var key: String?
    private var style: RoostMenuStyle = .notch
    private var lastClosed: (key: String, at: Date)?
    /// Góc trên-trái của menu (toạ độ màn hình), giữ cố định khi menu đổi cỡ.
    private var topLeft: NSPoint = .zero
    private var anchorBottom: CGFloat?

    var isOpen: Bool { panel != nil }
    var isNotchMenuOpen: Bool { panel != nil && style == .notch }

    /// Hiện menu. `anchor`: khung nút (toạ độ màn hình) để thả menu ngay dưới; nil = tại con trỏ.
    /// `key`: bấm lại đúng nút đang mở menu thì chỉ đóng, không mở lại.
    func show(_ items: [RoostMenuItem], key: String? = nil, style: RoostMenuStyle = .notch, anchor: NSRect? = nil) {
        show(key: key, style: style, anchor: anchor) { close, resized in
            RoostMenuView(items: items, style: style, close: close, resized: resized)
        }
    }

    func show<Content: View>(key: String?, style: RoostMenuStyle = .notch, anchor: NSRect?,
                             content: (@escaping () -> Void, @escaping (CGSize) -> Void) -> Content) {
        if let key, let last = lastClosed, last.key == key, Date().timeIntervalSince(last.at) < 0.5 {
            lastClosed = nil
            return
        }
        close()
        lastClosed = nil
        self.key = key
        self.style = style
        let mouse = NSEvent.mouseLocation
        if let anchor {
            topLeft = NSPoint(x: anchor.minX - RoostMenuView.margin, y: anchor.minY - 4 + RoostMenuView.margin)
            anchorBottom = anchor.maxY
        } else {
            topLeft = NSPoint(x: mouse.x - RoostMenuView.margin + 2, y: mouse.y - 2 + RoostMenuView.margin)
            anchorBottom = mouse.y
        }
        let panel = RoostMenuPanel()
        let view = content({ [weak self] in self?.close() }, { [weak self] size in self?.place(size) })
        let host = FirstMouseHostingView(rootView: view)
        host.sizingOptions = []
        panel.contentView = host
        self.panel = panel
        place(host.fittingSize)
        panel.orderFrontRegardless()
        watchClicks(anchor: anchor)
    }

    func close() {
        guard let panel else { return }
        lastClosed = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        panel.orderOut(nil)
        panel.contentView = nil
        self.panel = nil
        key = nil
    }

    /// Đặt cửa sổ theo cỡ nội dung: giữ góc trên-trái, kẹp trong màn hình, hết chỗ phía dưới thì lật lên trên.
    private func place(_ size: CGSize) {
        guard let panel, size.width > 0, size.height > 0 else { return }
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: topLeft.x + RoostMenuView.margin, y: topLeft.y - RoostMenuView.margin)) }
            ?? NSScreen.main
        let bounds = screen?.frame ?? .zero
        var origin = NSPoint(x: topLeft.x, y: topLeft.y - size.height)
        if origin.y < bounds.minY + 4, let top = anchorBottom {
            origin.y = min(top + 4 - RoostMenuView.margin, bounds.maxY - size.height)
        }
        origin.x = min(max(origin.x, bounds.minX), bounds.maxX - size.width)
        origin.y = max(origin.y, bounds.minY)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    /// Bấm ra ngoài menu (trong Roost hoặc app khác), hay bấm Esc: đóng.
    private func watchClicks(anchor: NSRect?) {
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask.union(.keyDown), handler: { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, let panel = self.panel else { return event }
                if event.type == .keyDown {
                    if event.keyCode == 53 { self.close(); return nil }
                    return event
                }
                if event.window !== panel {
                    let key = self.key
                    self.close()
                    if let key, anchor?.contains(NSEvent.mouseLocation) == true {
                        self.lastClosed = (key, Date())
                    }
                }
                return event
            }
        }) { monitors.append(local) }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }) { monitors.append(global) }
    }
}

private final class RoostMenuPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

// MARK: - Gắn vào view

/// Đọc khung của view trên màn hình (để thả menu ngay dưới nút).
final class MenuAnchor {
    weak var view: NSView?
    var screenFrame: NSRect? {
        guard let view, let window = view.window else { return nil }
        return window.convertToScreen(view.convert(view.bounds, to: nil))
    }
}

struct MenuAnchorReader: NSViewRepresentable {
    let anchor: MenuAnchor
    func makeNSView(context: Context) -> NSView {
        let v = PassThroughView()
        anchor.view = v
        return v
    }
    func updateNSView(_ view: NSView, context: Context) { anchor.view = view }

    final class PassThroughView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

/// Nút mở menu Roost thả xuống ngay dưới nhãn.
struct RoostMenuButton<Label: View>: View {
    let key: String
    var style: RoostMenuStyle = .notch
    let items: () -> [RoostMenuItem]
    let label: Label
    private let anchor = State(initialValue: MenuAnchor())

    init(key: String, style: RoostMenuStyle = .notch, items: @escaping () -> [RoostMenuItem], @ViewBuilder label: () -> Label) {
        self.key = key
        self.style = style
        self.items = items
        self.label = label()
    }

    var body: some View {
        Button {
            RoostMenu.shared.show(items(), key: key, style: style, anchor: anchor.wrappedValue.screenFrame)
        } label: { label }
        .buttonStyle(.plain)
        .background(MenuAnchorReader(anchor: anchor.wrappedValue))
    }
}

extension View {
    /// Menu chuột phải kiểu Roost (thay `.contextMenu`). Click trái đi xuyên qua.
    func roostContextMenu(style: RoostMenuStyle = .notch, _ items: @escaping () -> [RoostMenuItem]) -> some View {
        overlay { RightClickCatcher { _ in RoostMenu.shared.show(items(), style: style) } }
    }
}

// MARK: - Giao diện

/// Màu, font, nền theo giao diện.
private struct MenuLook {
    let style: RoostMenuStyle
    let theme: Theme

    var window: Bool { style == .window }
    var pixel: Bool { !window && theme == .pixel }
    var cassette: Bool { !window && theme == .cassette }
    var vg: Bool { !window && theme == .vangogh }
    var f1: Bool { theme == .f1 }

    var rowHeight: CGFloat { cassette ? 25 : window ? 26 : pixel ? 24 : 28 }

    func font(_ size: CGFloat = 12.5, weight: Font.Weight = .medium) -> Font {
        if window { return .system(size: size, weight: weight) }
        if cassette { return .hand(size + 2.5) }
        if pixel { return .custom("VT323", size: size * 1.4) }
        return .ui(size, weight: weight)
    }

    var text: Color {
        if window { return .primary }
        if cassette { return CassettePalette.ink }
        if vg { return VG.cream }
        if pixel { return PixelPalette.border }
        return .white.opacity(0.92)
    }
    var dim: Color {
        if window { return .secondary }
        if cassette { return CassettePalette.ink.opacity(0.5) }
        if vg { return VG.muted.opacity(0.8) }
        if pixel { return PixelPalette.dim }
        return .white.opacity(0.42)
    }
    var hoverText: Color {
        if window { return .white }
        if cassette { return CassettePalette.ink }
        if vg { return VG.ink }
        return .white
    }
    var accent: Color {
        if window { return SUI.accent }
        if theme == .f1 { return Racing.accent }
        if cassette { return CassettePalette.marker }
        if vg { return VG.yellow }
        if pixel { return PixelPalette.pink }
        return Color(red: 1, green: 0.72, blue: 0.3)
    }
    var danger: Color {
        if cassette { return CassettePalette.marker }
        if vg { return Color(red: 1, green: 0.55, blue: 0.45) }
        if pixel { return PixelPalette.pink }
        return Color(red: 1, green: 0.42, blue: 0.4)
    }

    @ViewBuilder func hover() -> some View {
        if window {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(SUI.accent)
        } else if theme == .f1 {
            RoundedRectangle(cornerRadius: 4).fill(Racing.accent.opacity(0.28))
                .overlay(alignment: .leading) { Rectangle().fill(Racing.accent).frame(width: 3) }
        } else if cassette {
            // vệt bút dạ quang
            RoundedRectangle(cornerRadius: 3).fill(CassettePalette.band.opacity(0.55))
                .padding(.vertical, 2).rotationEffect(.degrees(-0.8))
        } else if vg {
            RoundedRectangle(cornerRadius: 7).fill(VG.yellow)
                .overlay(BrushDaubs(color: VG.yellow2, seed: 3).clipShape(RoundedRectangle(cornerRadius: 7)))
        } else if pixel {
            Color(red: 0.18, green: 0.48, blue: 1)
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.11))
        }
    }

    @ViewBuilder func separator() -> some View {
        if cassette {
            Line().stroke(CassettePalette.ink.opacity(0.35), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                .frame(height: 1).padding(.vertical, 5).padding(.horizontal, 6)
        } else if vg {
            Rectangle().fill(VG.cream.opacity(0.22)).frame(height: 1).padding(.vertical, 5).padding(.horizontal, 8)
        } else if pixel {
            Rectangle().fill(PixelPalette.shadow).frame(height: 3).padding(.vertical, 4).padding(.horizontal, 4)
        } else {
            Rectangle().fill(window ? Color.primary.opacity(0.1) : .white.opacity(0.09))
                .frame(height: 1).padding(.vertical, 5).padding(.horizontal, 10)
        }
    }

    @ViewBuilder func chrome() -> some View {
        if window {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.regularMaterial)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
                .shadow(color: .black.opacity(0.22), radius: 12, y: 5)
        } else if theme == .f1 {
            RoundedRectangle(cornerRadius: 8).fill(Racing.graphite)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Racing.accent.opacity(0.48)))
                .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
        } else if vg {
            RoundedRectangle(cornerRadius: 12).fill(VG.night.opacity(0.97))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(VG.yellow, lineWidth: 1.6))
                .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
        } else if cassette {
            // tờ giấy note + mẩu băng dính phía trên
            RoundedRectangle(cornerRadius: 3).fill(CassettePalette.label)
                .shadow(color: .black.opacity(0.45), radius: 5, x: 2, y: 4)
                .overlay(alignment: .top) {
                    Rectangle().fill(CassettePalette.note.opacity(0.75))
                        .frame(width: 54, height: 13)
                        .rotationEffect(.degrees(-4))
                        .offset(y: -6)
                }
        } else if pixel {
            Color(red: 0.08, green: 0.07, blue: 0.16)
                .overlay(Rectangle().strokeBorder(PixelPalette.border, lineWidth: 3))
                .background(Rectangle().fill(PixelPalette.shadow).offset(x: 4, y: 4))
        } else {
            // đen như notch, viền mảnh, bóng mềm
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(white: 0.045))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.1)))
                .shadow(color: .black.opacity(0.55), radius: 14, y: 6)
        }
    }

    @ViewBuilder func chipFace(_ chip: RoostMenuItem.Chip, hovered: Bool) -> some View {
        let label = Group {
            if let s = chip.symbol {
                if f1 {
                    RacingIconBadge(symbol: s, side: 19)
                } else {
                    Image(systemName: s).font(.system(size: 12, weight: .medium))
                }
            } else {
                Text(chip.title).font(font(11.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        if window {
            label.foregroundStyle(chip.on ? .white : .primary)
                .frame(maxWidth: .infinity).frame(height: 26)
                .background(Capsule().fill(chip.on ? SUI.accent : Color.primary.opacity(hovered ? 0.12 : 0.06)))
        } else if cassette {
            label.foregroundStyle(chip.on ? CassettePalette.marker : CassettePalette.ink)
                .frame(maxWidth: .infinity).frame(height: 24)
                .background(RoundedRectangle(cornerRadius: 4).fill(chip.on || hovered ? CassettePalette.keyDown : CassettePalette.key))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(red: 0.48, green: 0.42, blue: 0.32)))
        } else if vg {
            label.foregroundStyle(chip.on || hovered ? VG.ink : VG.cream)
                .frame(maxWidth: .infinity).frame(height: 26)
                .background(Capsule().fill(chip.on ? VG.yellow : hovered ? VG.yellow.opacity(0.8) : VG.cream.opacity(0.08)))
                .overlay(Capsule().stroke(VG.cream.opacity(chip.on ? 0 : 0.25), lineWidth: 1))
        } else if pixel {
            label.foregroundStyle(chip.on ? Color(red: 0.08, green: 0.07, blue: 0.16) : hovered ? .white : PixelPalette.border)
                .frame(maxWidth: .infinity).frame(height: 24)
                .background(Rectangle().fill(chip.on ? PixelPalette.pink : hovered ? Color(red: 0.18, green: 0.48, blue: 1) : PixelPalette.shadow))
        } else {
            label.foregroundStyle(chip.on ? .black : .white.opacity(hovered ? 1 : 0.88))
                .frame(maxWidth: .infinity).frame(height: 28)
                .background(Capsule().fill(chip.on ? accent : .white.opacity(hovered ? 0.16 : 0.08)))
        }
    }

    struct Line: Shape {
        func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } }
    }
}

struct RoostMenuView: View {
    /// Lề trong suốt quanh menu để chứa bóng.
    static let margin: CGFloat = 14

    let items: [RoostMenuItem]
    let style: RoostMenuStyle
    let close: () -> Void
    let resized: (CGSize) -> Void
    private let look: MenuLook
    private var hovered = State<UUID?>(initialValue: nil)
    private var expanded = State<Set<UUID>>(initialValue: [])
    private var shown = State(initialValue: false)

    init(items: [RoostMenuItem], style: RoostMenuStyle, close: @escaping () -> Void, resized: @escaping (CGSize) -> Void) {
        self.items = items
        self.style = style
        self.close = close
        self.resized = resized
        look = MenuLook(style: style, theme: Theme.current)
    }

    /// Có mục nào mang icon thì chừa cột icon cho cả menu (chữ thẳng hàng).
    private var hasIcons: Bool {
        items.contains { $0.symbol != nil || $0.image != nil || $0.checked }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: look.cassette ? 0 : 1) {
            ForEach(items) { row($0, depth: 0) }
        }
        .padding(look.cassette ? 8 : look.pixel ? 5 : 5)
        .frame(minWidth: 196, alignment: .leading)
        .fixedSize()
        .background { look.chrome() }
        .textCase(look.pixel ? .uppercase : nil)
        .rotationEffect(.degrees(look.cassette ? -1 : 0))
        .environment(\.colorScheme, style == .window ? (NSApp.effectiveAppearance.isDark ? .dark : .light) : .dark)
        .scaleEffect(shown.wrappedValue ? 1 : 0.96, anchor: .top)
        .opacity(shown.wrappedValue ? 1 : 0)
        .padding(Self.margin)
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { resized($0) }
        .onAppear { withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) { shown.wrappedValue = true } }
    }

    @ViewBuilder private func row(_ item: RoostMenuItem, depth: Int) -> some View {
        switch item.kind {
        case .separator:
            look.separator()
        case .header:
            HStack(spacing: 6) {
                if let s = item.symbol { glyph(s) }
                Text(item.title).font(look.font(11, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(look.dim)
            .padding(.horizontal, 10)
            .frame(height: look.rowHeight - 4, alignment: .leading)
        case .chips(let chips, let perRow):
            VStack(spacing: 5) {
                ForEach(Array(stride(from: 0, to: chips.count, by: perRow)), id: \.self) { start in
                    HStack(spacing: 5) {
                        ForEach(chips[start..<min(start + perRow, chips.count)]) { chip in
                            let on = hovered.wrappedValue == chip.id
                            look.chipFace(chip, hovered: on)
                                .contentShape(Rectangle())
                                .onHover { hovered.wrappedValue = $0 ? chip.id : (hovered.wrappedValue == chip.id ? nil : hovered.wrappedValue) }
                                .onTapGesture { close(); chip.action() }
                        }
                        // ô trống cho hàng cuối thiếu
                        ForEach(0..<max(0, start + perRow - chips.count), id: \.self) { _ in
                            Color.clear.frame(maxWidth: .infinity).frame(height: 1)
                        }
                    }
                }
            }
            .padding(.horizontal, 5).padding(.vertical, 4)
        case .action(let action):
            line(item, depth: depth, trailing: nil) { close(); action() }
        case .submenu(let children):
            let open = expanded.wrappedValue.contains(item.id)
            line(item, depth: depth, trailing: open ? "chevron.down" : "chevron.right") {
                withAnimation(.easeOut(duration: 0.16)) {
                    if open { expanded.wrappedValue.remove(item.id) } else { expanded.wrappedValue.insert(item.id) }
                }
            }
            if open {
                let list = VStack(alignment: .leading, spacing: 1) {
                    ForEach(children) { child in AnyView(row(child, depth: depth + 1)) }
                }
                Group {
                    if children.count > 8 {
                        ScrollView { list }.scrollIndicators(.never)
                            .frame(height: CGFloat(8) * (look.rowHeight + 1) + look.rowHeight / 2)
                    } else {
                        list
                    }
                }
                .transition(.opacity)
            }
        }
    }

    private func line(_ item: RoostMenuItem, depth: Int, trailing: String?, tap: @escaping () -> Void) -> some View {
        let on = hovered.wrappedValue == item.id && item.enabled
        let color: Color = !item.enabled ? look.dim.opacity(0.7) : on ? look.hoverText : item.destructive ? look.danger : look.text
        return HStack(spacing: 8) {
            if hasIcons || depth > 0 {
                Group {
                    if let img = item.image {
                        Image(nsImage: img).resizable().frame(width: 16, height: 16)
                    } else if let s = item.symbol {
                        glyph(s).opacity(look.f1 && !item.enabled ? 0.48 : 1)
                    }
                }
                .frame(width: look.f1 ? 19 : 16)
            }
            Text(item.title).font(look.font(weight: look.vg && on ? .bold : .medium)).lineLimit(1)
                .frame(maxWidth: 280, alignment: .leading)
            Spacer(minLength: 12)
            if item.checked {
                Image(systemName: "checkmark").font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(on ? look.hoverText : look.accent)
            } else if let trailing {
                Image(systemName: trailing).font(.system(size: 9, weight: .bold)).opacity(0.6)
            }
        }
        .foregroundStyle(color)
        .padding(.leading, 10 + CGFloat(depth) * 12).padding(.trailing, 10)
        .frame(height: look.rowHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { if on { look.hover() } }
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { hovered.wrappedValue = item.id } else if hovered.wrappedValue == item.id { hovered.wrappedValue = nil }
        }
        .onTapGesture { if item.enabled { tap() } }
    }

    @ViewBuilder private func glyph(_ symbol: String) -> some View {
        if look.f1 {
            RacingIconBadge(symbol: symbol, side: 19)
        } else {
            AppSymbol(name: symbol).font(.system(size: 11.5, weight: .medium))
        }
    }
}

extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
}
