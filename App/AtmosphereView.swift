import SwiftUI

/// Ce que l'atmosphère affichée doit aux données : rien n'y est tiré au hasard d'une ambiance.
struct AtmosphereState: Equatable {
    var scene: SkyScene = .partlyNight
    var windSpeed: Double = 8
    var windDirection: Double = 270
    /// Intensité en mm/h.
    var precipitation: Double = 0
    var sun: Double?
    var twilight: Double = 0

    init(scene: SkyScene = .partlyNight) { self.scene = scene }

    init?(snapshot: WeatherSnapshot, at date: Date) {
        guard let now = snapshot.conditions(at: date) else { return nil }
        scene = now.code.scene(isDay: now.isDay)
        windSpeed = now.windSpeed ?? 8
        windDirection = now.windDirection ?? 270
        precipitation = snapshot.hours(from: date, count: 1).first?.precipitation ?? now.precipitation ?? 0
        let day = snapshot.today(at: date)
        sun = SunCourse.progress(at: date, sunrise: day?.sunrise, sunset: day?.sunset)
        twilight = SunCourse.twilight(at: date, sunrise: day?.sunrise, sunset: day?.sunset)
    }

    /// Composante est-ouest du vent : positive vers la droite, le regard tourné vers le nord.
    var drift: Double { -sin(windDirection * Double.pi / 180) }
}

