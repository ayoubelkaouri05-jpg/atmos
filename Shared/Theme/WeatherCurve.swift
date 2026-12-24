import SwiftUI

/// Interpolation cubique monotone : la courbe passe par chaque valeur, sans dépassement inventé.
enum CurveMath {
    static func points(_ values: [Double], in rect: CGRect) -> [CGPoint] {
        guard let low = values.min(), let high = values.max(), !values.isEmpty else { return [] }
        // Une amplitude minimale évite de dramatiser une variation d'un demi-degré.
        let span = max(high - low, 3)
        let middle = (high + low) / 2
        let step = values.count > 1 ? rect.width / CGFloat(values.count - 1) : 0
        return values.enumerated().map { index, value in
            let ratio = (value - (middle - span / 2)) / span
            return CGPoint(x: rect.minX + CGFloat(index) * step, y: rect.maxY - CGFloat(ratio) * rect.height)
        }
    }

    static func path(_ p: [CGPoint]) -> Path {
        var path = Path()
        guard let first = p.first else { return path }
        path.move(to: first)
        guard p.count > 1 else { return path }
        let n = p.count
        var slopes = [CGFloat](repeating: 0, count: n - 1)
        for i in 0..<(n - 1) {
            let dx = p[i + 1].x - p[i].x
            slopes[i] = dx == 0 ? 0 : (p[i + 1].y - p[i].y) / dx
        }
        var tangents = [CGFloat](repeating: 0, count: n)
        tangents[0] = slopes[0]
        tangents[n - 1] = slopes[n - 2]
        if n > 2 {
            for i in 1..<(n - 1) {
                let a = slopes[i - 1], b = slopes[i]
                tangents[i] = a * b <= 0 ? 0 : 2 * a * b / (a + b)
            }
        }
        for i in 0..<(n - 1) {
            let third = (p[i + 1].x - p[i].x) / 3
            path.addCurve(to: p[i + 1],
                          control1: CGPoint(x: p[i].x + third, y: p[i].y + tangents[i] * third),
                          control2: CGPoint(x: p[i + 1].x - third, y: p[i + 1].y - tangents[i + 1] * third))
        }
        return path
    }
}

struct WeatherCurve: Shape {
    let values: [Double]
    func path(in rect: CGRect) -> Path { CurveMath.path(CurveMath.points(values, in: rect)) }
}

/// Barre d'amplitude d'une journée, replacée dans l'amplitude de la semaine.
struct TemperatureRangeBar: View {
    @Environment(\.palette) private var palette
    let low: Double
    let high: Double
    let weekLow: Double
    let weekHigh: Double

    var body: some View {
        GeometryReader { proxy in
            let span = max(weekHigh - weekLow, 1)
            let start = CGFloat((low - weekLow) / span) * proxy.size.width
            let width = max(CGFloat((high - low) / span) * proxy.size.width, 4)
            ZStack(alignment: .leading) {
                Capsule().fill(palette.hairline)
                Capsule().fill(palette.soft)
                    .frame(width: width)
                    .offset(x: min(start, proxy.size.width - width))
            }
        }
        .frame(height: 2.5)
        .accessibilityHidden(true)
    }
}
