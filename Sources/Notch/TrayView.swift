import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct TrayView: View {
    @ObservedObject var tray: TrayStore
    let targeted: Bool

    init(tray: TrayStore, targeted: Bool) {
        self.tray = tray
        self.targeted = targeted
    }

    var body: some View {
        let showUndo = Theme.isF1 && tray.canUndoRemoval
        VStack(alignment: .trailing, spacing: 4) {
            contents
            if showUndo {
                PitLaneUndoButton(action: tray.undoRemoval)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, showUndo ? 8 : 16)
        .onAppear { tray.prune() }
        .animation(.easeOut(duration: 0.15), value: targeted)
    }

    private var contents: some View {
        HStack(spacing: Theme.isF1 ? 12 : 16) {
            if !tray.files.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    TrayFilterBar(tray: tray)
                    TrayFileScrollView {
                        HStack(spacing: Theme.isF1 ? 10 : 14) {
                            ForEach(Array(tray.visibleFiles.enumerated()), id: \.element) { index, url in
                                TrayTile(url: url, tray: tray, selected: tray.selection.contains(url),
                                         remove: { tray.remove(url) })
                                    .overlay(alignment: .topLeading) {
                                        if Theme.isF1 {
                                            Text("P\(index + 1)").font(.ui(10, weight: .heavy))
                                                .padding(.horizontal, 4).padding(.vertical, 2)
                                                .foregroundStyle(Racing.ink)
                                                .background(Racing.accent, in: RoundedRectangle(cornerRadius: 3))
                                                .allowsHitTesting(false)
                                        }
                                    }
                                    .modifier(TrayRemovalEffect(tray: tray, url: url))
                                    .transition(Theme.isF1 ? .identity : .scale(scale: 0.3).combined(with: .opacity))
                            }
                        }
                        .padding(.horizontal, 2)
                        .frame(maxHeight: .infinity)
                    }
                }
                // Bấm chỗ trống: bỏ chọn.
                .background(Color.black.opacity(0.001).onTapGesture { tray.selection = [] })
            }
            // Ô Pit Lane giữ nguyên bề rộng khi kéo tệp.
            Group {
                if Theme.isF1 { PitBox(targeted: targeted, wide: tray.files.isEmpty) }
                else { DropZone(targeted: targeted, wide: tray.files.isEmpty) }
            }
                .frame(width: tray.files.isEmpty ? nil : Theme.isF1 ? PitBox.compactWidth : targeted ? 150 : 76)
                .help(L("Thả file vào khay", "Drop files into the tray"))
                .trayDropMenu(tray: tray, overlaysUndo: !Theme.isF1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct PitLaneUndoButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(L("Hoàn tác", "Undo"), systemImage: "arrow.uturn.backward")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Racing.ink)
                .padding(.horizontal, 10)
                .frame(height: 20)
                .background(PitPlate(rake: 3).fill(Racing.accent))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("Khôi phục lần gỡ khỏi khay vừa rồi", "Restore the last removal from the tray"))
    }
}

/// Ô thả file: viền nét đứt chạy vòng, mũi tên tải xuống.
private struct DropZone: View {
    let targeted: Bool
    let wide: Bool
    private var phase = State(initialValue: CGFloat(0))

    private func march(_ on: Bool) {
        if on {
            withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) {
                phase.wrappedValue = Theme.isPixel ? -32 : -24  // đúng 2 chu kỳ dash (8+8 hoặc 7+5) để vòng lặp không giật
            }
        } else {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { phase.wrappedValue = 0 }
        }
    }

    init(targeted: Bool, wide: Bool) {
        self.targeted = targeted
        self.wide = wide
    }

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.isPixel ? 0 : 14)
            .fill(Theme.isPixel ? Color(red: 0.1, green: 0.09, blue: 0.2) : .white.opacity(targeted ? 0.14 : 0.07))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.isPixel ? 0 : 14)
                    .stroke(Theme.isPixel ? PixelPalette.border.opacity(targeted ? 1 : 0.85) : .white.opacity(targeted ? 0.95 : 0.6),
                            style: StrokeStyle(lineWidth: Theme.isPixel ? 4 : 1.6, dash: Theme.isPixel ? [8, 8] : [7, 5], dashPhase: phase.wrappedValue))
            )
            .overlay(
                VStack(spacing: 8) {
                    Image(systemName: "arrow.down.to.line")
                        .font(.ui(22, weight: .semibold))
                        .foregroundStyle(Theme.isPixel ? Color(red: 1, green: 0.9, blue: 0.43) : Color.white)
                    if wide || targeted {
                        Text(targeted ? L("Thả vào khay", "Drop here") : L("Kéo file lên notch để cất tạm", "Drag files onto the notch to keep them here"))
                            .font(.ui(12, weight: .bold))
                    }
                }
                .foregroundStyle(.white.opacity(targeted ? 1 : 0.85))
            )
            .scaleEffect(targeted ? 1.03 : 1)
            // Viền chạy chỉ khi đang kéo file vào: chạy suốt thì SwiftUI vẽ lại mỗi khung hình (~8% CPU khi mở khay).
            .onAppear { if targeted { march(true) } }
            .onChange(of: targeted) { _, on in march(on) }
    }
}

