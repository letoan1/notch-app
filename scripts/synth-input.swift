// Sự kiện chuột / phím giả để đo CPU của Roost (dùng bởi scripts/perf-check.sh).
// Chỉ di chuột và nhấn Shift, không bấm chuột, không gõ chữ. Terminal cần quyền Trợ năng.
//   synth-input far <giây>     chuột chạy vòng ở giữa màn hình chính, xa notch
//   synth-input near <giây>    chuột quét ngang ngay dưới notch (gần nhưng không mở)
//   synth-input hover <giây>   chuột lắc nhẹ trên notch (notch mở theo hover)
//   synth-input keys <giây>    nhấn Shift trái / phải ~8 lần mỗi giây
//   synth-input where          in vị trí chuột hiện tại "x y"
//   synth-input move <x> <y>   đặt chuột về một điểm
import CoreGraphics
import Foundation

let args = Array(CommandLine.arguments.dropFirst())
let mode = args.first ?? ""
let secs = args.count > 1 ? Double(args[1]) ?? 10 : 10
let screen = CGDisplayBounds(CGMainDisplayID())  // gốc trên trái, đơn vị điểm

func move(_ p: CGPoint) {
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?
        .post(tap: .cghidEventTap)
}

/// Gọi `point(t)` ~120 lần mỗi giây trong `secs` giây.
func run(_ point: (Double) -> CGPoint) {
    let start = Date()
    var t = 0.0
    while Date().timeIntervalSince(start) < secs {
        move(point(t))
        t += 0.08
        usleep(8000)
    }
}

switch mode {
case "far":
    let c = CGPoint(x: screen.midX, y: screen.midY)
    run { CGPoint(x: c.x + 150 * cos($0), y: c.y + 150 * sin($0)) }
case "near":
    run { CGPoint(x: screen.midX + 200 * sin($0 / 2), y: screen.minY + 90) }
case "hover":
    run { CGPoint(x: screen.midX + 12 * cos($0), y: screen.minY + 50 + 8 * sin($0)) }
case "keys":
    let keys: [CGKeyCode] = [56, 60]
    let start = Date()
    var i = 0
    while Date().timeIntervalSince(start) < secs {
        let k = keys[i % 2]
        i += 1
        let down = CGEvent(keyboardEventSource: nil, virtualKey: k, keyDown: true)!
        down.type = .flagsChanged
        down.flags = .maskShift
        down.post(tap: .cghidEventTap)
        usleep(60000)
        let up = CGEvent(keyboardEventSource: nil, virtualKey: k, keyDown: false)!
        up.type = .flagsChanged
        up.flags = []
        up.post(tap: .cghidEventTap)
        usleep(65000)
    }
case "where":
    let p = CGEvent(source: nil)?.location ?? .zero
    print(Int(p.x), Int(p.y))
case "move":
    guard args.count == 3, let x = Double(args[1]), let y = Double(args[2]) else { exit(2) }
    move(CGPoint(x: x, y: y))
default:
    print("usage: synth-input far|near|hover|keys <seconds> | where | move <x> <y>")
    exit(2)
}
