import SwiftUI

enum RaceSky: String, Codable, CaseIterable {
    case local, live, sun, sunset, night, rain, storm
    var title: String {
        switch self {
        case .local: return L("Theo giờ máy", "Local time")
        case .live: return L("Thời tiết thật", "Live weather")
        case .sun: return L("Nắng", "Sun")
        case .sunset: return L("Hoàng hôn", "Sunset")
        case .night: return L("Đêm", "Night")
        case .rain: return L("Mưa", "Rain")
        case .storm: return L("Giông", "Storm")
        }
    }
    var wet: Bool { self == .rain || self == .storm }
    var tint: Color {
        switch self {
        case .storm: return .indigo
        case .sunset: return Color(red: 0.88, green: 0.49, blue: 0.43)
        case .night: return .blue
        case .rain: return .cyan
        case .local, .live, .sun: return Racing.silver
        }
    }
    static func daylight(hour: Int) -> Self {
        switch hour { case 6..<17: return .sun; case 17..<19: return .sunset; default: return .night }
    }
    static func observed(code: Int, day: Bool) -> Self {
        if code >= 95 { return .storm }
        if (51...86).contains(code) { return .rain }
        return day ? .sun : .night
    }
}

/// Chỉ tra thành phố do người dùng nhập, không xin quyền vị trí. Làm mới khi mở đường đua.
@MainActor
final class CircuitWeather: ObservableObject {
    static let shared = CircuitWeather()
    private struct Place: Decodable { let name: String; let latitude, longitude: Double; let country: String? }
    private struct Matches: Decodable { let results: [Place]? }
    private struct Conditions: Decodable {
        struct Now: Decodable { let weather_code, is_day: Int }
        let current: Now
    }
    @Published private(set) var status = ""
    @Published private(set) var sky: RaceSky?
    private var lastRequest = Date.distantPast
    private var query = ""
    private var task: Task<Void, Never>?

    func resolve(_ options: RaceOptions.Values) -> RaceSky {
        guard !RaceOptions.shared.minimal, RaceOptions.shared.dynamicWeather else { return .sun }
        if options.weather == .live && query == options.city, let sky { return sky }
        if options.weather == .local || options.weather == .live {
            return .daylight(hour: Calendar.current.component(.hour, from: .now))
        }
        return options.weather
    }

    func refresh(force: Bool = false) {
        let options = RaceOptions.active
        guard !RaceOptions.shared.minimal, RaceOptions.shared.dynamicWeather, options.weather == .live, !options.city.isEmpty, Theme.isF1 else {
            task?.cancel()
            status = ""; query = ""; sky = nil
            return
        }
        guard force || query != options.city || Date().timeIntervalSince(lastRequest) >= 1800 else { return }
        task?.cancel()
        query = options.city
        lastRequest = Date()
        sky = nil
        status = L("Đang lấy thời tiết…", "Checking weather…")
        task = Task { [city = query] in
            do {
                let found: Matches = try await load("https://geocoding-api.open-meteo.com/v1/search",
                                                    ["name": city, "count": "1"])
                try Task.checkCancellation()
                guard let place = found.results?.first else { throw URLError(.badURL) }
                let result: Conditions = try await load("https://api.open-meteo.com/v1/forecast",
                    ["latitude": String(place.latitude), "longitude": String(place.longitude), "current": "weather_code,is_day"])
                try Task.checkCancellation()
                let mode = RaceSky.observed(code: result.current.weather_code, day: result.current.is_day == 1)
                sky = mode
                status = [place.name, place.country, mode.title].compactMap { $0 }.joined(separator: ", ")
            } catch {
                guard !Task.isCancelled else { return }
                status = L("Không lấy được thời tiết, đang dùng giờ máy.", "Weather unavailable. Using local time.")
            }
        }
    }

    private func load<T: Decodable>(_ url: String, _ params: [String:String]) async throws -> T {
        var parts = URLComponents(string: url)!
        parts.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let endpoint = parts.url else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: endpoint, timeoutInterval: 8))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

struct TrackSky: View {
    @ObservedObject private var weather = CircuitWeather.shared
    @ObservedObject private var options = RaceOptions.shared
    var override: RaceSky?
    var running = false
    var body: some View {
        let sky = override ?? weather.resolve(options.value)
        ZStack(alignment: .bottomLeading) {
            EllipticalGradient(colors: [sky.tint.opacity(0.085), .clear],
                               center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            if sky.wet && running && RaceOptions.motion {
                TimelineView(.animation(minimumInterval: 1/16)) { tick in
                    particles(sky, tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 8))
                }
            } else { particles(sky, 0) }
            if sky.wet {
                Text(sky == .storm ? "WET" : "INTER").font(.system(size: 8, weight: .black).italic())
                    .foregroundStyle(sky == .storm ? Color.cyan : Color.green).padding(4)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 7)).allowsHitTesting(false)
        .onAppear { if override == nil { weather.refresh() } }
    }

    private func particles(_ sky: RaceSky, _ time: Double) -> some View {
        Canvas { ctx, size in
            if sky.wet {
                for i in 0..<(sky == .rain ? 27 : 52) {
                    let y = (Double(i)*0.421 + time * (i % 2 == 0 ? 1.25 : 1.75)).truncatingRemainder(dividingBy: 1)
                    let x = (Double(i)*0.618).truncatingRemainder(dividingBy: 1) * (size.width + 32) - y*32
                    let point = CGPoint(x: x, y: y * size.height)
                    var path = Path()
                    path.move(to: point); path.addLine(to: CGPoint(x: x - 2, y: point.y + 6))
                    ctx.stroke(path, with: .color(.white.opacity(0.22)), lineWidth: 0.8)
                }
                if sky == .storm && time > 3 && time < 3.6 {
                    ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.13*sin((time-3)*5.2))))
                }
            } else if sky == .night {
                for i in 0..<9 {
                    let x = CGFloat(i+1)*size.width/10
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: 3, width: 2, height: 2)), with: .color(.white.opacity(0.8)))
                    ctx.fill(Path(ellipseIn: CGRect(x: x-7, y: 0, width: 16, height: 10)), with: .color(.cyan.opacity(0.08)))
                }
            }
        }
    }
}
