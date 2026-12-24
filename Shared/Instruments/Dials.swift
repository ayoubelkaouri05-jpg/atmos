import SwiftUI

/// Barbule de vent des cartes météo. Le bout sans plume montre où va le vent.
struct WindBarbShape: Shape {
    let barb: WindBarb

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let x = rect.midX, length = rect.height, reach = min(rect.width, rect.height) * 0.42
        guard !barb.isCalm else {
            return Path(ellipseIn: CGRect(x: rect.midX - 3, y: rect.midY - 3, width: 6, height: 6))
        }
        // Hampe dessinée vent du nord : plumes en haut, vers l'est.
        path.move(to: CGPoint(x: x, y: rect.maxY))
        path.addLine(to: CGPoint(x: x, y: rect.minY))
        var y = rect.minY
        let step = length * 0.15
        for _ in 0..<barb.pennants {
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + reach, y: y + step * 0.2))
            path.addLine(to: CGPoint(x: x, y: y + step * 1.1))
            y += step * 1.5
        }
        for _ in 0..<barb.feathers {
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + reach, y: y - step * 0.7))
            y += step
        }
        for _ in 0..<barb.halfFeathers {
            if barb.pennants + barb.feathers == 0 { y += step }
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + reach * 0.5, y: y - step * 0.35))
        }
        return path
    }
}

struct WindBarbView: View {
    let speed: Double
    let direction: Double
    var size: CGFloat = 26

    var body: some View {
        WindBarbShape(barb: WindBarb(kilometersPerHour: speed))
            .stroke(style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(direction))
            .accessibilityHidden(true)
    }
}

/// Rose des vents graduée, aiguille orientée dans le sens du vent.
struct WindRose: View {
    @Environment(\.palette) private var palette
    let direction: Double

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2), radius = min(size.width, size.height) / 2 - 11
            var ticks = Path()
            for degree in stride(from: 0, to: 360, by: 10) {
                let a = Double(degree) * .pi / 180, inner = radius - (degree % 90 == 0 ? 9 : 4)
                ticks.move(to: CGPoint(x: center.x + sin(a) * inner, y: center.y - cos(a) * inner))
                ticks.addLine(to: CGPoint(x: center.x + sin(a) * radius, y: center.y - cos(a) * radius))
            }
            context.stroke(ticks, with: .color(palette.soft.opacity(0.7)), lineWidth: 0.8)
            for (name, degree) in [("N", 0.0), ("E", 90), ("S", 180), ("O", 270)] {
                let a = degree * .pi / 180
                context.draw(Text(name).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.soft),
                             at: CGPoint(x: center.x + sin(a) * (radius + 7), y: center.y - cos(a) * (radius + 7)))
            }
            // Le vent vient de `direction` : l'aiguille part de là et traverse le cadran.
            let a = direction * .pi / 180, reach = radius - 14
            let tail = CGPoint(x: center.x + sin(a) * reach, y: center.y - cos(a) * reach)
            let tip = CGPoint(x: center.x - sin(a) * reach, y: center.y + cos(a) * reach)
            var needle = Path()
            needle.move(to: tail); needle.addLine(to: tip)
            for side in [-1.0, 1.0] {
                needle.move(to: tip)
                needle.addLine(to: CGPoint(x: tip.x + sin(a + side * 0.42) * 12, y: tip.y - cos(a + side * 0.42) * 12))
            }
            context.stroke(needle, with: .color(palette.mark), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// Barographe : la pression prévue, heure par heure.
struct Barograph: View {
    @Environment(\.palette) private var palette
    let values: [Double]

    var body: some View {
        Canvas { context, size in
            guard values.count > 2, let low = values.min(), let high = values.max() else { return }
            let area = CGRect(x: 0, y: 8, width: size.width - 44, height: size.height - 16)
            let center = (low + high) / 2, span = max(high - low, 6)
            func y(_ value: Double) -> CGFloat { area.maxY - CGFloat((value - (center - span / 2)) / span) * area.height }
            var grid = Path()
            let step = span > 16 ? 5 : 2
            var line = Int((center - span / 2) / Double(step)) * step
            while Double(line) <= center + span / 2 {
                if Double(line) >= center - span / 2 {
                    grid.move(to: CGPoint(x: 0, y: y(Double(line)))); grid.addLine(to: CGPoint(x: area.maxX, y: y(Double(line))))
                    context.draw(Text(verbatim: "\(line)").font(.system(size: 10, weight: .medium)).monospacedDigit()
                        .foregroundStyle(palette.soft), at: CGPoint(x: size.width, y: y(Double(line))), anchor: .trailing)
                }
                line += step
            }
            context.stroke(grid, with: .color(palette.rule), style: StrokeStyle(lineWidth: 0.6, dash: [1.5, 3]))
            let points = values.enumerated().map { CGPoint(x: area.width * CGFloat($0.offset) / CGFloat(values.count - 1), y: y($0.element)) }
            context.stroke(CurveMath.path(points), with: .color(palette.ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: points[0].x - 1, y: points[0].y - 3.5, width: 7, height: 7)), with: .color(palette.mark))
        }
        .accessibilityHidden(true)
    }
}

