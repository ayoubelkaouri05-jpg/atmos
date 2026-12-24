import Foundation

/// Rédige la phrase de synthèse à partir des seules prévisions reçues.
enum SummaryComposer {
    static let horizon = 12

    static func isWet(_ hour: HourForecast) -> Bool {
        (hour.precipitation ?? 0) >= 0.1 && (hour.precipitationProbability ?? 100) >= 40
    }

    static func noun(for code: WeatherCode) -> String {
        switch code.family {
        case .snow: return "Neige"
        case .thunderstorm: return "Orage"
        case .freezing: return "Pluie verglaçante"
        case .drizzle: return "Bruine"
        default: return "Pluie"
        }
    }

    static func nextWetHour(in snapshot: WeatherSnapshot, at date: Date) -> HourForecast? {
        snapshot.hours(from: date, count: horizon).first(where: isWet)
    }

    static func summary(for snapshot: WeatherSnapshot, at date: Date, formatter: AtmosFormatter) -> String {
        let hours = snapshot.hours(from: date, count: horizon)
        guard hours.count >= 3, let now = snapshot.conditions(at: date) else {
            return "Prévisions à actualiser."
        }
        var sentences: [String] = []
        let wetNow = now.code.isPrecipitation || (now.precipitation ?? 0) > 0

        if wetNow {
            // On cherche une vraie accalmie : deux heures sèches de suite.
            let end = hours.indices.dropFirst().first { i in
                !isWet(hours[i]) && (i + 1 >= hours.count || !isWet(hours[i + 1]))
            }
            let noun = noun(for: now.code)
            if let end {
                sentences.append("\(noun) jusque vers \(formatter.hour(hours[end].date)).")
            } else {
                sentences.append("\(noun) sur les \(hours.count) prochaines heures.")
            }
        } else if let wet = hours.first(where: isWet) {
            let noun = noun(for: wet.code)
            let chance = wet.precipitationProbability.map { " (\(formatter.percent($0)))" } ?? ""
            if wet.date <= date {
                sentences.append("\(noun) possible dans l’heure\(chance).")
            } else {
                sentences.append("\(noun) vers \(formatter.hour(wet.date))\(chance).")
            }
        } else {
            sentences.append("Pas de pluie prévue sur les \(hours.count) prochaines heures.")
        }

        if let gust = hours.compactMap(\.windGusts).max(), gust >= 50 {
            sentences.append("Rafales jusqu’à \(formatter.wind(gust)).")
        }
        return sentences.joined(separator: " ")
    }
}
