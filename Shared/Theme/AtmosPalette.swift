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

/// Couleurs de l'Observatoire. Une seule source pour l'app, les widgets et l'écran verrouillé.
///
/// Le cuivre est rare : il ne marque que « ici » et « maintenant ».
struct AtmosPalette: Equatable, Sendable {
    static let deepInk: UInt32 = 0x111923
    static let petroleum: UInt32 = 0x253746
    static let slate: UInt32 = 0x607785
    static let mist: UInt32 = 0xB4B9B7
    static let paper: UInt32 = 0xD5D0C5
    static let copper: UInt32 = 0xB77F60

    let isDark: Bool
    /// Le fond des pages prend une nuance du temps qu'il fait.
    var scene: SkyScene?
    /// Sur un ciel, les textes sont renforcés.
    var isOnSky = false

    var onSky: AtmosPalette { AtmosPalette(isDark: isDark, scene: scene, isOnSky: true) }

    /// Fond de page.
    var field: Color {
        guard let scene else { return Color(hex: isDark ? Self.deepInk : Self.paper) }
        switch scene {
        case .clearDay: return Color(hex: isDark ? 0x15202B : 0xDAD4C7)
        case .clearNight: return Color(hex: isDark ? 0x0E151E : 0xCBCBC5)
        case .partlyDay: return Color(hex: isDark ? 0x131D27 : 0xD6D1C6)
        case .partlyNight: return Color(hex: isDark ? 0x101821 : 0xCDCCC5)
        case .cloudy: return Color(hex: isDark ? 0x151D25 : 0xD0CDC4)
        case .fog: return Color(hex: isDark ? 0x192127 : 0xD2D0C9)
        case .rain: return Color(hex: isDark ? 0x111B25 : 0xC9CAC5)
        case .snow: return Color(hex: isDark ? 0x17212A : 0xDBD9D3)
        case .storm: return Color(hex: isDark ? 0x0D141C : 0xC4C5C0)
        }
    }

    /// Texte principal.
    var ink: Color { Color(hex: isDark ? (isOnSky ? 0xEAE5DB : Self.paper) : Self.deepInk) }
    /// Texte secondaire et annotations.
    var soft: Color { Color(hex: isDark ? (isOnSky ? 0xCBD0CD : Self.mist) : Self.petroleum) }
    /// Repère cuivre, pour les marques graphiques.
    var mark: Color { Color(hex: isDark && isOnSky ? 0xCE9170 : Self.copper) }
    /// Cuivre lisible en petit texte.
    var markText: Color { Color(hex: isDark ? (isOnSky ? 0xE3B498 : 0xCB9576) : 0x74432A) }
    /// Tracés fins : filets, graduations.
    var rule: Color { isDark ? Color(hex: Self.mist, opacity: 0.30) : Color(hex: Self.petroleum, opacity: 0.34) }
    /// Pluie gravée.
    var rain: Color { Color(hex: isDark ? 0x9FB4BF : 0x3F5A6B) }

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

/// Injecte la palette correspondant à l'apparence et au temps en cours.
struct PaletteProvider<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    var scene: SkyScene?
    @ViewBuilder let content: () -> Content

    var body: some View {
        let palette = AtmosPalette(isDark: colorScheme == .dark, scene: scene)
        content()
            .environment(\.palette, palette)
            .tint(palette.markText)
            .foregroundStyle(palette.ink)
    }
}

/// Voile de lisibilité, de la couleur du fond, entre le ciel et le texte.
struct LegibilityVeil: View {
    enum Surface { case screen, widget }
    @Environment(\.palette) private var palette
    let surface: Surface

    var body: some View {
        LinearGradient(stops: stops.map { .init(color: base.opacity($0.1), location: $0.0) },
                       startPoint: .top, endPoint: .bottom)
    }

    private var base: Color { Color(hex: palette.isDark ? 0x0C131B : AtmosPalette.paper) }

    private var stops: [(CGFloat, Double)] {
        switch (surface, palette.isDark) {
        case (.screen, true): return [(0, 0.30), (0.18, 0.12), (0.36, 0.14), (0.58, 0.46), (1, 0.72)]
        case (.screen, false): return [(0, 0.20), (0.3, 0.18), (0.55, 0.42), (1, 0.70)]
        case (.widget, true): return [(0, 0.26), (0.45, 0.24), (1, 0.52)]
        case (.widget, false): return [(0, 0.24), (1, 0.44)]
        }
    }
}
