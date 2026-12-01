import SwiftUI

// Biểu tượng Chirp vẽ theo logo của Chirp: bậc thang ba nấc, ô vuông nhỏ ở nấc cao nhất.
// Toạ độ gốc lấy từ logo (300 × 219), co giãn giữ tỉ lệ vào khung được cho.

private enum ChirpGeometry {
    static let box = CGSize(width: 300, height: 219)
    static let steps: [CGPoint] = [(0, 219), (0, 144), (84, 144), (84, 72), (180, 72), (180, 0), (300, 0), (300, 219)]
        .map { CGPoint(x: $0.0, y: $0.1) }
    /// Góc lõm (chân mỗi nấc) bo nhỏ hơn góc lồi.
    static let concave: Set<Int> = [2, 4]
    static let dot = CGRect(x: 226, y: 28, width: 43, height: 43)
    /// Lỗ khoét to hơn chấm màu một chút để cỡ nhỏ vẫn thấy.
    static let hole = CGRect(x: 220, y: 24, width: 54, height: 54)

    static func fit(_ rect: CGRect) -> CGAffineTransform {
        let s = min(rect.width / box.width, rect.height / box.height)
        let x = rect.midX - box.width * s / 2, y = rect.midY - box.height * s / 2
        return CGAffineTransform(translationX: x, y: y).scaledBy(x: s, y: s)
    }
}

/// Khối bậc thang. `hole`: khoét ô vuông (bản một màu); tô bằng FillStyle(eoFill: true).
struct ChirpStepsShape: Shape {
    var hole = true

    func path(in rect: CGRect) -> Path {
        let pts = ChirpGeometry.steps
        var p = Path()
        let last = pts[pts.count - 1]
        p.move(to: CGPoint(x: (last.x + pts[0].x) / 2, y: (last.y + pts[0].y) / 2))
        for i in pts.indices {
            p.addArc(tangent1End: pts[i], tangent2End: pts[(i + 1) % pts.count],
                     radius: ChirpGeometry.concave.contains(i) ? 12 : 20)
        }
        p.closeSubpath()
        if hole { p.addRoundedRect(in: ChirpGeometry.hole, cornerSize: CGSize(width: 12, height: 12)) }
        return p.applying(ChirpGeometry.fit(rect))
    }
}

struct ChirpDotShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path(roundedRect: ChirpGeometry.dot, cornerSize: CGSize(width: 10, height: 10))
            .applying(ChirpGeometry.fit(rect))
    }
}

/// Logo Chirp theo màu chữ hiện tại. `dot` nil: ô vuông là lỗ khoét; có màu: tô ô vuông bằng màu đó.
struct ChirpMark: View {
    /// Tên giả dùng chung chỗ với tên SF Symbol (NotchAction.symbol, PaneID.symbol).
    static let symbol = "roost.chirp"
    static let green = Color(red: 0.094, green: 0.298, blue: 0.224)
    static let yellow = Color(red: 0.976, green: 0.835, blue: 0.282)

    var dot: Color? = nil

    var body: some View {
        ZStack {
            ChirpStepsShape(hole: dot == nil).fill(ForegroundStyle(), style: FillStyle(eoFill: true))
            if let dot { ChirpDotShape().fill(dot) }
        }
    }
}

/// Image(systemName:) cộng thêm các icon tự vẽ; icon tự vẽ lấy cỡ theo font như SF Symbol.
struct AppSymbol: View {
    let name: String
    var dot: Color? = nil

    var body: some View {
        if name == ChirpMark.symbol {
            Image(systemName: "square.fill").opacity(0)
                .overlay(ChirpMark(dot: dot).scaleEffect(1.22, anchor: .bottom))   // logo dẹt: nới lên trên cho cân hàng
        } else {
            Image(systemName: name)
        }
    }
}
