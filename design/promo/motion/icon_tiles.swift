import AppKit
import SwiftUI
// Ô icon tính năng cho video, vẽ bằng chính IconTileArt của app (Sources/Notch/IconTileArt.swift).
// Biên dịch (từ design/promo):
//   swiftc -O -parse-as-library ../../Sources/Notch/IconTileArt.swift motion/icon_tiles.swift -o /tmp/icon_tiles && /tmp/icon_tiles public
// cùng bảng màu hệ thống với thanh bên Cài đặt (TileColor trong IconTileArt.swift)
let feats: [(String, String, Color)] = [
    ("music", "music.note", TileColor.pink), ("lyrics", "quote.bubble.fill", TileColor.pink),
    ("sound", "speaker.wave.2.fill", TileColor.orange), ("calendar", "calendar", TileColor.red),
    ("tray", "tray.full.fill", TileColor.green), ("shots", "camera.viewfinder", TileColor.teal),
    ("team", "person.2.fill", TileColor.blue), ("mirror", "camera.fill", TileColor.cyan),
    ("bank", "qrcode", TileColor.green), ("rai", "text.bubble.fill", TileColor.brown),
    ("lookup", "character.book.closed.fill", TileColor.orange), ("claude", "sparkle", TileColor.claude),
    ("usage", "gauge.with.dots.needle.67percent", TileColor.purple), ("tokens", "chart.bar.fill", TileColor.indigo),
    ("alerts", "bell.badge.fill", TileColor.red), ("push", "terminal.fill", TileColor.dark),
    ("live", "dot.radiowaves.left.and.right", TileColor.blue), ("awake", "cup.and.saucer.fill", TileColor.brown),
    ("pet", "pawprint.fill", TileColor.indigo), ("face", "faceid", TileColor.green),
    ("sleep", "moon.zzz.fill", TileColor.indigo), ("lockmusic", "lock.fill", TileColor.dark),
    ("hud", "sun.max.fill", TileColor.blue), ("themes", "paintpalette.fill", TileColor.cyan),
    ("pr", "arrow.triangle.branch", TileColor.dark), ("layout", "square.grid.2x2.fill", TileColor.gray),
]

@main
struct IconTiles {
    @MainActor static func main() {
        _ = NSApplication.shared
        let out = CommandLine.arguments[1]
        try? FileManager.default.createDirectory(atPath: "\(out)/feat", withIntermediateDirectories: true)
        // ô 128 điểm, xuất gấp đôi (256 px), không bóng đổ ngoài (video tự đổ bóng)
        for (id, sym, c) in feats {
            let color = c
            // Claude dùng icon app Claude thật (như thanh bên Cài đặt): vẽ bằng AppKit, bỏ lề trong suốt 100/1024 mỗi bên
            let claudeApp = "/Applications/Claude.app"
            if id == "claude", FileManager.default.fileExists(atPath: claudeApp) {
                let icon = NSWorkspace.shared.icon(forFile: claudeApp), px = 256, full = CGFloat(px) * 1024 / 824
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                           isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                NSGraphicsContext.current?.imageInterpolation = .high
                icon.draw(in: NSRect(x: -(full - CGFloat(px)) / 2, y: -(full - CGFloat(px)) / 2, width: full, height: full))
                NSGraphicsContext.restoreGraphicsState()
                try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/feat/\(id).png"))
                continue
            }
            let view = IconTileArt(color: color, size: 128, lifted: false) {
                Image(systemName: sym).font(.system(size: 128 * 0.5, weight: .semibold))
            }
            let r = ImageRenderer(content: view)
            r.scale = 2
            guard let cg = r.cgImage else { print("fail", id); continue }
            let rep = NSBitmapImageRep(cgImage: cg)
            try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/feat/\(id).png"))
        }
        print("tiles", feats.count)
        // cỡ nhỏ như thanh bên Cài đặt (24 điểm, @2x) để xem ô nhỏ có nhoè không
        if CommandLine.arguments.count > 2 {
            for (id, sym, c) in feats.prefix(9) {
                let v = IconTileArt(color: c, size: 24) {
                    Image(systemName: sym).font(.system(size: 24 * 0.52, weight: .semibold))
                }.padding(4)
                let r = ImageRenderer(content: v); r.scale = 2
                guard let cg = r.cgImage else { continue }
                try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(CommandLine.arguments[2])/small-\(id).png"))
            }
        }
        // so sánh với icon app thật của macOS (chỉ để xem, không dùng trong video)
        if CommandLine.arguments.count > 2 {
            let apps = ["Music", "Calendar", "Notes", "Reminders", "Photo Booth", "Dictionary", "Clock", "Messages", "Freeform"]
            try? FileManager.default.createDirectory(atPath: CommandLine.arguments[2], withIntermediateDirectories: true)
            for a in apps {
                let img = NSWorkspace.shared.icon(forFile: "/System/Applications/\(a).app")
                img.size = NSSize(width: 256, height: 256)
                guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { continue }
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(CommandLine.arguments[2])/\(a).png"))
            }
        }
    }
}
