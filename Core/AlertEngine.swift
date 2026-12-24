import Foundation

struct WeatherAlert: Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case rain, severe, temperature, wind
    }
    let kind: Kind
    let title: String
    let body: String
    /// Début du phénomène annoncé, pour écarter les doublons.
    let eventDate: Date
}

/// Mémoire des alertes déjà envoyées.
struct AlertLedger: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        let kind: WeatherAlert.Kind
        let sentAt: Date
        let eventDate: Date
    }
    private(set) var entries: [Entry] = []

    /// Une alerte est un doublon si le même type a été envoyé depuis moins de 3 h
    /// (6 h hors pluie), ou si elle décrit un phénomène déjà annoncé à 3 h près.
    func isDuplicate(_ alert: WeatherAlert, at now: Date) -> Bool {
        let cooldown: TimeInterval = alert.kind == .rain ? 3 * 3600 : 6 * 3600
        return entries.contains {
            $0.kind == alert.kind
                && (now.timeIntervalSince($0.sentAt) < cooldown
                    || abs($0.eventDate.timeIntervalSince(alert.eventDate)) < 3 * 3600)
        }
    }

    mutating func record(_ alert: WeatherAlert, at now: Date) {
        entries.append(Entry(kind: alert.kind, sentAt: now, eventDate: alert.eventDate))
        entries.removeAll { now.timeIntervalSince($0.sentAt) > 48 * 3600 }
    }
}

/// Décide des alertes. Logique pure, sans réseau ni horloge : entièrement testable.
enum AlertEngine {
    /// Zones où Open-Meteo dispose d'un modèle natif au quart d'heure (AROME et ICON-D2 en Europe,
    /// RRFS en Amérique du Nord). Ailleurs, les quarts d'heure sont interpolés depuis des valeurs
    /// horaires : annoncer une pluie « imminente » serait trompeur, donc on s'abstient.
    static func hasNativeQuarterHours(_ c: Coordinate) -> Bool {
        let westEurope = (38.0...55.0).contains(c.latitude) && (-11.0...15.5).contains(c.longitude)
        let centralEurope = (44.0...57.5).contains(c.latitude) && (-3.0...19.5).contains(c.longitude)
        let unitedStates = (25.0...49.0).contains(c.latitude) && (-124.0 ... -68.0).contains(c.longitude)
        return westEurope || centralEurope || unitedStates
    }

    static func imminentRain(in snapshot: WeatherSnapshot, at now: Date, formatter: AtmosFormatter) -> WeatherAlert? {
        guard snapshot.age(at: now) < 30 * 60,
              hasNativeQuarterHours(snapshot.place.coordinate),
              (snapshot.current.precipitation ?? 0) == 0,
              !snapshot.current.code.isPrecipitation else { return nil }

        let window = snapshot.quarterHours.filter {
            $0.date.addingTimeInterval(900) > now && $0.date <= now.addingTimeInterval(3600)
        }
        guard window.count >= 4 else { return nil }
        // Deux quarts d'heure mouillés de suite : on ignore les traces isolées.
        guard let i = window.indices.dropLast().first(where: {
            window[$0].precipitation >= 0.1 && window[$0 + 1].precipitation >= 0.1
        }), i > 0 else { return nil }
        let start = window[i].date
        // Le modèle horaire doit confirmer.
        let probability = snapshot.hours(from: start, count: 1).first?.precipitationProbability ?? 0
        guard probability >= 60 else { return nil }

        let total = window[i...].reduce(0) { $0 + $1.precipitation }
        let intensity = total >= 2 ? "Pluie soutenue" : "Pluie"
        return WeatherAlert(
            kind: .rain,
            title: "\(intensity) vers \(formatter.time(start))",
            body: "\(snapshot.place.name) : \(formatter.precipitation(total)) attendus dans l’heure, probabilité \(formatter.percent(probability)).",
            eventDate: start
        )
    }

    /// Compare deux prévisions successives du même lieu.
    static func significantChange(from old: WeatherSnapshot, to new: WeatherSnapshot, at now: Date,
                                  formatter: AtmosFormatter) -> WeatherAlert? {
        guard new.age(at: now) < 3600, old.fetchedAt < new.fetchedAt,
              new.fetchedAt.timeIntervalSince(old.fetchedAt) < 24 * 3600,
              old.place.coordinate.distance(to: new.place.coordinate) < 15 else { return nil }

        let upcoming = new.hours(from: now, count: 12).filter { $0.date > now }
        let previous = Dictionary(old.hourly.map { ($0.date, $0) }, uniquingKeysWith: { first, _ in first })
        let pairs = upcoming.compactMap { hour in previous[hour.date].map { (old: $0, new: hour) } }
        guard pairs.count >= 6 else { return nil }
        let city = new.place.name

        if let hour = pairs.first(where: { $0.new.code.isSevere && ($0.new.precipitationProbability ?? 0) >= 50 })?.new,
           !pairs.contains(where: { $0.old.code.isSevere }), !new.current.code.isSevere {
            return WeatherAlert(kind: .severe,
                                title: "\(hour.code.label(isDay: hour.isDay)) vers \(formatter.hour(hour.date))",
                                body: "\(city) : ce risque n’apparaissait pas dans la prévision précédente.",
                                eventDate: hour.date)
        }
        if let hour = pairs.first(where: { ($0.new.windGusts ?? 0) >= 75 })?.new, let gust = hour.windGusts,
           !pairs.contains(where: { ($0.old.windGusts ?? 0) >= 60 }) {
            return WeatherAlert(kind: .wind,
                                title: "Vent fort vers \(formatter.hour(hour.date))",
                                body: "\(city) : rafales prévues à \(formatter.wind(gust)), en nette hausse.",
                                eventDate: hour.date)
        }
        let delta = pairs.map { $0.new.temperature - $0.old.temperature }.reduce(0, +) / Double(pairs.count)
        if abs(delta) >= 5 {
            let shown = AtmosFormatter.integer(abs(formatter.units.temperature == .celsius ? delta : delta * 1.8))
            return WeatherAlert(kind: .temperature,
                                title: delta < 0 ? "Plus froid que prévu" : "Plus doux que prévu",
                                body: "\(city) : la prévision des prochaines heures change d’environ \(shown)°.",
                                eventDate: pairs[0].new.date)
        }
        return nil
    }

    /// Silence de 22 h à 7 h, heure du lieu.
    static func isQuietHour(_ date: Date, in timeZone: TimeZone) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let hour = calendar.component(.hour, from: date)
        return hour >= 22 || hour < 7
    }
}
