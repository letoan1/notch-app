import AppKit
import CoreImage
import SwiftUI

/// Giao diện. Đọc thẳng UserDefaults để gọi được từ mọi nơi.
enum Theme: String, CaseIterable, Identifiable {
    case standard, pixel, cassette, vangogh, beret, f1

    static var selectable: [Theme] { allCases.filter { $0 != .vangogh } }

    var id: String { rawValue }
    var title: String {
        switch self {
        case .standard: return L("Mặc định", "Default")
        case .f1: return "F1"
        case .beret: return "Béret"
        case .pixel: return "Pixel 8-bit"
        case .cassette: return "Cassette"
        case .vangogh: return "Van Gogh"
        }
    }

    static var current: Theme { Theme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .standard }
    static var isF1: Bool { current == .f1 }
    static var isBeret: Bool { current == .beret }
    static var isPixel: Bool { current == .pixel }
    static var isCassette: Bool { current == .cassette }
    static var isVanGogh: Bool { current == .vangogh }

    /// Register the bundled OFL theme fonts for this process.
    static func registerFonts() {
        for name in ["VT323-Regular", "PatrickHandSC-Regular"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

enum PixelPalette {
    static let border = Color(red: 0.91, green: 0.88, blue: 1.0)
    static let shadow = Color(red: 0.23, green: 0.18, blue: 0.40)
    static let pink = Color(red: 1.0, green: 0.43, blue: 0.66)
    static let dim = Color(red: 0.42, green: 0.37, blue: 0.65)
}

extension Font {
    /// Font giao diện: SF ở theme mặc định, VT323 (pixel, đủ dấu tiếng Việt) ở theme Pixel.
    static func ui(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        switch Theme.current {
        case .f1 where design == .default && weight == .heavy:
            return .system(size: size, weight: weight).italic().monospacedDigit()
        case .beret where design != .monospaced: return Beret.font(size, weight: weight)
        case .pixel: return .custom("VT323", size: size * 1.4)
        case .vangogh where design != .monospaced:
            // New York (serif hệ thống): dấu tiếng Việt gọn, không nặng như Baskerville đậm.
            return .system(size: size, weight: VG.weight(weight), design: .serif)
        default: return .system(size: size, weight: weight, design: design)
        }
    }
}

/// Nền nút: capsule (mặc định) hoặc khối vuông có viền + bóng lệch (pixel).
struct ThemedBackground: View {
    let fill: Color

    var body: some View {
        if Theme.isF1 {
            RoundedRectangle(cornerRadius: 4).fill(fill)
                .overlay(alignment: .leading) {
                    Rectangle().fill(Racing.accent).frame(width: 2).padding(.vertical, 4)
                }
        } else if Theme.isCassette {
            RoundedRectangle(cornerRadius: 4).fill(CassettePalette.key)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(red: 0.48, green: 0.42, blue: 0.32)))
        } else if Theme.isPixel {
            ZStack {
                Rectangle().fill(PixelPalette.shadow).offset(x: 3, y: 3)
                Rectangle().fill(fill)
                Rectangle().strokeBorder(PixelPalette.border.opacity(0.9), lineWidth: 2)
            }
        } else if Theme.isVanGogh {
            Capsule().fill(fill).overlay(Capsule().stroke(VG.cream.opacity(0.35), lineWidth: 1))
        } else {
            Capsule().fill(fill)
        }
    }
}

/// Phím vuông pixel (nút ⏮ ⏸ ⏭): nền sáng, bóng lệch.
struct PixelKey: View {
    let fill: Color
    var body: some View {
        ZStack {
            Rectangle().fill(PixelPalette.shadow).offset(x: 3, y: 3)
            Rectangle().fill(fill)
            Rectangle().strokeBorder(Color.black.opacity(0.25), lineWidth: 2)
        }
    }
}

/// Nền tab ở hàng trên cùng.
struct TabBackground: View {
    @ObservedObject private var options = RaceOptions.shared
    let selected: Bool

    var body: some View {
        if Theme.isF1 {
            if options.minimal {
                Color.clear.overlay(alignment: .bottom) {
                    if selected { Capsule().fill(Racing.accent).frame(width: 14, height: 2) }
                }
            } else {
                PitPlate().fill(selected ? Racing.accent.opacity(0.36) : Color.clear)
            }
        } else if Theme.isBeret {
            Capsule().fill(selected ? Beret.accent.opacity(0.18) : .clear)
        } else if Theme.isCassette {
            RoundedRectangle(cornerRadius: 3).fill(selected ? CassettePalette.keyDown : CassettePalette.key)
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(red: 0.48, green: 0.42, blue: 0.32)))
                .offset(y: selected ? 1.5 : 0)
        } else if Theme.isPixel {
            Rectangle()
                .fill(selected ? PixelPalette.pink : .clear)
                .overlay(Rectangle().strokeBorder(selected ? PixelPalette.pink : PixelPalette.dim, lineWidth: 2))
        } else if Theme.isVanGogh {
            if selected { VGSwash() }
        } else {
            Capsule().fill(.white.opacity(selected ? 0.14 : 0))
        }
    }
}

