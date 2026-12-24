import Foundation

/// Point en kilomètres depuis le lieu : x vers l'est, y vers le sud.
struct ChartPoint: Hashable, Sendable {
    var x: Double
    var y: Double
}

struct Isobar: Sendable, Identifiable {
    let level: Int
    let points: [ChartPoint]
    let id: Int
    var isClosed: Bool { points.count > 3 && points.first == points.last }
}

struct PressureCenter: Sendable, Hashable {
    let isHigh: Bool
    let position: ChartPoint
    let value: Int
}

struct IsobarChart: Sendable {
    let isobars: [Isobar]
    let centers: [PressureCenter]
    /// Écart entre deux lignes, en hPa.
    let interval: Int

    static let empty = IsobarChart(isobars: [], centers: [], interval: 4)
}

/// Trace les isobares d'un champ de pression : interpolation bicubique, puis marching squares.
enum IsobarTracer {
    private static let refinement = 8

    static func chart(for field: PressureField) -> IsobarChart {
        guard field.isValid else { return .empty }
        let rows = (field.rows - 1) * refinement + 1
        let columns = (field.columns - 1) * refinement + 1
        var grid = [Double](repeating: 0, count: rows * columns)
        for r in 0..<rows {
            for c in 0..<columns {
                grid[r * columns + c] = sample(field, Double(r) / Double(refinement), Double(c) / Double(refinement))
            }
        }
        let low = grid.min() ?? 0, high = grid.max() ?? 0
        let interval = interval(for: high - low)
        let stepX = 2 * PressureGrid.halfWidth / Double(columns - 1)
        let stepY = 2 * PressureGrid.halfHeight / Double(rows - 1)

        var isobars: [Isobar] = []
        var level = Int((low / Double(interval)).rounded(.up)) * interval
        while Double(level) <= high {
            for line in trace(grid, rows, columns, Double(level)) where line.count >= 6 {
                let points = line.map {
                    ChartPoint(x: $0.x * stepX - PressureGrid.halfWidth, y: $0.y * stepY - PressureGrid.halfHeight)
                }
                isobars.append(Isobar(level: level, points: points, id: isobars.count))
            }
            level += interval
        }
        return IsobarChart(isobars: isobars, centers: centers(grid, rows, columns, stepX, stepY), interval: interval)
    }

    /// 4 hPa est la norme des cartes ; on resserre quand la situation est très plate.
    static func interval(for range: Double) -> Int {
        if range >= 20 { return 4 }
        if range >= 8 { return 2 }
        return 1
    }

    // MARK: Interpolation

    static func sample(_ field: PressureField, _ row: Double, _ column: Double) -> Double {
        let r = Int(row.rounded(.down)), c = Int(column.rounded(.down))
        let fr = row - Double(r), fc = column - Double(c)
        let lines = (-1...2).map { dr in
            cubic(field[r + dr, c - 1], field[r + dr, c], field[r + dr, c + 1], field[r + dr, c + 2], fc)
        }
        return cubic(lines[0], lines[1], lines[2], lines[3], fr)
    }

