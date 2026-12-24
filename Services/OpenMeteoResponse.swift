import Foundation

/// Réponse brute d'Open-Meteo (`timeformat=unixtime`). Toute valeur peut être nulle selon le modèle.
struct OpenMeteoResponse: Decodable {
    struct Current: Decodable {
        let time: TimeInterval
        let temperature_2m: Double?
        let relative_humidity_2m: Double?
        let apparent_temperature: Double?
        let is_day: Int?
        let precipitation: Double?
        let weather_code: Int?
        let wind_speed_10m: Double?
        let wind_direction_10m: Double?
        let wind_gusts_10m: Double?
        let pressure_msl: Double?
    }
    struct Hourly: Decodable {
        let time: [TimeInterval]
        let temperature_2m: [Double?]
        let relative_humidity_2m: [Double?]?
        let apparent_temperature: [Double?]?
        let precipitation_probability: [Double?]?
        let precipitation: [Double?]?
        let weather_code: [Int?]?
        let wind_speed_10m: [Double?]?
        let wind_direction_10m: [Double?]?
        let wind_gusts_10m: [Double?]?
        let uv_index: [Double?]?
        let is_day: [Int?]?
        let pressure_msl: [Double?]?
    }
    struct Daily: Decodable {
        let time: [TimeInterval]
        let weather_code: [Int?]?
        let temperature_2m_max: [Double?]
        let temperature_2m_min: [Double?]
        let sunrise: [TimeInterval?]?
        let sunset: [TimeInterval?]?
        let uv_index_max: [Double?]?
        let precipitation_sum: [Double?]?
        let precipitation_probability_max: [Double?]?
        let wind_speed_10m_max: [Double?]?
        let wind_gusts_10m_max: [Double?]?
    }
    struct Quarter: Decodable {
        let time: [TimeInterval]
        let precipitation: [Double?]?
    }

    let timezone: String
    let utc_offset_seconds: Int
    let current: Current
    let hourly: Hourly
    let daily: Daily
    let minutely_15: Quarter?
}

struct OpenMeteoFailure: Decodable {
    let error: Bool
    let reason: String
}

extension OpenMeteoResponse {
    func snapshot(place: Place, fetchedAt: Date) throws -> WeatherSnapshot {
        guard let temperature = current.temperature_2m, let code = current.weather_code else {
            throw AtmosError.invalidResponse
        }

        // Open-Meteo donne la pluie cumulée sur l'heure PRÉCÉDENTE. La pluie du créneau 16 h – 17 h
        // porte donc l'étiquette 17 h : on la rattache ici au début du créneau.
        let hours: [HourForecast] = hourly.time.indices.compactMap { i in
            guard let t = hourly.temperature_2m.at(i) else { return nil }
            return HourForecast(
                date: Date(timeIntervalSince1970: hourly.time[i]),
                temperature: t,
                apparentTemperature: hourly.apparent_temperature?.at(i),
                humidity: hourly.relative_humidity_2m?.at(i),
                precipitation: hourly.precipitation?.at(i + 1),
                precipitationProbability: hourly.precipitation_probability?.at(i + 1),
                code: WeatherCode(rawValue: hourly.weather_code?.at(i) ?? -1),
                isDay: (hourly.is_day?.at(i) ?? 1) == 1,
                windSpeed: hourly.wind_speed_10m?.at(i),
                windDirection: hourly.wind_direction_10m?.at(i),
                windGusts: hourly.wind_gusts_10m?.at(i),
                uvIndex: hourly.uv_index?.at(i),
                pressure: hourly.pressure_msl?.at(i)
            )
        }

        let days: [DayForecast] = daily.time.indices.compactMap { i in
            guard let high = daily.temperature_2m_max.at(i), let low = daily.temperature_2m_min.at(i) else { return nil }
            let start = Date(timeIntervalSince1970: daily.time[i])
            let end = start.addingTimeInterval(24 * 3600)
            let humidity = hours.lazy.filter { $0.date >= start && $0.date < end }.compactMap(\.humidity)
            return DayForecast(
                date: start,
                code: WeatherCode(rawValue: daily.weather_code?.at(i) ?? -1),
                minimum: low,
                maximum: high,
                precipitationSum: daily.precipitation_sum?.at(i),
                precipitationProbability: daily.precipitation_probability_max?.at(i),
                windSpeedMax: daily.wind_speed_10m_max?.at(i),
                windGustsMax: daily.wind_gusts_10m_max?.at(i),
                uvIndexMax: daily.uv_index_max?.at(i),
                humidityMean: humidity.isEmpty ? nil : humidity.reduce(0, +) / Double(humidity.count),
                sunrise: daily.sunrise?.at(i).map(Date.init(timeIntervalSince1970:)),
                sunset: daily.sunset?.at(i).map(Date.init(timeIntervalSince1970:))
            )
        }
        guard !hours.isEmpty, !days.isEmpty else { throw AtmosError.invalidResponse }

        // Même convention pour les quarts d'heure : cumul des 15 minutes précédentes.
        let quarters: [QuarterHourRain] = (minutely_15.map { block in
            block.time.indices.compactMap { i in
                block.precipitation?.at(i).map {
                    QuarterHourRain(date: Date(timeIntervalSince1970: block.time[i] - 900), precipitation: $0)
                }
            }
        }) ?? []

        return WeatherSnapshot(
            schema: WeatherSnapshot.currentSchema,
            place: place,
            timeZoneIdentifier: timezone,
            fetchedAt: fetchedAt,
            current: CurrentWeather(
                date: Date(timeIntervalSince1970: current.time),
                temperature: temperature,
                apparentTemperature: current.apparent_temperature,
                humidity: current.relative_humidity_2m,
                precipitation: current.precipitation,
                code: WeatherCode(rawValue: code),
                isDay: (current.is_day ?? 1) == 1,
                windSpeed: current.wind_speed_10m,
                windDirection: current.wind_direction_10m,
                windGusts: current.wind_gusts_10m,
                pressure: current.pressure_msl
            ),
            hourly: hours,
            daily: days,
            quarterHours: quarters
        )
    }
}

private extension Array {
    /// Accès sûr à un tableau de valeurs optionnelles.
    func at<T>(_ index: Int) -> T? where Element == T? {
        indices.contains(index) ? self[index] : nil
    }
}
