import Foundation

/// Mise en forme française des valeurs, dans les unités choisies et le fuseau du lieu.
struct AtmosFormatter: Sendable {
    var units: UnitPreferences
    var timeZone: TimeZone

    init(units: UnitPreferences = UnitPreferences(), timeZone: TimeZone = .current) {
        self.units = units
        self.timeZone = timeZone
    }

    private static let locale = Locale(identifier: "fr_FR")
    private static let nbsp = "\u{202F}"

    static func integer(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        return rounded < 0 ? "\u{2212}\(-rounded)" : "\(rounded)"
    }

    func temperature(_ celsius: Double) -> String {
        Self.integer(units.temperature.convert(celsius)) + "°"
    }

    func wind(_ kmh: Double) -> String {
        Self.integer(units.wind.convert(kmh)) + Self.nbsp + units.wind.label
    }

    func windValue(_ kmh: Double) -> String { Self.integer(units.wind.convert(kmh)) }

    func percent(_ value: Double) -> String { Self.integer(value) + Self.nbsp + "%" }

    func precipitation(_ mm: Double) -> String {
        let value = units.precipitation.convert(mm)
        let digits = units.precipitation == .inches ? 2 : (value > 0 && value < 10 ? 1 : 0)
        let text = String(format: "%.\(digits)f", value).replacingOccurrences(of: ".", with: ",")
        return text + Self.nbsp + units.precipitation.label
    }

    func pressure(_ hpa: Double) -> String { Self.integer(hpa) + Self.nbsp + "hPa" }

    /// « 48,86° N »
    static func latitude(_ value: Double) -> String { degrees(value, positive: "N", negative: "S") }
    static func longitude(_ value: Double) -> String { degrees(value, positive: "E", negative: "O") }

    private static func degrees(_ value: Double, positive: String, negative: String) -> String {
        String(format: "%.2f°", abs(value)).replacingOccurrences(of: ".", with: ",") + nbsp + (value < 0 ? negative : positive)
    }

    static func compass(_ degrees: Double) -> String {
        let names = ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
        let index = Int((degrees / 45).rounded()) % 8
        return names[(index + 8) % 8]
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// « 17 h »
    func hour(_ date: Date) -> String {
        "\(calendar.component(.hour, from: date))\(Self.nbsp)h"
    }

    /// « 17:05 »
    func time(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    private static let weekdays = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"]

    /// `day` est minuit local ; on vise midi pour rester insensible aux changements d'heure.
    func weekday(_ day: Date, relativeTo now: Date, short: Bool = false) -> String {
        let noon = day.addingTimeInterval(12 * 3600)
        if calendar.isDate(noon, inSameDayAs: now) { return short ? "Auj." : "Aujourd’hui" }
        let name = Self.weekdays[calendar.component(.weekday, from: noon) - 1]
        let text = short ? String(name.prefix(3)) + "." : name
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private static let months = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet",
                                 "août", "septembre", "octobre", "novembre", "décembre"]

    /// « jeudi 24 décembre »
    func longDate(_ date: Date) -> String {
        let parts = calendar.dateComponents([.weekday, .day, .month], from: date)
        let day = parts.day == 1 ? "1er" : String(parts.day ?? 1)
        return "\(Self.weekdays[(parts.weekday ?? 1) - 1]) \(day) \(Self.months[(parts.month ?? 1) - 1])"
    }

    /// « à l'instant », « il y a 12 min », « il y a 3 h », « il y a 2 j »
    static func age(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        if minutes < 1 { return "à l’instant" }
        if minutes < 60 { return "il y a \(minutes)\(nbsp)min" }
        let hours = minutes / 60
        if hours < 48 { return "il y a \(hours)\(nbsp)h" }
        return "il y a \(hours / 24)\(nbsp)j"
    }
}