    private static func cubic(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ t: Double) -> Double {
        b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)))
    }

    // MARK: Marching squares

    /// Arête de la grille : identifie sans ambiguïté le point où une ligne la traverse.
    private struct Edge: Hashable {
        let row: Int
        let column: Int
        let isVertical: Bool
    }

    private static func trace(_ g: [Double], _ rows: Int, _ columns: Int, _ level: Double) -> [[ChartPoint]] {
        // Un décalage infime évite les cas dégénérés où un nœud vaut exactement le niveau.
        let l = level + 1e-7
        var links: [Edge: [Edge]] = [:]
        func connect(_ a: Edge, _ b: Edge) {
            links[a, default: []].append(b)
            links[b, default: []].append(a)
        }
        for r in 0..<(rows - 1) {
            for c in 0..<(columns - 1) {
                let tl = g[r * columns + c], tr = g[r * columns + c + 1]
                let bl = g[(r + 1) * columns + c], br = g[(r + 1) * columns + c + 1]
                let top = Edge(row: r, column: c, isVertical: false), bottom = Edge(row: r + 1, column: c, isVertical: false)
                let left = Edge(row: r, column: c, isVertical: true), right = Edge(row: r, column: c + 1, isVertical: true)
                let mask = (tl > l ? 8 : 0) | (tr > l ? 4 : 0) | (br > l ? 2 : 0) | (bl > l ? 1 : 0)
                switch mask {
                case 1, 14: connect(left, bottom)
                case 2, 13: connect(bottom, right)
                case 3, 12: connect(left, right)
                case 4, 11: connect(top, right)
                case 6, 9: connect(top, bottom)
                case 7, 8: connect(left, top)
                case 5, 10:
                    // Col : la valeur centrale tranche.
                    let centerIsHigh = (tl + tr + bl + br) / 4 > l
                    if (mask == 5) == centerIsHigh {
                        connect(left, top); connect(bottom, right)
                    } else {
                        connect(left, bottom); connect(top, right)
                    }
                default: break
                }
            }
        }
        func point(_ e: Edge) -> ChartPoint {
            let a = g[e.row * columns + e.column]
            let b = e.isVertical ? g[(e.row + 1) * columns + e.column] : g[e.row * columns + e.column + 1]
            let t = min(max((l - a) / (b - a), 0), 1)
            return e.isVertical ? ChartPoint(x: Double(e.column), y: Double(e.row) + t)
                                : ChartPoint(x: Double(e.column) + t, y: Double(e.row))
        }
        var lines: [[ChartPoint]] = []
        var visited: Set<Edge> = []
        func walk(from start: Edge) {
            var path = [start], current = start
            visited.insert(start)
            while let next = links[current]?.first(where: { !visited.contains($0) }) {
                visited.insert(next)
                path.append(next)
                current = next
            }
            if path.count > 3, links[current]?.contains(start) == true { path.append(start) }
            lines.append(path.map(point))
        }
        // Lignes ouvertes d'abord (elles partent d'un bord), puis boucles. L'ordre est fixé pour être reproductible.
        let ordered = links.keys.sorted { ($0.row, $0.column, $0.isVertical ? 1 : 0) < ($1.row, $1.column, $1.isVertical ? 1 : 0) }
        for edge in ordered where links[edge]?.count == 1 && !visited.contains(edge) { walk(from: edge) }
        for edge in ordered where !visited.contains(edge) { walk(from: edge) }
        return lines
    }

    // MARK: Centres d'action

    /// Anticyclones et dépressions : extremums nets, hors des bords où ils seraient incertains.
    private static func centers(_ g: [Double], _ rows: Int, _ columns: Int, _ dx: Double, _ dy: Double) -> [PressureCenter] {
        var result: [PressureCenter] = []
        let reach = refinement
        for r in reach..<(rows - reach) {
            for c in reach..<(columns - reach) {
                let v = g[r * columns + c]
                var isMax = true, isMin = true, ringLow = Double.infinity, ringHigh = -Double.infinity
                for i in (r - reach)...(r + reach) where isMax || isMin {
                    for j in (c - reach)...(c + reach) where !(i == r && j == c) {
                        let w = g[i * columns + j]
                        if w >= v { isMax = false }
                        if w <= v { isMin = false }
                        ringLow = min(ringLow, w); ringHigh = max(ringHigh, w)
                    }
                }
                guard (isMax && v - ringLow >= 1) || (isMin && ringHigh - v >= 1) else { continue }
                result.append(PressureCenter(isHigh: isMax, position: ChartPoint(
                    x: Double(c) * dx - PressureGrid.halfWidth, y: Double(r) * dy - PressureGrid.halfHeight),
                    value: Int(v.rounded())))
            }
        }
        return result
    }
}
