import SwiftUI

struct RacingCircuit: Decodable, Identifiable {
    let round: Int
    let name: String
    let race: String
    let route: CircuitRoute

    var id: Int { round }

    private enum CodingKeys: String, CodingKey { case round, name, race, points }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        round = try fields.decode(Int.self, forKey: .round)
        name = try fields.decode(String.self, forKey: .name)
        race = try fields.decode(String.self, forKey: .race)
        let coordinates = try fields.decode([[CGFloat]].self, forKey: .points)
        guard coordinates.allSatisfy({ $0.count == 2 && $0.allSatisfy(\.isFinite) }),
              let route = CircuitRoute(points: coordinates.map { CGPoint(x: $0[0], y: $0[1]) }) else {
            throw DecodingError.dataCorruptedError(forKey: .points, in: fields, debugDescription: "Invalid circuit")
        }
        self.route = route
    }

    static let season: [RacingCircuit] = {
        guard let url = Racing.resources?.appendingPathComponent("F1-Circuits-2026.json"),
              let data = try? Data(contentsOf: url),
              let circuits = try? JSONDecoder().decode([Self].self, from: data) else { return [] }
        return circuits
    }()
}

struct CircuitRoute {
    private let points: [CGPoint]
    private let distances: [CGFloat]
    private let length: CGFloat
    private let bounds: CGRect

    init?(points: [CGPoint]) {
        guard points.count > 2, let first = points.first, points.last == first else { return nil }
        var path = Path()
        path.addLines(points)
        let bounds = path.boundingRect
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        var distances: [CGFloat] = [0]
        for (start, end) in zip(points, points.dropFirst()) {
            distances.append(distances[distances.count - 1] + hypot(end.x - start.x, end.y - start.y))
        }
        self.points = points
        self.distances = distances
        self.bounds = bounds
        length = distances[distances.count - 1]
    }

    func projection(in size: CGSize, inset: CGFloat) -> CGAffineTransform {
        let scale = max(0.001, min((size.width - 2 * inset) / bounds.width, (size.height - 2 * inset) / bounds.height))
        return CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                 tx: size.width / 2 - bounds.midX * scale,
                                 ty: size.height / 2 - bounds.midY * scale)
    }

    func outline(using projection: CGAffineTransform) -> Path {
        Path { $0.addLines(points.map { $0.applying(projection) }) }
    }

    func traced(to fraction: Double, using projection: CGAffineTransform) -> (path: Path, marker: CGPoint) {
        let sample = sample(at: fraction)
        let marker = sample.point.applying(projection)
        let path = Path { path in
            path.addLines(points[..<sample.end].map { $0.applying(projection) })
            path.addLine(to: marker)
        }
        return (path, marker)
    }

    func point(at fraction: Double) -> CGPoint { sample(at: fraction).point }

    func heading(at fraction: Double) -> Angle {
        let span = 0.006
        let behind = point(at: fraction >= span ? fraction - span : fraction + 1 - span)
        let ahead = point(at: fraction <= 1 - span ? fraction + span : fraction - 1 + span)
        return .radians(atan2(ahead.y - behind.y, ahead.x - behind.x))
    }

    private func sample(at fraction: Double) -> (end: Int, point: CGPoint) {
        let target = min(1, max(0, fraction)) * length
        guard let end = distances.firstIndex(where: { $0 > target }) else {
            return (points.count - 1, points[points.count - 1])
        }
        let start = points[end - 1]
        let next = points[end]
        let t = (target - distances[end - 1]) / (distances[end] - distances[end - 1])
        return (end, CGPoint(x: start.x + (next.x - start.x) * t, y: start.y + (next.y - start.y) * t))
    }

    /// Ở cầu vượt hoặc vạch đích, giữ nhánh gần vị trí đang kéo nếu hai cạnh sát nhau.
    func progress(near location: CGPoint, using projection: CGAffineTransform, previous: Double? = nil) -> Double {
        let pointer = location.applying(projection.inverted())
        var bestScore = CGFloat.infinity
        var bestProgress = 0.0
        for index in points.indices.dropLast() {
            let a = points[index]
            let b = points[index + 1]
            let dx = b.x - a.x, dy = b.y - a.y
            let squared = dx * dx + dy * dy
            guard squared > 0 else { continue }
            let t = min(1, max(0, ((pointer.x - a.x) * dx + (pointer.y - a.y) * dy) / squared))
            let candidate = (distances[index] + t * (distances[index + 1] - distances[index])) / length
            let proximity = hypot(pointer.x - (a.x + t * dx), pointer.y - (a.y + t * dy)) * projection.a
            let tieBreak = previous.map { abs(candidate - $0) * 6 } ?? 0
            if proximity + tieBreak < bestScore {
                bestScore = proximity + tieBreak
                bestProgress = candidate
            }
        }
        return bestProgress
    }
}

/// Giữ chặng trong NowPlaying để việc mở lại notch hoặc dựng lại giao diện không đổi map.
@MainActor
final class RacingCircuitSelection: ObservableObject {
    @Published private(set) var current: RacingCircuit?
    private var recording: Track?
    private var remaining: [RacingCircuit] = []

    func observe(_ track: Track?) {
        let changed = track.map { recording?.isSameRecording(as: $0) != true } ?? (recording != nil)
        let wasTimed = recording.map { $0.duration.isFinite && $0.duration > 0 } ?? false
        recording = track
        if let track, track.duration.isFinite, track.duration > 0, changed || !wasTimed {
            randomize()
        }
    }

    func randomize() {
        if remaining.isEmpty {
            remaining = RacingCircuit.season.shuffled()
            if let current, remaining.last?.id == current.id, remaining.count > 1 {
                remaining.swapAt(0, remaining.count - 1)
            }
        }
        if let next = remaining.popLast() { current = next }
    }

    func select(_ circuit: RacingCircuit) {
        current = circuit
        remaining.removeAll { $0.id == circuit.id }
    }
}
