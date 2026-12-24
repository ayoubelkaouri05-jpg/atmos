import Foundation

/// Champ de pression réduite au niveau de la mer autour d'un lieu, sur une grille régulière.
///
/// La grille est centrée pour qu'une vue placée selon `Framing` soit entièrement couverte.
struct PressureField: Codable, Hashable, Sendable {
    static let currentSchema = 1

    let schema: Int
    let center: Coordinate
    let fetchedAt: Date
    let rows: Int
    let columns: Int
    /// Valeurs en hPa, ligne par ligne, du nord au sud puis d'ouest en est.
    let values: [Double]

    var isValid: Bool {
        schema == Self.currentSchema && rows >= 4 && columns >= 4 && values.count == rows * columns
            && values.allSatisfy { (850...1100).contains($0) }
    }

    /// Un champ de plus de 6 h ne décrit plus la situation : on préfère ne rien tracer.
    func isUsable(for coordinate: Coordinate, at date: Date) -> Bool {
        isValid && date.timeIntervalSince(fetchedAt) < 6 * 3600 && center.distance(to: coordinate) < 150
    }

    subscript(row: Int, column: Int) -> Double {
        values[min(max(row, 0), rows - 1) * columns + min(max(column, 0), columns - 1)]
    }
}

/// Emprise de la grille. Le lieu se trouve à `anchor` dans la vue ; la grille déborde pour couvrir
/// aussi bien un écran vertical qu'un widget horizontal.
enum PressureGrid {
    static let rows = 9
    static let columns = 7
    /// Demi-étendue nord-sud et est-ouest, en kilomètres.
    static let halfHeight = 1500.0
    static let halfWidth = 950.0
    private static let kilometersPerDegree = 111.2

    /// Points à interroger, du nord-ouest au sud-est.
    static func coordinates(around center: Coordinate) -> [Coordinate] {
        let lonScale = kilometersPerDegree * max(cos(center.latitude * .pi / 180), 0.2)
        return (0..<rows).flatMap { row in
            (0..<columns).map { column in
                let north = halfHeight - 2 * halfHeight * Double(row) / Double(rows - 1)
                let east = -halfWidth + 2 * halfWidth * Double(column) / Double(columns - 1)
                let latitude = min(max(center.latitude + north / kilometersPerDegree, -85), 85)
                var longitude = center.longitude + east / lonScale
                if longitude > 180 { longitude -= 360 }
                if longitude < -180 { longitude += 360 }
                return Coordinate(latitude: (latitude * 100).rounded() / 100, longitude: (longitude * 100).rounded() / 100)
            }
        }
    }
}
