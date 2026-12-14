import AppKit
// Icon thật cho video: con trỏ hệ thống, SF Symbol, và ô icon tính năng đúng kiểu thanh bên Cài đặt của Roost
// (SIconTile: ô bo góc 0,26, nền màu từ 92% lên 100%, ký hiệu trắng 52% đậm vừa).
//   swift motion/promo_assets.swift public
_ = NSApplication.shared
let out = CommandLine.arguments[1]
func save(_ img: NSImage, _ path: String, _ px: Int, _ py: Int? = nil) {
    let h = py ?? px
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(x: 0, y: 0, width: px, height: h))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(path)"))
}
func symbol(_ name: String, _ pt: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) -> NSImage {
    let cfg = NSImage.SymbolConfiguration(pointSize: pt, weight: weight).applying(.init(paletteColors: [color]))
    return NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(cfg)!
}
// con trỏ mũi tên của macOS, vẽ gấp 4
let arrow = NSCursor.arrow
print("arrow size", arrow.image.size, arrow.image.representations.map { $0.pixelsWide })
save(arrow.image, "sym/cursor.png", Int(arrow.image.size.width * 4), Int(arrow.image.size.height * 4))
print("cursor", arrow.image.size, arrow.hotSpot)
for (n, s) in [("lock.fill", "lock"), ("person.fill", "person")] {
    let img = symbol(n, 120, .semibold, .white)
    save(img, "sym/\(s).png", Int(img.size.width * 2), Int(img.size.height * 2))
    print(s, img.size)
}
// Ô icon tính năng (public/feat) nay vẽ bằng motion/icon_tiles.swift, dùng chung IconTileArt với app.
