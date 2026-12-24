import SwiftUI

/// Isobares réelles autour du lieu, tracées comme sur une carte de prévisionniste.
/// Le lieu se trouve exactement à `anchor`, en points dans la vue.
struct IsobarLayer: View {
    @Environment(\.palette) private var palette
    let chart: IsobarChart
    let anchor: CGPoint
    var lineWidth: CGFloat = 0.8
    var opacity: Double = 0.46
    var showsLabels = true

    var body: some View {
        Canvas { context, size in
            guard !chart.isobars.isEmpty else { return }
            // Plus petite échelle qui couvre toute la vue, pour montrer le plus de situation possible.
            let originX = Double(anchor.x), originY = Double(anchor.y)
            let horizontal = max(originX, Double(size.width) - originX) / PressureGrid.halfWidth
            let vertical = max(originY, Double(size.height) - originY) / PressureGrid.halfHeight
            let scale = max(horizontal, vertical)
            func place(_ p: ChartPoint) -> CGPoint {
                CGPoint(x: originX + p.x * scale, y: originY + p.y * scale)
            }
            let frame = CGRect(origin: .zero, size: size)
            var labels: [(level: Int, at: CGPoint)] = []

            context.drawLayer { layer in
                for isobar in chart.isobars {
                    let points = isobar.points.map(place)
                    let path = Self.smooth(points, isClosed: isobar.isClosed)
                    // Une ligne sur cinq est renforcée, comme les courbes maîtresses d'une carte.
                    let isMajor = isobar.level % (chart.interval * 5) == 0
                    layer.stroke(path, with: .color(palette.ink.opacity(isMajor ? min(opacity * 1.5, 1) : opacity)),
                                 style: StrokeStyle(lineWidth: isMajor ? lineWidth * 1.5 : lineWidth, lineJoin: .round))
                    if showsLabels, let spot = labelSpot(points, in: frame, avoiding: labels.map(\.at)) {
                        labels.append((isobar.level, spot))
                    }
                }
                // La ligne s'interrompt sous sa cote.
                layer.blendMode = .destinationOut
                for label in labels {
                    layer.fill(Path(ellipseIn: CGRect(x: label.at.x - 19, y: label.at.y - 9, width: 38, height: 18)), with: .color(.black))
                }
            }
            for label in labels {
                context.draw(Text(verbatim: "\(label.level)").font(.system(size: 10, weight: .medium)).monospacedDigit()
                    .foregroundStyle(palette.soft.opacity(0.9)), at: label.at)
            }
            if showsLabels {
                for center in chart.centers {
                    let point = place(center.position)
                    guard frame.insetBy(dx: 24, dy: 60).contains(point), hypot(point.x - anchor.x, point.y - anchor.y) > 70 else { continue }
                    context.draw(Text(center.isHigh ? "A" : "D").font(.system(size: 24, design: .serif)).foregroundStyle(palette.soft),
                                 at: point)
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// Passe par le milieu de chaque segment : la ligne garde sa position sans montrer la maille du calcul.
    private static func smooth(_ points: [CGPoint], isClosed: Bool) -> Path {
        var path = Path()
        // Un point sur trois suffit et efface les petits crans de l'interpolation.
        var kept = points.enumerated().filter { $0.offset % 3 == 0 || $0.offset == points.count - 1 }.map(\.element)
        guard kept.count > 2, let first = kept.first, let last = kept.last else {
            path.addLines(points)
            return path
        }
        func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        if isClosed {
            kept.removeLast()
            path.move(to: middle(kept[kept.count - 1], kept[0]))
            for i in kept.indices {
                path.addQuadCurve(to: middle(kept[i], kept[(i + 1) % kept.count]), control: kept[i])
            }
            path.closeSubpath()
        } else {
            path.move(to: first)
            for i in 1..<(kept.count - 1) {
                path.addQuadCurve(to: middle(kept[i], kept[i + 1]), control: kept[i])
            }
            path.addLine(to: last)
        }
        return path
    }

    /// Cote posée là où la ligne croise la diagonale de la vue, si la place est libre.
    private func labelSpot(_ points: [CGPoint], in frame: CGRect, avoiding taken: [CGPoint]) -> CGPoint? {
        let zone = CGRect(x: frame.width * 0.52, y: frame.height * 0.08, width: frame.width * 0.42, height: frame.height * 0.24)
        func distance(_ p: CGPoint) -> CGFloat { abs((p.x / frame.width) - (0.95 - 1.1 * p.y / frame.height)) }
        return points
            .filter { p in
                zone.contains(p) && hypot(p.x - anchor.x, p.y - anchor.y) > 110
                    && !taken.contains { hypot($0.x - p.x, $0.y - p.y) < 46 }
            }
            .min { distance($0) < distance($1) }
    }
}

/// Repère du lieu : un point cuivre cerclé, comme une station sur une carte.
struct StationMark: View {
    @Environment(\.palette) private var palette
    var size: CGFloat = 13

    var body: some View {
        ZStack {
            Circle().strokeBorder(palette.mark, lineWidth: 1)
            Circle().fill(palette.mark).padding(size * 0.28)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