private struct TrayTile: View {
    let url: URL
    @ObservedObject var tray: TrayStore
    let selected: Bool
    let remove: () -> Void
    private var hover = State(initialValue: false)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var arrival: State<CGFloat>

    init(url: URL, tray: TrayStore, selected: Bool, remove: @escaping () -> Void) {
        self.url = url
        self.tray = tray
        self.selected = selected
        self.remove = remove
        arrival = State(initialValue: Theme.isF1 && tray.fresh.contains(url) ? 0 : 1)
    }

    var body: some View {
        VStack(spacing: 8) {
            fileGlyph
                .rotationEffect(.degrees(75 * Double(1 - arrival.wrappedValue)))
                .offset(x: 22 * (1 - arrival.wrappedValue))
                .opacity(Double(arrival.wrappedValue))
            Text(url.lastPathComponent.precomposedStringWithCanonicalMapping)  // tên file macOS ở dạng NFD → NFC để font hiện đủ dấu
                .font(.ui(11, weight: Theme.isF1 ? .medium : .regular))
                .foregroundStyle(.white.opacity(Theme.isF1 ? 1 : 0.8))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 80)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 2)
        .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(hover.wrappedValue ? 0.08 : 0)))
        .background {
            if Theme.isF1 {
                RoundedRectangle(cornerRadius: 6).fill(
                    LinearGradient(colors: [.black.opacity(0.12), .black.opacity(0.12), .black.opacity(0.84)],
                                   startPoint: .top, endPoint: .bottom))
            }
        }
        .overlay { if Theme.isF1 && selected { RoundedRectangle(cornerRadius: 6).strokeBorder(Racing.accent, lineWidth: 2) } }
        .background { if !Theme.isF1 { TraySelectionMark(selected: selected) } }
        // Click / ⌘-click / double-click / kéo nhiều file (AppKit); nằm dưới nút ✕.
        .overlay(TrayItemInteraction(url: url, tray: tray))
        .overlay(alignment: .topTrailing) {
            if hover.wrappedValue {
                Button(action: remove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.ui(14))
                        .foregroundStyle(.white.opacity(0.9), .black.opacity(0.7))
                }
                .buttonStyle(.plain)
                .offset(x: -8, y: 0)
            }
        }
        .contentShape(Rectangle())
        .onHover { hover.wrappedValue = $0 }
        .fileMenu(url: url, remove: remove, quickLook: { TrayQuickLook.shared.show(tray.targets(for: url)) })
        .onAppear {
            guard Theme.isF1 && tray.takeFresh(url) else {
                arrival.wrappedValue = 1
                return
            }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.33)) { arrival.wrappedValue = 1 }
        }
    }

    @ViewBuilder private var fileGlyph: some View {
        if FileThumbnails.isVisual(url) {
            ThumbnailImage(url: url, size: CGSize(width: 72, height: 55)) { DocGlyph(url: url) }
                .frame(width: 72, height: 55)
                .clipShape(RoundedRectangle(cornerRadius: Theme.isPixel ? 0 : 6))
                .overlay(RoundedRectangle(cornerRadius: Theme.isPixel ? 0 : 6)
                    .strokeBorder(Theme.isPixel ? PixelPalette.border : .white.opacity(0.25), lineWidth: Theme.isPixel ? 2 : 1))
                .background(Rectangle().fill(Theme.isPixel ? PixelPalette.shadow : .clear).offset(x: 3, y: 3))
                .shadow(color: .black.opacity(Theme.isPixel ? 0 : 0.4), radius: 6, y: 3)
        } else {
            DocGlyph(url: url)
        }
    }
}

/// Biểu tượng tài liệu góc gấp, màu theo loại file, ghi đuôi file (theo thiết kế README).
private struct DocGlyph: View {
    let url: URL

