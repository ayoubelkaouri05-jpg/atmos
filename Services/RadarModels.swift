import Foundation

/// Index RainViewer. `nowcast` a été supprimé en janvier 2026 : seul `past` est lu.
struct RadarIndex: Codable, Equatable, Sendable {
    struct Radar: Codable, Equatable, Sendable {
        let past: [RadarFrame]
    }
    let generated: TimeInterval
    let host: String
    let radar: Radar

    var frames: [RadarFrame] { radar.past.sorted { $0.time < $1.time } }
}

struct RadarFrame: Codable, Hashable, Identifiable, Sendable {
    let time: TimeInterval
    let path: String
    var id: String { path }
    var date: Date { Date(timeIntervalSince1970: time) }
}

/// Tuile Web Mercator.
struct RadarTile: Hashable, Sendable {
    /// Résolution maximale servie par RainViewer depuis 2026.
    static let maxZoom = 7

    let z: Int
    let x: Int
    let y: Int

    /// Au-delà du zoom 7, on agrandit une portion de la tuile parente.
    /// `origin` et `size` sont exprimés en fraction de cette tuile.
    var source: (tile: RadarTile, originX: Double, originY: Double, size: Double) {
        guard z > Self.maxZoom else { return (self, 0, 0, 1) }
        let shift = z - Self.maxZoom
        let scale = 1 << shift
        let parent = RadarTile(z: Self.maxZoom, x: x >> shift, y: y >> shift)
        return (parent, Double(x % scale) / Double(scale), Double(y % scale) / Double(scale), 1 / Double(scale))
    }

    var isValid: Bool { z >= 0 && z <= 20 && x >= 0 && y >= 0 && x < (1 << z) && y < (1 << z) }
}

extension RadarIndex {
    /// Palette 2 (« Universal Blue », la seule encore disponible), lissée, neige distincte.
    static func url(host: String, frame: RadarFrame, tile: RadarTile) -> URL? {
        guard tile.isValid, tile.z <= RadarTile.maxZoom,
              let base = URL(string: host), base.scheme == "https",
              let domain = base.host, domain == "rainviewer.com" || domain.hasSuffix(".rainviewer.com") else { return nil }
        return URL(string: "\(host)\(frame.path)/512/\(tile.z)/\(tile.x)/\(tile.y)/2/1_1.png")
    }
}

/// Table officielle des couleurs RainViewer « Universal Blue ».
struct RadarLegendStop: Identifiable, Sendable {
    let dbz: Int
    let hex: UInt32
    var id: Int { dbz }

    static let rain: [RadarLegendStop] = [
        .init(dbz: 10, hex: 0xCEC087),
        .init(dbz: 15, hex: 0x88DDEE),
        .init(dbz: 20, hex: 0x00A3E0),
        .init(dbz: 25, hex: 0x0077AA),
        .init(dbz: 30, hex: 0x005588),
        .init(dbz: 35, hex: 0xFFEE00),
        .init(dbz: 40, hex: 0xFFAA00),
        .init(dbz: 45, hex: 0xFF4400),
        .init(dbz: 50, hex: 0xC10000),
        .init(dbz: 55, hex: 0xFFAAFF),
    ]
    static let snow: [RadarLegendStop] = [
        .init(dbz: 10, hex: 0xBFFFFF),
        .init(dbz: 20, hex: 0x7FBFFF),
        .init(dbz: 30, hex: 0x4F8FFF),
        .init(dbz: 40, hex: 0x2F6FFF),
    ]
}