/// Thanh tiến trình chia đốt kiểu pixel.
struct PixelSegments: View {
    let ratio: Double
    let accent: Color
    var count = 16

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<count, id: \.self) { i in
                Rectangle().fill(Double(i) / Double(count) < ratio ? accent : .white.opacity(0.18))
            }
        }
    }
}

extension NSImage {
    private static let pixelCache = NSCache<NSImage, NSImage>()

    /// Thu ảnh về size×size ô + giảm màu (posterize) để ra chất 8-bit mà vẫn nhận ra ảnh;
    /// hiển thị kèm .interpolation(.none). 24 ô quá thô với ảnh chụp thật (trông như vỡ ảnh).
    func pixelated(_ size: Int = 48) -> NSImage {
        if let cached = Self.pixelCache.object(forKey: self) { return cached }
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return self }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .medium
        draw(in: NSRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.restoreGraphicsState()
        var small = NSImage(size: NSSize(width: size, height: size))
        small.addRepresentation(rep)
        // Giảm còn 6 mức/kênh màu: mảng màu phẳng như bảng màu hạn chế của máy 8-bit.
        if let cg = rep.cgImage {
            let poster = CIImage(cgImage: cg).applyingFilter("CIColorPosterize", parameters: ["inputLevels": 6])
            if let out = CIContext().createCGImage(poster, from: poster.extent) {
                small = NSImage(cgImage: out, size: NSSize(width: size, height: size))
            }
        }
        Self.pixelCache.setObject(small, forKey: self)
        return small
    }
}

// MARK: - Icon + menu pixel

/// Biểu tượng của các theme trên thanh công cụ, tab và cánh notch.
struct ThemedIcon: View {
    let symbol: String
    /// Màu ô vuông của logo Chirp (nil: một màu).
    var dot: Color? = nil

    static let pixelRows: [String: [String]] = [
        "music.note": ["...11", "..111", "..1.1", "..1..", "111..", "111.."],
        "tray.full.fill": ["11111", "1...1", "11111", "1...1", "11111"],
        "camera.fill": [".111.", "11111", "1...1", "1.1.1", "1...1", "11111"],
        "speaker.wave.2.fill": ["..1.1", ".11..", "111.1", ".11..", "..1.1"],
        "cpu": ["1.1.1", "11111", "1...1", "11111", "1.1.1"],
        "gearshape.fill": [".1.1.", "11111", "11.11", "11111", ".1.1."],
        "power": ["..1..", "1.1.1", "1...1", "1...1", ".111."],
        "ellipsis": ["11.11.11", "11.11.11"],
        ChirpMark.symbol: ["....11", "....11", "..1111", "..1111", "111111"],
    ]

    var body: some View {
        if Theme.isF1 {
            RacingSymbol(symbol: symbol, dot: dot)
        } else if Theme.isBeret {
            BeretIcon(symbol: symbol, dot: dot)
        } else if Theme.isPixel, let rows = Self.pixelRows[symbol] {
            PixelShape(rows: rows).fill(ForegroundStyle()).frame(width: 15, height: 15)
        } else if Theme.isVanGogh, let kind = VGIcon.kind(for: symbol) {
            VGIcon(kind: kind)
        } else {
            AppSymbol(name: symbol, dot: dot)
        }
    }
}

struct PixelShape: Shape {
    let rows: [String]
    func path(in rect: CGRect) -> Path {
        let cols = rows.map(\.count).max() ?? 1
        let cell = floor(min(rect.width / CGFloat(cols), rect.height / CGFloat(rows.count)))
        let x0 = rect.midX - cell * CGFloat(cols) / 2, y0 = rect.midY - cell * CGFloat(rows.count) / 2
        var p = Path()
        for (r, row) in rows.enumerated() {
            for (c, ch) in row.enumerated() where ch == "1" {
                p.addRect(CGRect(x: x0 + CGFloat(c) * cell, y: y0 + CGFloat(r) * cell, width: cell, height: cell))
            }
        }
        return p
    }
}

/// Bắt riêng chuột phải: hitTest chỉ nhận khi sự kiện hiện tại là right-click, click trái / kéo đi xuyên qua.
/// Trả về vị trí chuột theo toạ độ .global của SwiftUI (gốc trên-trái của cửa sổ).
struct RightClickCatcher: NSViewRepresentable {
    let action: (CGPoint) -> Void
    func makeNSView(context: Context) -> CatcherView { CatcherView(action: action) }
    func updateNSView(_ view: CatcherView, context: Context) { view.action = action }

    final class CatcherView: NSView {
        var action: (CGPoint) -> Void
        init(action: @escaping (CGPoint) -> Void) { self.action = action; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .rightMouseDown ? super.hitTest(point) : nil
        }
        override func rightMouseDown(with event: NSEvent) {
            let p = event.locationInWindow
            action(CGPoint(x: p.x, y: (window?.contentView?.bounds.height ?? 0) - p.y))
        }
    }
}

