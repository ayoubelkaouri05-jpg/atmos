import Foundation

/// Client d'Open-Meteo (gratuit pour un usage non commercial, sans clé).
struct WeatherService: Sendable {
    static let endpoint = "https://api.open-meteo.com/v1/forecast"

    let client: HTTPClient

    init(client: HTTPClient = URLSessionHTTPClient()) { self.client = client }

    static func url(for coordinate: Coordinate) -> URL {
        let c = coordinate.privacyRounded
        var components = URLComponents(string: endpoint)!
        components.queryItems = [
            .init(name: "latitude", value: String(c.latitude)),
            .init(name: "longitude", value: String(c.longitude)),
            .init(name: "current", value: "temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,pressure_msl"),
            .init(name: "hourly", value: "temperature_2m,relative_humidity_2m,apparent_temperature,precipitation_probability,precipitation,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,uv_index,is_day,pressure_msl"),
            .init(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,uv_index_max,precipitation_sum,precipitation_probability_max,wind_speed_10m_max,wind_gusts_10m_max"),
            .init(name: "minutely_15", value: "precipitation"),
            .init(name: "forecast_minutely_15", value: "12"),
            .init(name: "forecast_days", value: "8"),
            .init(name: "timezone", value: "auto"),
            .init(name: "timeformat", value: "unixtime"),
            .init(name: "temperature_unit", value: "celsius"),
            .init(name: "wind_speed_unit", value: "kmh"),
            .init(name: "precipitation_unit", value: "mm"),
        ]
        return components.url!
    }

    func forecast(for place: Place, now: Date = Date()) async throws -> WeatherSnapshot {
        do {
            return try await attempt(place, now)
        } catch let error as AtmosError where error.isTransient {
            try await Task.sleep(nanoseconds: 800_000_000)
            return try await attempt(place, now)
        }
    }

    private func attempt(_ place: Place, _ now: Date) async throws -> WeatherSnapshot {
        do {
            let (data, status) = try await client.get(Self.url(for: place.coordinate))
            try Self.validate(data, status)
            return try JSONDecoder().decode(OpenMeteoResponse.self, from: data).snapshot(place: place, fetchedAt: now)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw AtmosError.wrap(error)
        }
    }

    static func validate(_ data: Data, _ status: Int) throws {
        switch status {
        case 200..<300: return
        case 429:
            let reason = (try? JSONDecoder().decode(OpenMeteoFailure.self, from: data))?.reason ?? ""
            throw reason.contains("Daily") ? AtmosError.dailyQuota : AtmosError.rateLimited
        case 400:
            let failure = try? JSONDecoder().decode(OpenMeteoFailure.self, from: data)
            throw AtmosError.api(failure?.reason ?? "demande invalide")
        default: throw AtmosError.server(status)
        }
    }
}
