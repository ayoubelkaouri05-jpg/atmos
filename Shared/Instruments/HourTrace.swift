import SwiftUI

/// Tracé horaire : température en courbe, pluie gravée en hachures sous la ligne, heures sur une règle graduée.
struct HourTrace: View {
    @Environment(\.palette) private var palette
    let hours: [HourForecast]
    let formatter: AtmosFormatter
    /// Une cote de température et d'heure toutes les `stride` heures.
    var stride = 3
    var inset: CGFloat = 24
    var temperatureSize: CGFloat = 19
    var hourSize: CGFloat = 11
    var showsConditions = false
    var showsProbability = true

    var body: some View {
        Canvas { context, size in
            guard hours.count > 1 else { return }
            let rulerY = size.height - (showsConditions ? 38 : 20)
            let top = temperatureSize * 1.7
            // La courbe n'occupe que le haut : le reste laisse tomber la pluie.
            let area = CGRect(x: inset, y: top, width: size.width - inset * 2, height: max((rulerY - top) * 0.46, 10))
            let points = CurveMath.points(hours.map { formatter.units.temperature.convert($0.temperature) }, in: area)

            for (hour, point) in zip(hours, points) {
                drawRain(context, hour, point, rulerY, spacing: area.width / CGFloat(hours.count - 1))
            }
            context.stroke(CurveMath.path(points), with: .color(palette.ink),
                           style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))

            var ruler = Path()
            ruler.move(to: CGPoint(x: 0, y: rulerY)); ruler.addLine(to: CGPoint(x: size.width, y: rulerY))
            for (i, point) in points.enumerated() {
                let isMajor = i % stride == 0
                ruler.move(to: CGPoint(x: point.x, y: rulerY))
                ruler.addLine(to: CGPoint(x: point.x, y: rulerY - (isMajor ? 7 : 3.5)))
            }
            context.stroke(ruler, with: .color(palette.rule), lineWidth: 0.75)

            for i in Swift.stride(from: 0, to: hours.count, by: stride) {
                let point = points[i]
                let anchor: UnitPoint = i == 0 ? .leading : (i > hours.count - 2 ? .trailing : .center)
                let x = i == 0 ? point.x - 3 : (i > hours.count - 2 ? point.x + 3 : point.x)
                context.draw(Text(formatter.temperature(hours[i].temperature)).font(.system(size: temperatureSize, design: .serif))
                    .foregroundStyle(palette.ink), at: CGPoint(x: x, y: point.y - temperatureSize * 0.85), anchor: anchor)
                context.draw(Text(formatter.hour(hours[i].date)).font(.system(size: hourSize, weight: .medium)).monospacedDigit()
                    .foregroundStyle(palette.soft), at: CGPoint(x: x, y: rulerY + 10), anchor: anchor)
            }
            if showsConditions { drawConditions(context, points, rulerY + 27) }

            // Maintenant : le seul trait cuivre.
            var now = Path()
            now.move(to: CGPoint(x: points[0].x, y: points[0].y)); now.addLine(to: CGPoint(x: points[0].x, y: rulerY + 1))
            context.stroke(now, with: .color(palette.mark), lineWidth: 1)
            context.fill(Path(ellipseIn: CGRect(x: points[0].x - 3, y: points[0].y - 3, width: 6, height: 6)), with: .color(palette.mark))
        }
        .accessibilityHidden(true)
    }

    /// Hachures : leur nombre et leur longueur suivent la probabilité de pluie.
    private func drawRain(_ context: GraphicsContext, _ hour: HourForecast, _ point: CGPoint, _ floor: CGFloat, spacing: CGFloat) {
        guard let chance = hour.precipitationProbability, chance >= 15 else { return }
        let available = floor - 9 - (point.y + 9)
        guard available > 4 else { return }
        let count = min(1 + Int(chance / 25), max(Int(spacing / 3.2), 1))
        let gap = min(spacing * 0.8 / CGFloat(count), 4.5)
        var path = Path()
        for i in 0..<count {
            let x = point.x + (CGFloat(i) - CGFloat(count - 1) / 2) * gap
            // Longueurs inégales, comme des traits gravés à la main ; motif fixe, sans hasard.
            let trim = CGFloat([0, 0.16, 0.06, 0.22, 0.1][i % 5])
            let length = available * CGFloat(chance / 100) * (1 - trim)
            path.move(to: CGPoint(x: x + 1.5, y: point.y + 9 + available * trim * 0.3))
            path.addLine(to: CGPoint(x: x - 1.5, y: point.y + 9 + available * trim * 0.3 + length))
        }
        context.stroke(path, with: .color(palette.rain), style: StrokeStyle(lineWidth: 1, lineCap: .round))
    }

    /// Le temps est nommé là où il change, au lieu d'une rangée d'icônes identiques.
    private func drawConditions(_ context: GraphicsContext, _ points: [CGPoint], _ y: CGFloat) {
        var last: String?
        var free: CGFloat = 0
        for (hour, point) in zip(hours, points) {
            let label = hour.code.shortLabel(isDay: hour.isDay)
            guard label != last, point.x >= free else { continue }
            last = label
            let text = context.resolve(Text(label).font(.system(size: 13, design: .serif)).italic().foregroundStyle(palette.ink))
            context.draw(text, at: CGPoint(x: point.x - 3, y: y), anchor: .leading)
            free = point.x + text.measure(in: CGSize(width: 300, height: 40)).width + 12
        }
    }
}
