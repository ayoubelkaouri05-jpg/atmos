import SwiftUI

/// Interpolation cubique monotone : la courbe passe par chaque valeur, sans dépassement inventé.
enum CurveMath {
    /// Place des valeurs entre 0 et 1. Une amplitude minimale évite de dramatiser un demi-degré.
    static func normalized(_ values: [Double], minimumSpan: Double = 4) -> [CGFloat] {
        guard let low = values.min(), let high = values.max() else { return [] }
        let span = max(high - low, minimumSpan), start = (high + low) / 2 - span / 2
        return values.map { CGFloat(($0 - start) / span) }
    }

    static func points(_ values: [Double], in rect: CGRect, minimumSpan: Double = 4) -> [CGPoint] {
        let step = values.count > 1 ? rect.width / CGFloat(values.count - 1) : 0
        return normalized(values, minimumSpan: minimumSpan).enumerated().map { index, ratio in
            CGPoint(x: rect.minX + CGFloat(index) * step, y: rect.maxY - ratio * rect.height)
        }
    }

    static func path(_ p: [CGPoint]) -> Path {
        var path = Path()
        guard let first = p.first else { return path }
        path.move(to: first)
        append(p, to: &path)
        return path
    }

    /// Courbe parcourue de haut en bas : même calcul, axes échangés.
    static func verticalPath(_ p: [CGPoint]) -> Path {
        path(p.map { CGPoint(x: $0.y, y: $0.x) })
            .applying(CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0))
    }

    /// Bande comprise entre deux courbes.
    static func band(_ upper: [CGPoint], _ lower: [CGPoint]) -> Path {
        var path = path(upper)
        guard let last = lower.last else { return path }
        path.addLine(to: last)
        append(lower.reversed(), to: &path)
        path.closeSubpath()
        return path
    }

    private static func append(_ p: [CGPoint], to path: inout Path) {
        guard p.count > 1 else { return }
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
    }
}

/// Point d'un cadran : angle en radians, compté depuis le haut dans le sens horaire.
enum Dial {
    static func point(_ center: CGPoint, _ angle: Double, _ radius: CGFloat) -> CGPoint {
        let horizontal: Double = sin(angle), vertical: Double = cos(angle)
        return CGPoint(x: center.x + CGFloat(horizontal) * radius, y: center.y - CGFloat(vertical) * radius)
    }
}
