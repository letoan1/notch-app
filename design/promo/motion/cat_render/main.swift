import AppKit
import ImageIO
import UniformTypeIdentifiers

// Biên dịch: swiftc -O -module-name CatRender ../../../../Sources/KuroCatEngine/*.swift main.swift -o catrender
// Chạy: catrender public/cat src/catPath.ts ../../Resources/DesktopPet/Tam-The.kurocat (từ design/promo)
// Xuất mèo trên bàn phím (engine thật của Roost) thành chuỗi PNG 60 fps: chuột lượn quanh mèo rồi gõ phím.
// Toạ độ "màn hình" = khung video 1920x1080 (y hướng lên như AppKit). Ghi kèm đường chuột ra TS cho Remotion.
let args = CommandLine.arguments
let outDir = args[1], tsOut = args[2], skinPath = args[3]
let CAT = CGRect(x: 760 - 342, y: 470 - 304, width: 684, height: 608)   // khung mèo trong video (y hướng xuống)
let PX = 2.0                                                             // điểm ảnh mỗi px video
let N = 230, WARM = 90

func smooth(_ x: Double) -> Double { let t = max(0, min(1, x)); return t * t * (3 - 2 * t) }
// đường chuột (video, y xuống): phải → trên đầu mèo → trái → dưới trái → về phải, rồi đứng yên khi gõ
let pts: [(Double, CGPoint)] = [(0, CGPoint(x: 1500, y: 330)), (26, CGPoint(x: 1080, y: 150)), (50, CGPoint(x: 420, y: 230)),
                                 (74, CGPoint(x: 240, y: 600)), (98, CGPoint(x: 1000, y: 690)), (118, CGPoint(x: 1540, y: 640)), (999, CGPoint(x: 1540, y: 640))]
func pointer(_ f: Double) -> CGPoint {
    for i in 0..<(pts.count - 1) where f < pts[i + 1].0 {
        let (t0, a) = pts[i], (t1, b) = pts[i + 1]
        let k = smooth((f - t0) / (t1 - t0))
        return CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)
    }
    return pts.last!.1
}
let text = "git push origin main"
let codes: [Character: UInt16] = ["g": 5, "i": 34, "t": 17, " ": 49, "p": 35, "u": 32, "s": 1, "h": 4, "o": 31, "r": 15, "m": 46, "a": 0, "n": 45]
let typeStart = 126.0, perChar = 4.5   // khung 60 fps: phách 3,5 ở 100 BPM, mỗi phím một nốt móc ba
var events: [(Double, UInt16, Bool)] = []
for (i, c) in text.enumerated() {
    let t = typeStart + Double(i) * perChar
    events.append((t, codes[c]!, true)); events.append((t + 2.6, codes[c]!, false))
}

MainActor.assumeIsolated {
    let scene = RoostCatScene(pointer: CGPoint(x: 1500, y: 1080 - 330), now: 0)
    try! scene.showSkin(try! Data(contentsOf: URL(fileURLWithPath: skinPath)), id: "tam-the")
    let frame = CGRect(x: CAT.minX, y: 1080 - CAT.maxY, width: CAT.width, height: CAT.height)
    let W = Int(CAT.width * PX), H = Int(CAT.height * PX)
    var ts = "// Sinh bởi motion/cat_render (đường chuột theo khung 60 fps, toạ độ video)\nexport const CAT_RECT = { x: \(Int(CAT.minX)), y: \(Int(CAT.minY)), w: \(Int(CAT.width)), h: \(Int(CAT.height)) };\n"
    ts += "export const CAT_TYPE = { text: \(String(reflecting: text)), start: \(typeStart), per: \(perChar) };\nexport const CAT_PATH: [number, number][] = ["
    var ei = 0
    for i in -WARM..<N {
        let f = Double(i), now = 10 + f / 60
        while ei < events.count && events[ei].0 <= f { scene.key(events[ei].1, pressed: events[ei].2, now: now); ei += 1 }
        let p = pointer(max(0, f))
        scene.step(pointer: CGPoint(x: p.x, y: 1080 - p.y), frame: frame, now: now)
        guard i >= 0 else { continue }
        ts += "[\(Int(p.x)),\(Int(p.y))],"
        let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(H))
        ctx.scaleBy(x: CGFloat(W) / RoostCatScene.size.width, y: -CGFloat(H) / RoostCatScene.size.height)
        scene.draw(in: ctx)
        let url = URL(fileURLWithPath: "\(outDir)/c\(String(format: "%03d", i)).png")
        let dst = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dst, ctx.makeImage()!, nil)
        CGImageDestinationFinalize(dst)
    }
    ts += "];\n"
    try! ts.write(toFile: tsOut, atomically: true, encoding: .utf8)
}
