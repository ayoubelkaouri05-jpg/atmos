import Foundation

enum ThemePreference: String, Codable, CaseIterable, Identifiable, Sendable {
    case system, dark, light
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "Automatique"
        case .dark: return "Sombre"
        case .light: return "Clair"
        }
    }
}

enum WidgetThemePreference: String, Codable, CaseIterable, Identifiable, Sendable {
    case matchApp, system, dark, light
    var id: String { rawValue }
    var label: String {
        switch self {
        case .matchApp: return "Comme l’app"
        case .system: return "Automatique"
        case .dark: return "Sombre"
        case .light: return "Clair"
        }
    }
}

enum TemperatureUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case celsius, fahrenheit
    var id: String { rawValue }
    var label: String { self == .celsius ? "°C" : "°F" }
    func convert(_ celsius: Double) -> Double { self == .celsius ? celsius : celsius * 9 / 5 + 32 }
}

enum WindUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case kilometersPerHour, metersPerSecond, milesPerHour
    var id: String { rawValue }
    var label: String {
        switch self {
        case .kilometersPerHour: return "km/h"
        case .metersPerSecond: return "m/s"
        case .milesPerHour: return "mph"
        }
    }
    func convert(_ kmh: Double) -> Double {
        switch self {
        case .kilometersPerHour: return kmh
        case .metersPerSecond: return kmh / 3.6
        case .milesPerHour: return kmh / 1.609344
        }
    }
}

enum PrecipitationUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case millimeters, inches
    var id: String { rawValue }
    var label: String { self == .millimeters ? "mm" : "in" }
    func convert(_ mm: Double) -> Double { self == .millimeters ? mm : mm / 25.4 }
}

struct UnitPreferences: Codable, Hashable, Sendable {
    var temperature: TemperatureUnit = .celsius
    var wind: WindUnit = .kilometersPerHour
    var precipitation: PrecipitationUnit = .millimeters
}

struct NotificationPreferences: Codable, Hashable, Sendable {
    var rainEnabled = false
    var changesEnabled = false
    /// Silence de 22 h à 7 h.
    var quietNight = true

    var anyEnabled: Bool { rainEnabled || changesEnabled }
}

struct WidgetPreferences: Codable, Hashable, Sendable {
    var theme: WidgetThemePreference = .matchApp
    /// Autorise un widget à rafraîchir lui-même un instantané périmé.
    var selfRefresh = true
}

struct AtmosSettings: Codable, Hashable, Sendable {
    var theme: ThemePreference = .dark
    var units = UnitPreferences()
    var notifications = NotificationPreferences()
    var widgets = WidgetPreferences()
    /// Lieu choisi à la main ; `nil` = position de l'iPhone.
    var manualPlace: Place?

    init() {}

    /// Décodage tolérant : un réglage absent ou inconnu reprend sa valeur par défaut.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = (try? c.decode(ThemePreference.self, forKey: .theme)) ?? .dark
        units = (try? c.decode(UnitPreferences.self, forKey: .units)) ?? UnitPreferences()
        notifications = (try? c.decode(NotificationPreferences.self, forKey: .notifications)) ?? NotificationPreferences()
        widgets = (try? c.decode(WidgetPreferences.self, forKey: .widgets)) ?? WidgetPreferences()
        manualPlace = try? c.decode(Place.self, forKey: .manualPlace)
    }

    /// Thème forcé dans les widgets, ou `nil` pour suivre iOS.
    var widgetForcesDark: Bool? {
        let resolved: ThemePreference
        switch widgets.theme {
        case .matchApp: resolved = theme
        case .system: resolved = .system
        case .dark: resolved = .dark
        case .light: resolved = .light
        }
        switch resolved {
        case .system: return nil
        case .dark: return true
        case .light: return false
        }
    }
}