/// Course du Soleil entre lever et coucher.
struct SunArc: View {
    @Environment(\.palette) private var palette
    let progress: Double?

    var body: some View {
        Canvas { context, size in
            let base = size.height - 6, height = size.height - 16
            func point(_ t: Double) -> CGPoint { CGPoint(x: size.width * t, y: base - sin(t * .pi) * height) }
            var arc = Path()
            arc.addLines(stride(from: 0.0, through: 1.0, by: 0.02).map(point))
            context.stroke(arc, with: .color(palette.soft.opacity(0.7)), style: StrokeStyle(lineWidth: 0.8, dash: [2, 3]))
            var horizon = Path()
            horizon.move(to: CGPoint(x: 0, y: base)); horizon.addLine(to: CGPoint(x: size.width, y: base))
            context.stroke(horizon, with: .color(palette.rule), lineWidth: 0.75)
            if let progress {
                var done = Path()
                done.addLines(stride(from: 0.0, through: progress, by: 0.01).map(point))
                context.stroke(done, with: .color(palette.ink), lineWidth: 1.4)
                let p = point(progress)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)), with: .color(palette.mark))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Tendance de la semaine : maxima et minima forment une seule bande continue.
struct WeekBand: View {
    @Environment(\.palette) private var palette
    let days: [DayForecast]
    let formatter: AtmosFormatter
    let date: Date
    var selected: Date?
    var figureSize: CGFloat = 19
    var labelSize: CGFloat = 12
    var showsRain = true

    var body: some View {
        Canvas { context, size in
            guard days.count > 1 else { return }
            let column = size.width / CGFloat(days.count)
            let footer: CGFloat = labelSize + (showsRain ? 34 : 8)
            let top = figureSize * 1.3, bottom = size.height - footer - figureSize * 1.3
            let values = days.map(\.maximum) + days.map(\.minimum)
            let ratios = CurveMath.normalized(values.map { formatter.units.temperature.convert($0) }, minimumSpan: 8)
            func point(_ i: Int, _ ratio: CGFloat) -> CGPoint {
                CGPoint(x: column * (CGFloat(i) + 0.5), y: bottom - ratio * (bottom - top))
            }
            let highs = days.indices.map { point($0, ratios[$0]) }
            let lows = days.indices.map { point($0, ratios[$0 + days.count]) }

            // Hachures verticales entre les deux courbes, comme une coupe géologique.
            context.drawLayer { layer in
                layer.clip(to: CurveMath.band(highs, lows))
                var hatch = Path()
                for x in stride(from: highs[0].x, through: highs[highs.count - 1].x, by: 4) {
                    hatch.move(to: CGPoint(x: x, y: 0)); hatch.addLine(to: CGPoint(x: x, y: size.height))
                }
                layer.stroke(hatch, with: .color(palette.soft.opacity(0.34)), lineWidth: 0.7)
            }
            context.stroke(CurveMath.path(highs), with: .color(palette.ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            context.stroke(CurveMath.path(lows), with: .color(palette.soft), style: StrokeStyle(lineWidth: 1, lineCap: .round))

            for (i, day) in days.enumerated() {
                let isSelected = selected == day.date
                if isSelected {
                    var mark = Path()
                    mark.move(to: highs[i]); mark.addLine(to: CGPoint(x: highs[i].x, y: size.height - footer + 2))
                    context.stroke(mark, with: .color(palette.mark), lineWidth: 1)
                    context.fill(Path(ellipseIn: CGRect(x: highs[i].x - 3, y: highs[i].y - 3, width: 6, height: 6)), with: .color(palette.mark))
                }
                context.draw(Text(formatter.temperature(day.maximum)).font(.system(size: figureSize, design: .serif)).foregroundStyle(palette.ink),
                             at: CGPoint(x: highs[i].x, y: highs[i].y - figureSize * 0.8))
                context.draw(Text(formatter.temperature(day.minimum)).font(.system(size: figureSize * 0.82, design: .serif)).foregroundStyle(palette.soft),
                             at: CGPoint(x: lows[i].x, y: lows[i].y + figureSize * 0.78))
                context.draw(Text(formatter.weekday(day.date, relativeTo: date, short: true)).font(.system(size: labelSize, weight: .medium))
                    .foregroundStyle(isSelected ? palette.markText : palette.soft),
                             at: CGPoint(x: highs[i].x, y: size.height - footer + labelSize))
                if showsRain, let chance = day.precipitationProbability, chance >= 10 {
                    var rain = Path()
                    let count = 1 + Int(chance / 20)
                    for k in 0..<count {
                        let x = highs[i].x + (CGFloat(k) - CGFloat(count - 1) / 2) * 3.6
                        rain.move(to: CGPoint(x: x + 1, y: size.height - 17)); rain.addLine(to: CGPoint(x: x - 1, y: size.height - 17 + 16 * CGFloat(chance / 100)))
                    }
                    context.stroke(rain, with: .color(palette.rain), style: StrokeStyle(lineWidth: 1, lineCap: .round))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
