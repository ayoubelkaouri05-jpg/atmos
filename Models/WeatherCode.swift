import Foundation

/// Code météo WMO tel que renvoyé par Open-Meteo.
struct WeatherCode: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: Int

    init(rawValue: Int) { self.rawValue = rawValue }

    init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(Int.self)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    enum Family: String, Sendable {
        case clear, partlyCloudy, overcast, fog, drizzle, rain, freezing, snow, thunderstorm, unknown
    }

    var family: Family {
        switch rawValue {
        case 0, 1: return .clear
        case 2: return .partlyCloudy
        case 3: return .overcast
        case 45, 48: return .fog
        case 51, 53, 55: return .drizzle
        case 56, 57, 66, 67: return .freezing
        case 61, 63, 65, 80, 81, 82: return .rain
        case 71, 73, 75, 77, 85, 86: return .snow
        case 95, 96, 97, 99: return .thunderstorm
        default: return .unknown
        }
    }

    var isPrecipitation: Bool {
        switch family {
        case .drizzle, .rain, .freezing, .snow, .thunderstorm: return true
        default: return false
        }
    }

    /// Phénomènes qui méritent une alerte de changement.
    var isSevere: Bool {
        switch rawValue {
        case 65, 66, 67, 75, 82, 86, 95, 96, 97, 99: return true
        default: return false
        }
    }

    func label(isDay: Bool) -> String {
        switch rawValue {
        case 0: return isDay ? "Ensoleillé" : "Ciel clair"
        case 1: return "Plutôt dégagé"
        case 2: return "Partiellement nuageux"
        case 3: return "Couvert"
        case 45: return "Brouillard"
        case 48: return "Brouillard givrant"
        case 51: return "Bruine légère"
        case 53: return "Bruine"
        case 55: return "Bruine dense"
        case 56, 57: return "Bruine verglaçante"
        case 61: return "Pluie faible"
        case 63: return "Pluie"
        case 65: return "Forte pluie"
        case 66, 67: return "Pluie verglaçante"
        case 71: return "Neige faible"
        case 73: return "Neige"
        case 75: return "Forte neige"
        case 77: return "Neige en grains"
        case 80: return "Averses faibles"
        case 81: return "Averses"
        case 82: return "Violentes averses"
        case 85: return "Averses de neige"
        case 86: return "Fortes averses de neige"
        case 95: return "Orage"
        case 97: return "Violent orage"
        case 96, 99: return "Orage de grêle"
        default: return "Conditions inconnues"
        }
    }

    /// Variante courte pour les petits formats.
    func shortLabel(isDay: Bool) -> String {
        switch rawValue {
        case 1: return "Dégagé"
        case 2: return "Éclaircies"
        case 48: return "Givre"
        case 56, 57, 66, 67: return "Verglas"
        case 82: return "Fortes averses"
        case 86: return "Forte neige"
        case 85: return "Neige"
        case 77: return "Neige"
        case 96, 99: return "Grêle"
        default: return label(isDay: isDay)
        }
    }

    /// Symbole SF Symbols correspondant.
    func symbol(isDay: Bool) -> String {
        switch rawValue {
        case 0: return isDay ? "sun.max" : "moon.stars"
        case 1: return isDay ? "sun.min" : "moon"
        case 2: return isDay ? "cloud.sun" : "cloud.moon"
        case 3: return "cloud"
        case 45, 48: return "cloud.fog"
        case 51, 53, 55: return "cloud.drizzle"
        case 56, 57, 66, 67: return "cloud.sleet"
        case 61, 63: return "cloud.rain"
        case 65, 82: return "cloud.heavyrain"
        case 80, 81: return isDay ? "cloud.sun.rain" : "cloud.moon.rain"
        case 71, 73, 75, 77, 85, 86: return "cloud.snow"
        case 95, 97: return "cloud.bolt.rain"
        case 96, 99: return "cloud.hail"
        default: return "questionmark"
        }
    }

    func scene(isDay: Bool) -> SkyScene {
        switch family {
        case .clear: return isDay ? .clearDay : .clearNight
        case .partlyCloudy: return isDay ? .partlyDay : .partlyNight
        case .overcast, .unknown: return .cloudy
        case .fog: return .fog
        case .drizzle, .rain, .freezing: return .rain
        case .snow: return .snow
        case .thunderstorm: return .storm
        }
    }
}

/// Ciels disponibles dans les catalogues d'images.
enum SkyScene: String, CaseIterable, Sendable {
    case clearDay = "clear-day"
    case clearNight = "clear-night"
    case partlyDay = "partly-day"
    case partlyNight = "partly-night"
    case cloudy
    case fog
    case rain
    case snow
    case storm
}
