import Foundation
#if canImport(AtmosCore)
@testable import AtmosCore
#else
@testable import ATMOS
#endif

/// Jeu d'essai déterministe au format exact d'Open-Meteo. Réservé aux tests.
enum Fixtures {
    /// Jeudi 24 décembre 2026, 00:00 à Paris.
    static let midnight: TimeInterval = 1_798_066_800
    static let place = Place(name: "Paris", region: "Île-de-France", country: "France",
                             coordinate: Coordinate(latitude: 48.8566, longitude: 2.3522), source: .device)

    static func json(currentHour: Int = 14, currentMinute: Int = 15,
                     currentCode: Int = 3, currentRain: Double = 0,
                     hourlyRain: (Int) -> Double = { _ in 0 },
                     hourlyProbability: (Int) -> Double = { _ in 5 },
                     hourlyCode: (Int) -> Int = { _ in 3 },
                     hourlyTemperature: (Int) -> Double = { 4 + 3 * sin(Double($0 - 8) / 24 * 2 * .pi) },
                     gusts: (Int) -> Double = { _ in 22 },
                     quarters: [Double] = Array(repeating: 0, count: 12)) -> Data {
        let hours = 0..<192
        let now = midnight + Double(currentHour * 3600 + currentMinute * 60)
        let days = 0..<8
        var object: [String: Any] = [
            "latitude": 48.8, "longitude": 2.3, "utc_offset_seconds": 3600, "timezone": "Europe/Paris",
        ]
        object["current"] = [
            "time": Int(now), "interval": 900, "temperature_2m": 6.6, "relative_humidity_2m": 81,
            "apparent_temperature": 3.2, "is_day": 1, "precipitation": currentRain, "weather_code": currentCode,
            "wind_speed_10m": 14.4, "wind_direction_10m": 230, "wind_gusts_10m": 31.0, "pressure_msl": 1016.2,
        ] as [String: Any]
        object["hourly"] = [
            "time": hours.map { Int(midnight) + $0 * 3600 },
            "temperature_2m": hours.map(hourlyTemperature),
            "relative_humidity_2m": hours.map { _ in 80 },
            "apparent_temperature": hours.map { hourlyTemperature($0) - 3 },
            "precipitation_probability": hours.map(hourlyProbability),
            "precipitation": hours.map(hourlyRain),
            "weather_code": hours.map(hourlyCode),
            "wind_speed_10m": hours.map { _ in 12.0 },
            "wind_direction_10m": hours.map { _ in 225 },
            "wind_gusts_10m": hours.map(gusts),
            "pressure_msl": hours.map { 1016.0 - Double($0) * 0.5 },
            "uv_index": hours.map { $0 == 191 ? NSNull() as Any : 0.4 as Any },
            "is_day": hours.map { (9...16).contains($0 % 24) ? 1 : 0 },
        ] as [String: Any]
        object["daily"] = [
            "time": days.map { Int(midnight) + $0 * 86400 },
            "weather_code": days.map { _ in 61 },
            "temperature_2m_max": days.map { 8.0 + Double($0) },
            "temperature_2m_min": days.map { 1.0 + Double($0) },
            "sunrise": days.map { Int(midnight) + $0 * 86400 + 31320 },
            "sunset": days.map { Int(midnight) + $0 * 86400 + 60960 },
            "uv_index_max": days.map { _ in 0.8 },
            "precipitation_sum": days.map { _ in 2.4 },
            "precipitation_probability_max": days.map { _ in 65 },
            "wind_speed_10m_max": days.map { _ in 21.0 },
            "wind_gusts_10m_max": days.map { _ in 44.0 },
        ] as [String: Any]
        let slot = (now / 900).rounded(.down) * 900
        object["minutely_15"] = [
            "time": quarters.indices.map { Int(slot) + $0 * 900 },
            "precipitation": quarters,
        ] as [String: Any]
        return try! JSONSerialization.data(withJSONObject: object)
    }

    static func now(hour: Int = 14, minute: Int = 20) -> Date {
        Date(timeIntervalSince1970: midnight + Double(hour * 3600 + minute * 60))
    }

    static func snapshot(_ data: Data = json(), at date: Date = now(), place: Place = place) throws -> WeatherSnapshot {
        try JSONDecoder().decode(OpenMeteoResponse.self, from: data).snapshot(place: place, fetchedAt: date)
    }
}

actor CallLog {
    private(set) var urls: [URL] = []
    func add(_ url: URL) { urls.append(url) }
}

struct StubClient: HTTPClient {
    let log = CallLog()
    let handler: @Sendable (URL) throws -> (Data, Int)
    func get(_ url: URL) async throws -> (data: Data, status: Int) {
        await log.add(url)
        return try handler(url)
    }
}

func temporaryDirectory() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
