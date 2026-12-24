#if DEBUG
import Foundation

/// Données d'aperçu pour Xcode et les tests visuels. Exclues de la version installée.
enum PreviewData {
    static let place = Place(name: "Paris", region: "Île-de-France", country: "France",
                             coordinate: Coordinate(latitude: 48.86, longitude: 2.35), source: .device)

    static let date = Date(timeIntervalSince1970: 1_798_117_800) // 24 décembre 2026, 14:10 à Paris

    /// Dépression au nord-ouest, anticyclone au sud-est : une situation d'hiver ordinaire.
    static let chart: IsobarChart = {
        let rows = PressureGrid.rows, columns = PressureGrid.columns
        let values = (0..<rows).flatMap { r in
            (0..<columns).map { c -> Double in
                let x = -950 + 1900 * Double(c) / Double(columns - 1), y = -1500 + 3000 * Double(r) / Double(rows - 1)
                let low = 30 * exp(-(pow(x - 330, 2) + pow(y + 180, 2)) / 480_000)
                let high = 14 * exp(-(pow(x - 760, 2) + pow(y - 900, 2)) / 420_000)
                return 1015 - low + high + y / 260
            }
        }
        return IsobarTracer.chart(for: PressureField(schema: 1, center: place.coordinate, fetchedAt: date,
                                                     rows: rows, columns: columns, values: values))
    }()

    static func snapshot(code: Int = 3, isDay: Bool = true, temperature: Double = 7,
                         rainFrom: Int? = 3, city: String = "Paris") -> WeatherSnapshot {
        let midnight = Date(timeIntervalSince1970: 1_798_066_800)
        let hours: [HourForecast] = (0..<192).map { i in
            let h = i % 24
            let wave = 3.4 * cos(Double(h - 15) / 24 * 2 * .pi)
            let offset = i - 14
            let wet = rainFrom.map { offset >= $0 && offset < $0 + 5 } ?? false
            let day = (9...16).contains(h)
            return HourForecast(
                date: midnight.addingTimeInterval(Double(i) * 3600),
                temperature: temperature - 3 + wave, apparentTemperature: temperature - 6 + wave,
                humidity: 82, precipitation: wet ? [0.3, 0.9, 1.6, 0.8, 0.2][offset - rainFrom!] : 0,
                precipitationProbability: wet ? [45, 70, 85, 60, 40][offset - rainFrom!] : 8,
                code: WeatherCode(rawValue: wet ? 61 : (offset < 8 ? code : 2)), isDay: day,
                windSpeed: 16, windDirection: 230, windGusts: 34, uvIndex: day ? 0.6 : 0,
                pressure: 1012 - 7 * sin(Double(i - 8) / 30 * .pi))
        }
        let codes = [61, 3, 2, 0, 71, 80, 3, 2]
        let highs = [8.2, 6.4, 5.1, 3.8, 1.9, 5.6, 9.2, 10.1], lows = [2.6, 1.8, -0.4, -2.7, -1.6, 0.8, 4.3, 5.2]
        let days: [DayForecast] = (0..<8).map { i in
            let start = midnight.addingTimeInterval(Double(i) * 86400)
            return DayForecast(
                date: start, code: WeatherCode(rawValue: codes[i]), minimum: lows[i], maximum: highs[i],
                precipitationSum: [3.8, 0.2, 0, 0, 2.1, 4.4, 0.4, 0][i],
                precipitationProbability: [85, 20, 5, 0, 60, 75, 25, 10][i],
                windSpeedMax: 21, windGustsMax: 44, uvIndexMax: 0.8, humidityMean: 80,
                sunrise: start.addingTimeInterval(31320), sunset: start.addingTimeInterval(60960))
        }
        return WeatherSnapshot(
            schema: WeatherSnapshot.currentSchema,
            place: Place(name: city, region: place.region, country: place.country,
                         coordinate: place.coordinate, source: .device),
            timeZoneIdentifier: "Europe/Paris", fetchedAt: date.addingTimeInterval(-240),
            current: CurrentWeather(date: date.addingTimeInterval(-600), temperature: temperature,
                                    apparentTemperature: temperature - 4, humidity: 82, precipitation: 0,
                                    code: WeatherCode(rawValue: code), isDay: isDay,
                                    windSpeed: 16, windDirection: 230, windGusts: 34, pressure: 1008),
            hourly: hours, daily: days, quarterHours: [])
    }
}
#endif
