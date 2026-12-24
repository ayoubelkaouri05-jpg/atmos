import Foundation

/// Coordonnées indépendantes de CoreLocation, pour rester testables hors iOS.
struct Coordinate: Codable, Hashable, Sendable {
    let latitude: Double
    let longitude: Double

    /// Arrondi à 0,01° (environ 1 km) : la position exacte ne quitte jamais l'iPhone.
    var privacyRounded: Coordinate {
        Coordinate(latitude: (latitude * 100).rounded() / 100,
                   longitude: (longitude * 100).rounded() / 100)
    }

    /// Distance orthodromique en kilomètres (haversine).
    func distance(to other: Coordinate) -> Double {
        let rad = Double.pi / 180
        let dLat = (other.latitude - latitude) * rad
        let dLon = (other.longitude - longitude) * rad
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(latitude * rad) * cos(other.latitude * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 6371 * 2 * atan2(sqrt(a), sqrt(max(0, 1 - a)))
    }

    var isValid: Bool {
        (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }
}

/// Lieu affiché dans l'app et les widgets.
struct Place: Codable, Hashable, Identifiable, Sendable {
    enum Source: String, Codable, Sendable {
        case device
        case manual
    }

    let name: String
    let region: String?
    let country: String?
    let coordinate: Coordinate
    let source: Source

    var id: String { "\(coordinate.latitude),\(coordinate.longitude),\(name)" }

    var detail: String {
        [region, country].compactMap { $0 }.filter { !$0.isEmpty && $0 != name }.joined(separator: ", ")
    }
}