/// Ciel vivant. Un seul minuteur pour toutes les couches, suspendu dès que l'app n'est plus active,
/// en économie d'énergie, ou si l'utilisateur a demandé moins d'animations.
struct AtmosphereView: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    let state: AtmosphereState
    var isVisible = true

    private static let start = Date()
    private var isPaused: Bool { reduceMotion || isLowPower || scenePhase != .active || !isVisible }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: isPaused)) { timeline in
                let time = isPaused ? 0 : timeline.date.timeIntervalSince(Self.start)
                ZStack {
                    palette.field
                    sky(size: size, time: time)
                    Canvas { context, canvas in
                        draw(context, canvas, time)
                    }
                    if state.scene == .fog || state.scene == .rain || state.scene == .snow {
                        mist(size: size, time: time)
                    }
                }
            }
            .overlay { twilight }
            .overlay { LegibilityVeil(surface: .screen) }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }

    // MARK: Nuages

    private func sky(size: CGSize, time: Double) -> some View {
        // Débord latéral : la dérive ne découvre jamais le bord de l'image.
        let full = CGSize(width: size.width + 120, height: size.height * 1.06)
        // De 8 points par cycle par temps calme à 58 par grand vent.
        let reach: Double = min(8 + state.windSpeed * 0.7, 58)
        let northward: Double = cos(state.windDirection * Double.pi / 180)
        let wind = (x: Float(state.drift * reach), y: Float(northward * reach * 0.16))
        return Image("sky-\(state.scene.rawValue)-\(palette.suffix)")
            .resizable()
            .scaledToFill()
            .frame(width: full.width, height: full.height)
            .layerEffect(
                ShaderLibrary.atmosFlow(.float2(Float(full.width), Float(full.height)), .float(Float(time)),
                                        .float2(wind.x, wind.y)),
                maxSampleOffset: CGSize(width: 60, height: 14),
                isEnabled: !isPaused)
            .frame(width: size.width, height: size.height, alignment: .center)
    }

    /// Deux nappes de brume, à deux profondeurs, qui glissent à des vitesses différentes.
    private func mist(size: CGSize, time: Double) -> some View {
        let strength = state.scene == .fog ? 1.0 : 0.38
        return ZStack {
            ForEach(0..<2, id: \.self) { layer in
                let width = size.width * (layer == 0 ? 2.4 : 3.4)
                let speed = (layer == 0 ? 5.0 : 9.0) * (0.5 + state.windSpeed / 30) * (state.drift < 0 ? -1 : 1)
                let shift = (time * speed).truncatingRemainder(dividingBy: Double(width))
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { _ in
                        Image("mist").resizable().frame(width: width, height: size.height * (layer == 0 ? 0.34 : 0.46))
                    }
                }
                .frame(width: size.width, alignment: .center)
                .offset(x: CGFloat(shift), y: size.height * (layer == 0 ? 0.13 : 0.27))
                .opacity(strength * (layer == 0 ? 0.55 : 0.42))
                .foregroundStyle(palette.isDark ? Color(hex: AtmosPalette.mist) : Color(hex: 0xF1EEE7))
            }
        }
        .frame(width: size.width, height: size.height)
    }

    // MARK: Lumière et précipitations

    private func draw(_ context: GraphicsContext, _ size: CGSize, _ time: Double) {
        switch state.scene {
        case .clearDay: drawSun(context, size, time, strength: 1)
        case .partlyDay: drawSun(context, size, time, strength: 0.45)
        case .rain: drawRain(context, size, time)
        case .storm:
            drawLightning(context, size, time)
            drawRain(context, size, time)
        case .snow: drawSnow(context, size, time)
        default: break
        }
    }

    /// Le Soleil est à sa place dans sa course du jour, entouré de son halo de 22°.
    private func drawSun(_ context: GraphicsContext, _ size: CGSize, _ time: Double, strength: Double) {
        guard let sun = state.sun else { return }
        let horizon = size.height * 0.79
        let elevation: Double = sin(sun * Double.pi), pulse: Double = sin(time * 0.5)
        let center = CGPoint(x: size.width * CGFloat(0.10 + 0.80 * sun), y: horizon - CGFloat(elevation) * size.height * 0.52)
        let breath = CGFloat(1 + 0.02 * pulse)
        let light = Color(hex: palette.isDark ? 0xE8E2D6 : 0xFFFDF8)
        let glow = size.width * 0.62 * breath
        context.fill(Path(ellipseIn: CGRect(x: center.x - glow, y: center.y - glow, width: glow * 2, height: glow * 2)),
                     with: .radialGradient(Gradient(stops: [.init(color: light.opacity(0.50 * strength), location: 0),
                                                            .init(color: light.opacity(0.17 * strength), location: 0.22),
                                                            .init(color: light.opacity(0), location: 1)]),
                                           center: center, startRadius: 0, endRadius: glow))
        let radius = size.width * 0.33 * breath
        let halo = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        context.stroke(halo, with: .color(light.opacity((0.17 + 0.05 * pulse) * strength)), lineWidth: 5)
        context.stroke(halo, with: .color(light.opacity(0.26 * strength)), lineWidth: 0.8)
    }

    private struct Particle { let x, phase, depth, sway: Double }

    /// Répartition fixe : seule la quantité, l'inclinaison et la vitesse viennent des données.
    private static let particles: [Particle] = {
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
            return Double(seed % 100_000) / 100_000
        }
        return (0..<190).map { _ in Particle(x: next(), phase: next(), depth: next(), sway: next()) }
    }()

    private func drawRain(_ context: GraphicsContext, _ size: CGSize, _ time: Double) {
        let count = Int(min(36 + state.precipitation * 48, 190))
        let slant = state.drift * min(state.windSpeed, 70) * 0.006
        let horizon = size.height * 0.79
        var layers = [Path(), Path(), Path()]
        for p in Self.particles.prefix(count) {
            let progress = (p.phase + time * (0.75 + 0.75 * p.depth)).truncatingRemainder(dividingBy: 1)
            let length = 12 + 26 * p.depth
            // Les gouttes lointaines s'arrêtent à l'horizon, les proches traversent l'écran.
            let floor = p.depth < 0.33 ? horizon : size.height + 40
            let y = progress * (floor + 60) - 60
            let x = (p.x * 1.4 - 0.2) * size.width + slant * y
            let layer = min(Int(p.depth * 3), 2)
            layers[layer].move(to: CGPoint(x: x, y: y))
            layers[layer].addLine(to: CGPoint(x: x + slant * length, y: y + length))
        }
        for (i, path) in layers.enumerated() {
            context.stroke(path, with: .color(palette.soft.opacity([0.10, 0.16, 0.25][i])),
                           style: StrokeStyle(lineWidth: [0.5, 0.8, 1.1][i], lineCap: .round))
        }
        // Impacts sur l'eau.
        for p in Self.particles.prefix(count / 5) {
            let age = (p.sway + time * 0.55).truncatingRemainder(dividingBy: 1)
            let depth = 0.1 + 0.9 * p.depth, radius = age * (4 + 15 * depth)
            let y = horizon + depth * (size.height - horizon)
            let ring = CGRect(x: p.x * size.width - radius, y: y - radius * 0.24, width: radius * 2, height: radius * 0.48)
            context.stroke(Path(ellipseIn: ring), with: .color(palette.soft.opacity(0.26 * (1 - age))), lineWidth: 0.7)
        }
    }

    private func drawSnow(_ context: GraphicsContext, _ size: CGSize, _ time: Double) {
        let count = Int(min(46 + state.precipitation * 60, 170))
        let slant = state.drift * min(state.windSpeed, 60) * 0.008
        var layers = [Path(), Path(), Path()]
        for p in Self.particles.prefix(count) {
            let progress = (p.phase + time * (0.03 + 0.05 * p.depth)).truncatingRemainder(dividingBy: 1)
            let radius = 0.7 + 1.7 * p.depth, y = progress * (size.height + 20) - 10
            let sway: Double = sin(time * (0.3 + 0.5 * p.sway) + p.phase * 6.28) * (5 + 11 * p.sway)
            let x = (p.x * 1.4 - 0.2) * size.width + slant * y + sway
            layers[min(Int(p.depth * 3), 2)].addEllipse(in: CGRect(x: x, y: y, width: radius * 2, height: radius * 2))
        }
        for (i, path) in layers.enumerated() {
            context.fill(path, with: .color(Color(hex: palette.isDark ? 0xE8E8E4 : 0xFFFFFF).opacity([0.26, 0.44, 0.68][i])))
        }
    }

    /// Éclair lointain et rare : une seule montée douce toutes les 13 à 22 secondes, jamais de clignotement.
    private func drawLightning(_ context: GraphicsContext, _ size: CGSize, _ time: Double) {
        let cycle = 22.0, index = Int(time / cycle)
        let p = Self.particles[index % Self.particles.count]
        let elapsed = time - Double(index) * cycle - 4 - p.phase * 9
        guard elapsed > 0, elapsed < 2.2 else { return }
        let envelope = elapsed < 0.14 ? elapsed / 0.14 : exp(-(elapsed - 0.14) * 2.6)
        let center = CGPoint(x: size.width * (0.2 + 0.6 * p.x), y: size.height * (0.50 + 0.16 * p.depth))
        let radius = size.width * 0.85
        let light = Color(hex: 0xDCE3E4)
        context.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .radialGradient(Gradient(stops: [.init(color: light.opacity(0.42 * envelope), location: 0),
                                                            .init(color: light.opacity(0.13 * envelope), location: 0.35),
                                                            .init(color: light.opacity(0), location: 1)]),
                                           center: center, startRadius: 0, endRadius: radius))
    }

    /// Lueur cuivrée à l'horizon, seulement autour des vraies heures de lever et de coucher.
    @ViewBuilder private var twilight: some View {
        if state.twilight > 0, state.scene != .storm {
            LinearGradient(stops: [.init(color: .clear, location: 0.42),
                                   .init(color: Color(hex: AtmosPalette.copper).opacity(0.34 * state.twilight), location: 0.77),
                                   .init(color: Color(hex: AtmosPalette.copper).opacity(0.08 * state.twilight), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}
