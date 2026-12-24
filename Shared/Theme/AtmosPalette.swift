import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// Couleurs ATMOS. Une seule source pour l'app, les widgets et l'écran verrouillé.
struct AtmosPalette: Equatable, Sendable {
    let isDark: Bool
    /// Sur un ciel, l'argent et l'accent sont renforcés : contraste mesuré d'au moins 4,5:1 sur les 18 images.
    var isOnSky = false

    var onSky: AtmosPalette { AtmosPalette(isDark: isDark, isOnSky: true) }

    static let black: UInt32 = 0x080A0D
    static let graphite: UInt32 = 0x15191F
    static let silver: UInt32 = 0xAEB6C2
    static let white: UInt32 = 0xF4F6F8
    static let storm: UInt32 = 0x687E98

    var background: Color { Color(hex: isDark ? Self.black : Self.white) }
    var surface: Color { isDark ? Color(hex: Self.graphite) : Color(hex: 0xFFFFFF) }
    /// Texte principal.
    var ink: Color { Color(hex: isDark ? Self.white : Self.black) }
    /// Texte secondaire : argent sur sombre, graphite éclairci sur clair (contraste supérieur à 4,5:1).
    var soft: Color { isDark ? Color(hex: isOnSky ? 0xC6CDD7 : Self.silver) : Color(hex: 0x3A4553) }
    /// Accent bleu orage, éclairci sur fond sombre et assombri sur fond clair pour rester lisible.
    var accent: Color { Color(hex: isDark ? (isOnSky ? 0xB4C7DC : 0x9DB1C8) : 0x3B5069) }
    var hairline: Color { isDark ? Color(hex: Self.silver, opacity: 0.20) : Color(hex: Self.graphite, opacity: 0.16) }

    var suffix: String { isDark ? "dark" : "light" }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = AtmosPalette(isDark: true)
}

extension EnvironmentValues {
    var palette: AtmosPalette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

/// Injecte la palette correspondant à l'apparence en cours.
struct PaletteProvider<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder let content: () -> Content

    var body: some View {
        let palette = AtmosPalette(isDark: colorScheme == .dark)
        content()
            .environment(\.palette, palette)
            .tint(palette.accent)
            .foregroundStyle(palette.ink)
    }
}

/// Grands chiffres en SF Pro Display, qui suivent la taille de texte du système.
struct FigureStyle: ViewModifier {
    @ScaledMetric private var scaled: CGFloat
    private let size: CGFloat
    private let limit: CGFloat
    private let weight: Font.Weight

    init(size: CGFloat, limit: CGFloat, weight: Font.Weight) {
        _scaled = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
        self.size = size
        self.limit = limit
        self.weight = weight
    }

    func body(content: Content) -> some View {
        let value = min(max(scaled, size * 0.9), limit)
        content
            .font(.system(size: value, weight: weight))
            .tracking(-value * 0.035)
            .monospacedDigit()
    }
}

extension View {
    func figure(_ size: CGFloat, limit: CGFloat? = nil, weight: Font.Weight = .thin) -> some View {
        modifier(FigureStyle(size: size, limit: limit ?? size * 1.3, weight: weight))
    }
}

/// Voile de lisibilité, de la couleur du fond, posé entre le ciel et le texte.
struct LegibilityVeil: View {
    enum Surface { case screen, widget }
    @Environment(\.palette) private var palette
    let surface: Surface

    var body: some View {
        LinearGradient(stops: stops.map { .init(color: palette.background.opacity($0.1), location: $0.0) },
                       startPoint: .top, endPoint: .bottom)
    }

    private var stops: [(CGFloat, Double)] {
        switch (surface, palette.isDark) {
        case (.screen, true): return [(0, 0.24), (0.3, 0.34), (0.5, 0.56), (1, 0.70)]
        case (.screen, false): return [(0, 0.25), (0.3, 0.30), (0.5, 0.45), (1, 0.60)]
        case (.widget, true): return [(0, 0.30), (0.45, 0.38), (1, 0.56)]
        case (.widget, false): return [(0, 0.35), (1, 0.50)]
        }
    }
}

struct Hairline: View {
    @Environment(\.palette) private var palette
    var body: some View {
        Rectangle().fill(palette.hairline).frame(height: 0.5).accessibilityHidden(true)
    }
}
