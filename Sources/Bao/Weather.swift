import Foundation

enum WeatherKind: String, CaseIterable {
    case sunny, cloudy, rain, snow, storm, night

    var title: String {
        switch self {
        case .sunny: return "Sunny"
        case .cloudy: return "Cloudy"
        case .rain: return "Rain"
        case .snow: return "Snow"
        case .storm: return "Thunderstorm"
        case .night: return "Night"
        }
    }

    var emoji: String {
        switch self {
        case .sunny: return "☀️"
        case .cloudy: return "☁️"
        case .rain: return "🌧"
        case .snow: return "❄️"
        case .storm: return "⛈"
        case .night: return "🌙"
        }
    }

    /// Maps WMO weather codes (used by Open-Meteo) to a mood.
    static func from(code: Int, isDay: Bool) -> WeatherKind {
        switch code {
        case 51...67, 80...82: return .rain
        case 71...77, 85, 86: return .snow
        case 95...99: return .storm
        case 2, 3, 45, 48: return isDay ? .cloudy : .night
        default: return isDay ? .sunny : .night
        }
    }
}

struct WeatherInfo {
    var kind: WeatherKind
    var temperature: Double
    var unit: String
    var place: String
}

/// Location by city name (Open-Meteo geocoding) or by IP; weather from Open-Meteo. No API keys needed.
final class WeatherService {
    private struct Coords { var lat: Double; var lon: Double; var name: String }

    private struct GeoResponse: Decodable {
        struct R: Decodable { let latitude: Double; let longitude: Double; let name: String; let country: String? }
        let results: [R]?
    }
    private struct IPApi: Decodable { let latitude: Double?; let longitude: Double?; let city: String? }
    private struct Forecast: Decodable {
        struct Current: Decodable { let temperature_2m: Double; let weather_code: Int; let is_day: Int }
        let current: Current
    }

    var city: String? {
        get { UserDefaults.standard.string(forKey: "city") }
        set { UserDefaults.standard.set(newValue, forKey: "city") }
    }

    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 15
        return URLSession(configuration: c)
    }()

    func fetch() async throws -> WeatherInfo {
        let coords = try await locate()
        let fahrenheit = Locale.current.measurementSystem == .us
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        comps.queryItems = [
            .init(name: "latitude", value: String(coords.lat)),
            .init(name: "longitude", value: String(coords.lon)),
            .init(name: "current", value: "temperature_2m,weather_code,is_day"),
            .init(name: "temperature_unit", value: fahrenheit ? "fahrenheit" : "celsius"),
        ]
        let (data, _) = try await session.data(from: comps.url!)
        let f = try JSONDecoder().decode(Forecast.self, from: data)
        return WeatherInfo(kind: .from(code: f.current.weather_code, isDay: f.current.is_day == 1),
                           temperature: f.current.temperature_2m,
                           unit: fahrenheit ? "°F" : "°C",
                           place: coords.name)
    }

    private func locate() async throws -> Coords {
        if let city, !city.trimmingCharacters(in: .whitespaces).isEmpty {
            var comps = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
            comps.queryItems = [.init(name: "name", value: city), .init(name: "count", value: "1")]
            let (data, _) = try await session.data(from: comps.url!)
            if let r = try JSONDecoder().decode(GeoResponse.self, from: data).results?.first {
                return Coords(lat: r.latitude, lon: r.longitude, name: r.name)
            }
            throw URLError(.cannotFindHost)
        }
        // Approximate location from IP address (no permission prompt needed).
        for urlString in ["https://ipapi.co/json/", "https://ipwho.is/"] {
            if let url = URL(string: urlString),
               let (data, _) = try? await session.data(from: url),
               let r = try? JSONDecoder().decode(IPApi.self, from: data),
               let lat = r.latitude, let lon = r.longitude {
                return Coords(lat: lat, lon: lon, name: r.city ?? "Here")
            }
        }
        throw URLError(.cannotConnectToHost)
    }
}
