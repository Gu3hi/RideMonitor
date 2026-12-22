// Modified 2026-12-22 for RideMonitor, an unofficial derivative of NinebotDash.
// Added 2026-12-22; adapted from AntBMSReader for the private Ride Monitor build.
import Foundation
import Combine

struct MonitorCity: Codable, Identifiable, Equatable {
    let id: Int
    let name: String
    let admin1: String?
    let admin2: String?
    let latitude: Double
    let longitude: Double
    static let nanyang = MonitorCity(id: 1799629, name: "南阳市", admin1: "河南", admin2: "南阳市",
                              latitude: 33.00524, longitude: 112.54659)
}

struct MonitorOutdoorReading: Codable {
    let celsius: Double
    let observed: Date
    func usable(at date: Date) -> Bool {
        (-300...3600).contains(date.timeIntervalSince(observed)) && celsius.isFinite
    }
}

@MainActor final class MonitorCityWeather: ObservableObject {
    @Published var enabled = UserDefaults.standard.bool(forKey: "rm.monitor.weather") {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "rm.monitor.weather")
            if enabled { refresh(force: true) }
        }
    }
    @Published private(set) var city: MonitorCity
    @Published private(set) var reading: MonitorOutdoorReading?
    @Published private(set) var loading = false
    @Published private(set) var failed = false
    private var lastAttempt = Date.distantPast
    var fresh: MonitorOutdoorReading? {
        guard let reading, reading.usable(at: Date()) else { return nil }
        return reading
    }

    init() {
        city = UserDefaults.standard.data(forKey: "rm.monitor.city").flatMap {
            try? JSONDecoder().decode(MonitorCity.self, from: $0)
        } ?? .nanyang
        reading = UserDefaults.standard.data(forKey: "rm.monitor.outdoor").flatMap {
            try? JSONDecoder().decode(MonitorOutdoorReading.self, from: $0)
        }
    }

    func select(_ new: MonitorCity) {
        guard !loading else { return }
        reading = nil
        UserDefaults.standard.removeObject(forKey: "rm.monitor.outdoor")
        city = new
        UserDefaults.standard.set(try? JSONEncoder().encode(new), forKey: "rm.monitor.city")
        refresh(force: true)
    }

    func refresh(force: Bool = false) {
        guard enabled, !loading, force || Date().timeIntervalSince(lastAttempt) > (failed ? 180 : 900) else { return }
        loading = true
        lastAttempt = Date()
        Task { @MainActor in
            defer { loading = false }
            do {
                let value = try await Self.forecast(city)
                guard enabled, value.usable(at: Date()) else { failed = true; return }
                reading = value
                UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: "rm.monitor.outdoor")
                failed = false
            } catch { failed = true }
        }
    }

    static func search(_ query: String) async throws -> [MonitorCity] {
        struct Results: Decodable { let results: [MonitorCity]? }
        var url = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        url.queryItems = [URLQueryItem(name: "name", value: query), .init(name: "language", value: "zh"),
                          .init(name: "countryCode", value: "CN"), .init(name: "count", value: "12")]
        let results: Results = try await load(url.url!)
        return results.results ?? []
    }

    static func forecast(_ city: MonitorCity) async throws -> MonitorOutdoorReading {
        struct Report: Decodable {
            struct Value: Decodable { let time: Double; let temperature_2m: Double }
            let current: Value
        }
        let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(city.latitude)&longitude=\(city.longitude)&current=temperature_2m&timeformat=unixtime")!
        let report: Report = try await load(url)
        return MonitorOutdoorReading(celsius: report.current.temperature_2m, observed: Date(timeIntervalSince1970: report.current.time))
    }

    private static func load<T: Decodable>(_ url: URL) async throws -> T {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 12))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
