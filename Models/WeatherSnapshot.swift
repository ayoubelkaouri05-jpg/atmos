import Foundation

struct CurrentWeather: Codable, Hashable, Sendable {
    let date: Date
    let temperature: Double
    let apparentTemperature: Double?
    let humidity: Double?
    let precipitation: Double?
    let code: WeatherCode
    let isDay: Bool
    let windSpeed: Double?
    let windDirection: Double?
    let windGusts: Double?
    /// Pression réduite au niveau de la mer, en hPa.
    var pressure: Double?
}

/// Prévision pour le créneau `[date, date + 1 h[`.
struct HourForecast: Codable, Hashable, Identifiable, Sendable {
    let date: Date
    let temperature: Double
    let apparentTemperature: Double?
    let humidity: Double?
    /// Cumul attendu pendant l'heure qui commence à `date`, en mm.
    let precipitation: Double?
    /// Probabilité (0 à 100) pendant l'heure qui commence à `date`.
    let precipitationProbability: Double?
    let code: WeatherCode
    let isDay: Bool
    let windSpeed: Double?
    let windDirection: Double?
    let windGusts: Double?
    let uvIndex: Double?
    var pressure: Double?

    var id: Date { date }
}

struct DayForecast: Codable, Hashable, Identifiable, Sendable {
    /// Minuit, heure locale du lieu.
    let date: Date
    let code: WeatherCode
    let minimum: Double
    let maximum: Double
    let precipitationSum: Double?
    let precipitationProbability: Double?
    let windSpeedMax: Double?
    let windGustsMax: Double?
    let uvIndexMax: Double?
    let humidityMean: Double?
    let sunrise: Date?
    let sunset: Date?

    var id: Date { date }
}

/// Cumul de pluie pendant le quart d'heure `[date, date + 15 min[`, en mm.
struct QuarterHourRain: Codable, Hashable, Sendable {
    let date: Date
    let precipitation: Double
}

/// Instantané partagé entre l'app et les widgets par l'App Group.
struct WeatherSnapshot: Codable, Hashable, Sendable {
    static let currentSchema = 1

    let schema: Int
    let place: Place
    let timeZoneIdentifier: String
    let fetchedAt: Date
    let current: CurrentWeather
    let hourly: [HourForecast]
    let daily: [DayForecast]
    let quarterHours: [QuarterHourRain]

    var timeZone: TimeZone { TimeZone(identifier: timeZoneIdentifier) ?? .current }

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }

    func age(at date: Date) -> TimeInterval { max(0, date.timeIntervalSince(fetchedAt)) }

    /// Heures à partir du créneau en cours.
    func hours(from date: Date, count: Int) -> [HourForecast] {
        Array(hourly.lazy.filter { $0.date.addingTimeInterval(3600) > date }.prefix(count))
    }

    /// Jours à partir d'aujourd'hui (fuseau du lieu).
    func days(from date: Date, count: Int) -> [DayForecast] {
        let start = calendar.startOfDay(for: date)
        // Marge de 2 h : un changement d'heure peut décaler le minuit renvoyé par l'API.
        return Array(daily.lazy.filter { $0.date.addingTimeInterval(7200) >= start }.prefix(count))
    }

    func today(at date: Date) -> DayForecast? { days(from: date, count: 1).first }

    /// Évolution attendue de la pression sur les trois prochaines heures.
    func pressureTrend(at date: Date) -> PressureTrend? {
        guard let now = conditions(at: date)?.pressure,
              let later = conditions(at: date.addingTimeInterval(3 * 3600))?.pressure else { return nil }
        return PressureTrend(change: later - now)
    }

    /// Conditions estimées à une date donnée.
    ///
    /// Tant que la mesure « current » a moins de 45 min, elle est utilisée telle quelle. Au-delà,
    /// la température est interpolée entre les deux heures prévues qui encadrent la date.
    /// Renvoie `nil` quand l'instantané ne couvre plus cette date : on n'invente rien.
    func conditions(at date: Date) -> CurrentWeather? {
        let delta = date.timeIntervalSince(current.date)
        if delta < 45 * 60, delta > -3600 { return current }
        guard let index = hourly.lastIndex(where: { $0.date <= date }) else { return nil }
        let hour = hourly[index]
        guard date.timeIntervalSince(hour.date) < 3600 else { return nil }
        let next = index + 1 < hourly.count ? hourly[index + 1] : nil
        let t = date.timeIntervalSince(hour.date) / 3600
        func blend(_ a: Double?, _ b: Double?) -> Double? {
            guard let a else { return nil }
            guard let b else { return a }
            return a + (b - a) * t
        }
        return CurrentWeather(
            date: date,
            temperature: blend(hour.temperature, next?.temperature) ?? hour.temperature,
            apparentTemperature: blend(hour.apparentTemperature, next?.apparentTemperature),
            humidity: blend(hour.humidity, next?.humidity),
            precipitation: hour.precipitation,
            code: hour.code,
            isDay: hour.isDay,
            windSpeed: blend(hour.windSpeed, next?.windSpeed),
            windDirection: hour.windDirection,
            windGusts: hour.windGusts,
            pressure: blend(hour.pressure, next?.pressure)
        )
    }
}
