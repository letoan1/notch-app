import AppKit
import SwiftUI

/// Ô icon kiểu thanh bên Cài đặt macOS: màu hệ thống của Apple, nền đổ dọc rất nhẹ (trên sáng hơn 14%),
/// ký hiệu trắng phẳng, không vệt sáng, không viền. Chỉ dựa vào SwiftUI và AppKit để video quảng cáo
/// (design/promo/motion/icon_tiles.swift) dựng lại đúng ô này.
struct IconTileArt<Glyph: View>: View {
    let color: Color
    var size: CGFloat = 24
    var lifted = true
    let glyph: Glyph

    init(color: Color, size: CGFloat = 24, lifted: Bool = true, @ViewBuilder glyph: () -> Glyph) {
        self.color = color
        self.size = size
        self.lifted = lifted
        self.glyph = glyph()
    }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
            .fill(LinearGradient(colors: [Self.mix(color, .white, 0.14), color], startPoint: .top, endPoint: .bottom))
            .overlay(glyph.foregroundStyle(.white))
            .frame(width: size, height: size)
            .shadow(color: lifted ? .black.opacity(0.14) : .clear, radius: size * 0.04, y: size * 0.02)
    }

    static func mix(_ c: Color, _ with: NSColor, _ k: CGFloat) -> Color {
        let base = NSColor(c).usingColorSpace(.sRGB) ?? NSColor(c)
        return Color(nsColor: base.blended(withFraction: k, of: with) ?? base)
    }
}

/// Icon app thật đặt vừa ô: icon macOS chừa lề trong suốt (824 trên 1024 điểm), nên phóng lên cho mép icon trùng mép ô.
struct AppIconTile: View {
    let image: NSImage
    var size: CGFloat = 24
    var body: some View {
        Image(nsImage: image).resizable().interpolation(.high)
            .frame(width: size * 1024 / 824, height: size * 1024 / 824)
            .frame(width: size, height: size)
    }
}

/// Màu hệ thống của Apple (chế độ sáng), dùng chung cho ô icon trong app và video.
enum TileColor {
    static let red = Color(.sRGB, red: 1, green: 0.231, blue: 0.188)
    static let orange = Color(.sRGB, red: 1, green: 0.584, blue: 0)
    static let green = Color(.sRGB, red: 0.204, green: 0.78, blue: 0.349)
    static let teal = Color(.sRGB, red: 0.188, green: 0.69, blue: 0.78)
    static let cyan = Color(.sRGB, red: 0.196, green: 0.678, blue: 0.902)
    static let blue = Color(.sRGB, red: 0, green: 0.478, blue: 1)
    static let indigo = Color(.sRGB, red: 0.345, green: 0.337, blue: 0.839)
    static let purple = Color(.sRGB, red: 0.686, green: 0.322, blue: 0.871)
    static let pink = Color(.sRGB, red: 1, green: 0.176, blue: 0.333)
    static let brown = Color(.sRGB, red: 0.635, green: 0.518, blue: 0.369)
    static let gray = Color(.sRGB, red: 0.557, green: 0.557, blue: 0.576)
    static let dark = Color(.sRGB, red: 0.2, green: 0.2, blue: 0.22)
    static let claude = Color(.sRGB, red: 0.85, green: 0.467, blue: 0.341)
}