    var body: some View {
        if Theme.isF1 {
            RacingTyre(label: label, color: color)
        } else {
            ZStack(alignment: .bottom) {
                DocShape().fill(color)
                DocFold().fill(.white.opacity(0.45))
                Text(label)
                    .font(.ui(9, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.bottom, 8)
            }
            .frame(width: 40, height: 55)
            .shadow(color: color.opacity(Theme.isPixel ? 0 : 0.35), radius: Theme.isPixel ? 0 : 8, y: 3)
        }
    }

    private var label: String {
        if url.hasDirectoryPath { return "DIR" }
        let ext = url.pathExtension.uppercased()
        return ext.isEmpty ? "FILE" : String(ext.prefix(4))
    }

    private var color: Color {
        if url.hasDirectoryPath { return Color(red: 0.39, green: 0.82, blue: 1.0) }
        guard let type = UTType(filenameExtension: url.pathExtension) else { return Self.fallback }
        if type.conforms(to: .pdf) { return Color(red: 1.0, green: 0.35, blue: 0.32) }
        if type.conforms(to: .image) { return Color(red: 0.19, green: 0.69, blue: 0.35) }
        if type.conforms(to: .movie) { return Color(red: 0.66, green: 0.33, blue: 0.97) }
        if type.conforms(to: .audio) { return Color(red: 1.0, green: 0.31, blue: 0.55) }
        if type.conforms(to: .archive) { return Color(red: 0.56, green: 0.56, blue: 0.58) }
        if type.conforms(to: .presentation) || type.conforms(to: .spreadsheet) {
            return Color(red: 1.0, green: 0.62, blue: 0.04)
        }
        if type.conforms(to: .sourceCode) || type.conforms(to: .text) || type.conforms(to: .json) {
            return Color(red: 0.04, green: 0.52, blue: 1.0)
        }
        return Self.fallback
    }

    private static let fallback = Color(red: 0.43, green: 0.48, blue: 0.85)
}

private struct DocShape: Shape {
    func path(in r: CGRect) -> Path {
        let fold: CGFloat = 12, c: CGFloat = 3
        var p = Path()
        p.move(to: CGPoint(x: r.minX + c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - fold, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + fold))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addQuadCurve(to: CGPoint(x: r.maxX - c, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - c), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        p.addQuadCurve(to: CGPoint(x: r.minX + c, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.closeSubpath()
        return p
    }
}

private struct DocFold: Shape {
    func path(in r: CGRect) -> Path {
        let fold: CGFloat = 12
        var p = Path()
        p.move(to: CGPoint(x: r.maxX - fold, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - fold, y: r.minY + fold - 3))
        p.addQuadCurve(to: CGPoint(x: r.maxX - fold + 3, y: r.minY + fold),
                       control: CGPoint(x: r.maxX - fold, y: r.minY + fold))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + fold))
        p.closeSubpath()
        return p
    }
}

// MARK: - Menu chuột phải

extension View {
    /// Menu chuột phải của 1 file trong khay: xem nhanh, mở, Finder, AirDrop, iPhone, Chia sẻ, gỡ.
    func fileMenu(url: URL, remove: @escaping () -> Void, quickLook: @escaping () -> Void) -> some View {
        roostContextMenu {
            var items: [RoostMenuItem] = [
                .item(L("Xem nhanh", "Quick Look"), symbol: "eye", quickLook),
                .item(L("Mở", "Open"), symbol: "arrow.up.forward.app") { NSWorkspace.shared.open(url) },
                .item(L("Hiện trong Finder", "Show in Finder"), symbol: "folder") { NSWorkspace.shared.activateFileViewerSelecting([url]) },
                .separator,
                .item("AirDrop", symbol: "dot.radiowaves.up.forward") { NSSharingService(named: .sendViaAirDrop)?.perform(withItems: [url]) },
            ]
            items += PortalPhones.shared.phones.map { phone in
                RoostMenuItem.item(L("Gửi sang \(phone.name)", "Send to \(phone.name)"), symbol: "iphone") { PortalPhones.shared.send(url, to: phone) }
            }
            items += [.item(L("Chia sẻ…", "Share…"), symbol: "square.and.arrow.up") { showSharePicker(url) },
                      .separator,
                      .item(L("Gỡ khỏi khay", "Remove from tray"), symbol: "xmark", destructive: true, remove)]
            return items
        }
    }

