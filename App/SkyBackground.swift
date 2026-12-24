import SwiftUI

/// Ciel plein écran : image du catalogue, dérive très lente et précipitations animées.
struct SkyBackground: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let scene: SkyScene
    @State private var drifted = false

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                palette.background
                Image("sky-\(scene.rawValue)-\(palette.suffix)")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .scaleEffect(reduceMotion ? 1 : (drifted ? 1.10 : 1.02))
                    .offset(x: reduceMotion ? 0 : (drifted ? -10 : 8))
                    .id("\(scene.rawValue)-\(palette.suffix)")
                    .transition(.opacity)
                if !reduceMotion, let kind = PrecipitationLayer.Kind(scene: scene) {
                    PrecipitationLayer(kind: kind).transition(.opacity)
                }
                LegibilityVeil(surface: .screen)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .animation(.easeInOut(duration: 1.2), value: scene)
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 45).repeatForever(autoreverses: true)) { drifted = true }
        }
    }
}

/// Pluie ou neige dessinée en un seul passage. Suspendue quand l'app n'est pas active.
struct PrecipitationLayer: View {
    enum Kind {
        case rain, heavyRain, snow

        init?(scene: SkyScene) {
            switch scene {
            case .rain: self = .rain
            case .storm: self = .heavyRain
            case .snow: self = .snow
            default: return nil
            }
        }
    }

    @Environment(\.palette) private var palette
    @Environment(\.scenePhase) private var scenePhase
    let kind: Kind

    private struct Particle {
        let x, phase, depth, sway: Double
    }

    private static let particles: [Particle] = {
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            state ^= state << 13; state ^= state >> 7; state ^= state << 17
            return Double(state % 100_000) / 100_000
        }
        return (0..<120).map { _ in Particle(x: next(), phase: next(), depth: next(), sway: next()) }
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: scenePhase != .active)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                if kind == .snow {
                    drawSnow(context, size, t)
                } else {
                    drawRain(context, size, t)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func drawRain(_ context: GraphicsContext, _ size: CGSize, _ t: Double) {
        let count = kind == .heavyRain ? 110 : 70
        var layers = [Path(), Path(), Path()]
        for p in Self.particles.prefix(count) {
            let speed = 0.75 + 0.75 * p.depth
            let progress = (p.phase + t * speed).truncatingRemainder(dividingBy: 1)
            let length = 14 + 26 * p.depth
            let y = progress * (size.height + 80) - 60
            let x = p.x * (size.width + 80) - 20 - progress * 26
            let layer = min(Int(p.depth * 3), 2)
            layers[layer].move(to: CGPoint(x: x, y: y))
            layers[layer].addLine(to: CGPoint(x: x - length * 0.05, y: y + length))
        }
        for (i, path) in layers.enumerated() {
            let base = palette.isDark ? [0.07, 0.12, 0.20][i] : [0.10, 0.16, 0.26][i]
            context.stroke(path, with: .color(palette.soft.opacity(base)),
                           style: StrokeStyle(lineWidth: [0.6, 0.8, 1.1][i], lineCap: .round))
        }
    }

    private func drawSnow(_ context: GraphicsContext, _ size: CGSize, _ t: Double) {
        var layers = [Path(), Path(), Path()]
        for p in Self.particles.prefix(80) {
            let speed = 0.035 + 0.05 * p.depth
            let progress = (p.phase + t * speed).truncatingRemainder(dividingBy: 1)
            let radius = 0.8 + 1.8 * p.depth
            let y = progress * (size.height + 20) - 10
            let x = p.x * size.width + sin(t * (0.3 + 0.5 * p.sway) + p.phase * 6.28) * (6 + 12 * p.sway)
            let layer = min(Int(p.depth * 3), 2)
            layers[layer].addEllipse(in: CGRect(x: x, y: y, width: radius * 2, height: radius * 2))
        }
        for (i, path) in layers.enumerated() {
            context.fill(path, with: .color(Color.white.opacity([0.25, 0.42, 0.65][i])))
        }
    }
}
