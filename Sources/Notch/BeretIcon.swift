import AppKit
import SwiftUI

/// Painted toolbar and transport glyphs. The existing button still owns its hit area and action.
struct BeretIcon: View {
    let symbol: String
    var size: CGFloat = 16
    var dot: Color? = nil
    var meterInk = Beret.blue

    static let files = [
        "music.note": "music", "calendar": "calendar", "tray.full.fill": "tray", "camera.fill": "camera",
        "speaker.wave.2.fill": "sound", "cpu": "system", "gearshape": "settings", "gearshape.fill": "settings",
        "cup.and.saucer": "coffee", "cup.and.saucer.fill": "coffee-hot", "power": "power",
        "text.bubble": "chat", "person.2": "team", ChirpMark.symbol: "chirp",
        "folder": "project", "folder.fill": "project",
        "quote.bubble": "lyrics", "quote.bubble.fill": "lyrics", "moon.zzz": "sleep", "moon.zzz.fill": "sleep",
        "shuffle": "shuffle", "repeat": "repeat", "repeat.1": "repeat-one", "timer": "timer",
        "pause.circle.fill": "pause", "pause.fill": "pause", "play.fill": "play",
        "backward.fill": "previous", "forward.fill": "next", "chevron.left": "left", "chevron.right": "right",
        "keyboard": "keys", "lock.fill": "lock", "qrcode": "qr", "headphones": "phones"
    ]

    static let images: [String: NSImage] = {
        let urls = Bundle.main.urls(forResourcesWithExtension: "svg", subdirectory: "BeretIcons") ?? []
        return Dictionary(uniqueKeysWithValues: urls.compactMap { url in
            NSImage(contentsOf: url).map { (url.deletingPathExtension().lastPathComponent, $0) }
        })
    }()

    private var meterPercent: Int? {
        let prefix = "gauge.with.dots.needle."
        guard symbol.hasPrefix(prefix), symbol.hasSuffix("percent") else { return nil }
        return Int(symbol.dropFirst(prefix.count).dropLast("percent".count))
    }

    private var filename: String? {
        if meterPercent != nil { return "meter" }
        if symbol.hasPrefix("airpods") || symbol.hasPrefix("beats.") { return "phones" }
        return Self.files[symbol]
    }

    var body: some View {
        if symbol == "leaf.fill" {
            Beret.art("leaf").frame(width: size, height: size)
        } else if let filename, let image = Self.images[filename] {
            ZStack {
                Image(nsImage: image).renderingMode(.original).resizable().scaledToFit()
                if let percent = meterPercent {
                    Capsule().fill(meterInk).frame(width: size * 0.11, height: size * 0.34)
                        .rotationEffect(.degrees(Double(percent) * 1.48 - 74), anchor: .bottom)
                        .offset(y: size * 0.04)
                }
                if symbol == ChirpMark.symbol, let dot {
                    Circle().fill(dot).frame(width: size * 0.16, height: size * 0.16)
                        .offset(x: size * 0.25, y: -size * 0.17)
                }
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
        } else {
            AppSymbol(name: symbol, dot: dot)
        }
    }
}
