import Foundation

/// Barbule de vent des cartes météo : fanion = 50 nœuds, plume = 10, demi-plume = 5.
struct WindBarb: Equatable, Sendable {
    let pennants: Int
    let feathers: Int
    let halfFeathers: Int

    init(kilometersPerHour: Double) {
        let knots = Int((max(kilometersPerHour, 0) / 1.852 / 5).rounded()) * 5
        pennants = knots / 50
        feathers = knots % 50 / 10
        halfFeathers = knots % 10 / 5
    }

    var isCalm: Bool { pennants == 0 && feathers == 0 && halfFeathers == 0 }
}

/// Tendance barométrique sur les trois prochaines heures.
enum PressureTrend: Equatable, Sendable {
    case rising, falling, steady

    init(change: Double) {
        self = change >= 1 ? .rising : (change <= -1 ? .falling : .steady)
    }

    var label: String {
        switch self {
        case .rising: return "en hausse"
        case .falling: return "en baisse"
        case .steady: return "stable"
        }
    }
}

/// Position du Soleil dans sa course du jour, de 0 (lever) à 1 (coucher). `nil` la nuit.
enum SunCourse {
    static func progress(at date: Date, sunrise: Date?, sunset: Date?) -> Double? {
        guard let sunrise, let sunset, sunset > sunrise, date >= sunrise, date <= sunset else { return nil }
        return date.timeIntervalSince(sunrise) / sunset.timeIntervalSince(sunrise)
    }

    /// Intensité des lueurs du lever et du coucher : 1 à l'heure exacte, 0 à plus de 50 minutes.
    static func twilight(at date: Date, sunrise: Date?, sunset: Date?) -> Double {
        let gaps = [sunrise, sunset].compactMap { $0.map { abs($0.timeIntervalSince(date)) } }
        guard let gap = gaps.min() else { return 0 }
        return max(0, 1 - gap / (50 * 60))
    }
}
