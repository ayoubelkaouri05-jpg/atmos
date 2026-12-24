import SwiftUI

/// Deux voix : New York (la serif d'Apple) pour ce qu'on lit, SF Pro pour ce qu'on mesure.
struct FigureStyle: ViewModifier {
    @ScaledMetric private var scaled: CGFloat
    private let size: CGFloat
    private let limit: CGFloat

    init(size: CGFloat, limit: CGFloat) {
        _scaled = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
        self.size = size
        self.limit = limit
    }

    func body(content: Content) -> some View {
        let value = min(max(scaled, size * 0.9), limit)
        content
            .font(.system(size: value, weight: .regular, design: .serif))
    }
}

/// Resserre les lettres sauf la dernière : une approche négative en fin de mot rogne le dernier caractère.
enum TightText {
    static func make(_ text: String, size: CGFloat, amount: CGFloat = 0.045) -> AttributedString {
        var result = AttributedString(text)
        guard text.count > 1 else { return result }
        let end = result.index(beforeCharacter: result.endIndex)
        result[result.startIndex..<end].kern = -size * amount
        return result
    }
}

/// Température : chiffres pleins, degré en exposant pour ne pas élargir la composition.
struct TemperatureFigure: View {
    @ScaledMetric(relativeTo: .largeTitle) private var unit: CGFloat = 1
    let text: String
    let size: CGFloat
    var limit: CGFloat?

    var body: some View {
        let value = min(size * max(unit, 0.9), limit ?? size * 1.15)
        HStack(alignment: .top, spacing: value * -0.01) {
            Text(TightText.make(text.replacingOccurrences(of: "°", with: ""), size: value))
                .font(.system(size: value, weight: .regular, design: .serif))
                // Le chiffre ne rétrécit que s'il manque de largeur, jamais de hauteur.
                .fixedSize(horizontal: false, vertical: true)
            Text("°")
                .font(.system(size: value * 0.46, weight: .regular, design: .serif))
                .padding(.top, value * 0.10)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        // Rogne l'interligne : les chiffres s'alignent sur leurs voisins, pas sur leur boîte.
        .padding(.top, -value * 0.17)
        .padding(.bottom, -value * 0.19)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

extension Font {
    static func reading(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif, weight: weight)
    }
}

/// Annotation technique : petites capitales espacées, réservées aux légendes d'instruments.
struct Annotation: View {
    @Environment(\.palette) private var palette
    let text: String
    var color: Color?

    init(_ text: String, color: Color? = nil) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(.system(.caption2, weight: .medium))
            .tracking(0.7)
            .monospacedDigit()
            .foregroundStyle(color ?? palette.soft)
            // VoiceOver lirait des capitales lettre à lettre.
            .accessibilityLabel(text)
    }
}

struct Hairline: View {
    @Environment(\.palette) private var palette
    var body: some View {
        Rectangle().fill(palette.rule).frame(height: 0.75).accessibilityHidden(true)
    }
}