    /// Menu chuột phải của ô thả: AirDrop tất cả, xoá hết khay.
    func trayDropMenu(tray: TrayStore, overlaysUndo: Bool = true) -> some View {
        overlay {
            if !tray.files.isEmpty {
                RightClickCatcher { _ in
                    RoostMenu.shared.show([
                        .item(L("AirDrop tất cả", "AirDrop all"), symbol: "dot.radiowaves.up.forward") {
                            NSSharingService(named: .sendViaAirDrop)?.perform(withItems: tray.files)
                        },
                        .separator,
                        .item(L("Xoá hết khay (file gốc không bị xoá)", "Clear tray (files stay on disk)"),
                              symbol: "trash", destructive: true) { tray.clear() },
                    ])
                }
            }
        }
        .overlay(alignment: .bottom) {
            if overlaysUndo && tray.canUndoRemoval {
                Button(L("Hoàn tác", "Undo"), action: tray.undoRemoval)
                    .font(.ui(11, weight: .semibold))
                    .buttonStyle(.borderedProminent)
                    .padding(.bottom, 4)
                    .help(L("Khôi phục lần gỡ khỏi khay vừa rồi", "Restore the last removal from the tray"))
            }
        }
    }
}

/// Bảng chia sẻ của macOS, neo tại vị trí chuột trên cửa sổ notch.
@MainActor private func showSharePicker(_ url: URL) {
    guard let view = NSApp.windows.first(where: { $0 is NotchPanel && !$0.ignoresMouseEvents })?.contentView, let window = view.window else { return }
    let point = view.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
    NSSharingServicePicker(items: [url]).show(relativeTo: NSRect(origin: point, size: .init(width: 1, height: 1)), of: view, preferredEdge: .minY)
}

// MARK: - Ảnh xem trước

/// Ảnh xem trước của file ảnh / video qua QuickLook (cache theo đường dẫn + ngày sửa).
@MainActor
enum FileThumbnails {
    private static let cache = NSCache<NSString, NSImage>()

    static func isVisual(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image) || type.conforms(to: .movie)
    }

    private static func key(_ url: URL, _ size: CGSize) -> NSString {
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        return "\(url.path)|\(modified?.timeIntervalSince1970 ?? 0)|\(Int(size.width))x\(Int(size.height))" as NSString
    }

    static func cached(_ url: URL, size: CGSize) -> NSImage? { cache.object(forKey: key(url, size)) }

    static func load(_ url: URL, size: CGSize) async -> NSImage? {
        let k = key(url, size)
        if let hit = cache.object(forKey: k) { return hit }
        let request = QLThumbnailGenerator.Request(fileAt: url, size: size,
                                                   scale: NSScreen.main?.backingScaleFactor ?? 2,
                                                   representationTypes: .thumbnail)
        guard let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) else { return nil }
        let image = rep.nsImage
        cache.setObject(image, forKey: k)
        return image
    }
}

/// Ảnh xem trước lấp đầy khung; chưa có (đang tải / không tạo được) thì hiện placeholder.
struct ThumbnailImage<Placeholder: View>: View {
    let url: URL
    let size: CGSize
    let placeholder: Placeholder
    private var image: State<NSImage?>

    init(url: URL, size: CGSize, @ViewBuilder placeholder: () -> Placeholder) {
        self.url = url
        self.size = size
        self.placeholder = placeholder()
        image = State(initialValue: FileThumbnails.cached(url, size: size))
    }

    var body: some View {
        Group {
            if let img = image.wrappedValue {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
            } else {
                placeholder
            }
        }
        .task(id: url) { image.wrappedValue = await FileThumbnails.load(url, size: size) }
    }
}

/// Hiệu ứng gỡ file theo giao diện. Chạy khi TrayStore đánh dấu file đang gỡ, trước khi file
/// thật sự rời khay (transition lúc rời ForEach không ổn định trong ScrollView ngang).
struct TrayRemovalEffect: ViewModifier {
    @ObservedObject var tray: TrayStore
    let url: URL
    private var progress = State<CGFloat>(initialValue: 0)

    init(tray: TrayStore, url: URL) {
        self.tray = tray
        self.url = url
    }

    func body(content: Content) -> some View {
        let p = progress.wrappedValue
        let removing = tray.removing.contains(url)
        Group {
            if Theme.isPixel {
                content.modifier(PixelShatter(amount: p))
            } else if Theme.isCassette {
                content.modifier(TapeEject(amount: p))
            } else if Theme.isVanGogh {
                content.modifier(PaintSmear(amount: p))
            } else if Theme.isF1 {
                if RaceOptions.active.transitions && RaceOptions.motion {
                    content.rotationEffect(.degrees(95 * Double(p)))
                        .overlay { CrewPickup(progress:p) }
                        .offset(x:108*p)
                        .opacity(1-Double(p))
                } else { content.opacity(1-Double(p)) }
            } else {
                content
            }
        }
        .allowsHitTesting(!removing)
        .onChange(of: removing, initial: true) { _, on in
            guard on, progress.wrappedValue == 0 else { return }
            withAnimation(.easeOut(duration: TrayStore.removalDuration)) { progress.wrappedValue = 1 }
        }
    }
}
