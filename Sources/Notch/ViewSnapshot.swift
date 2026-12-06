import AppKit

/// Chụp một NSView (kể cả lớp Core Animation bên trong) ra PNG, không cần quyền ghi màn hình.
/// `CALayer.render(in:)` bỏ qua mask, filter và lớp Metal: vùng bị mask cắt (nền Van Gogh) có thể lộ ra.
/// Dùng cho chế độ ROOST_SNAPSHOT_DIR (xem `NotchController.runSnapshots`).
enum ViewSnapshot {
    @MainActor
    static func writePNG(_ view: NSView, to url: URL) {
        let size = view.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let scale = view.window?.backingScaleFactor ?? 2
        var rep = renderLayer(view, size: size, scale: scale)
        // Lớp không vẽ được bằng render(in:) (ra ảnh trống): để AppKit tự vẽ view.
        if rep.map(isBlank) ?? true, let cached = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: cached)
            rep = cached
        }
        try? rep?.representation(using: .png, properties: [:])?.write(to: url)
    }

    @MainActor
    private static func renderLayer(_ view: NSView, size: CGSize, scale: CGFloat) -> NSBitmapImageRep? {
        guard let layer = view.layer,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale),
                                         pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep)
        else { return nil }
        let cg = context.cgContext
        if view.isFlipped {  // lớp của view lật trục y: lật ngữ cảnh cho ảnh đúng chiều
            cg.translateBy(x: 0, y: size.height * scale)
            cg.scaleBy(x: scale, y: -scale)
        } else {
            cg.scaleBy(x: scale, y: scale)
        }
        layer.render(in: cg)
        return rep
    }

    /// Ảnh trong suốt hoàn toàn (lấy mẫu kênh alpha thưa).
    private static func isBlank(_ rep: NSBitmapImageRep) -> Bool {
        guard let data = rep.bitmapData else { return true }
        let count = rep.bytesPerRow * rep.pixelsHigh
        var i = 3
        while i < count {
            if data[i] != 0 { return false }
            i += 4 * 7
        }
        return true
    }
}
