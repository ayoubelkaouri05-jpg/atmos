import SwiftUI

/// Page de réglages : du texte, des filets, aucun conteneur.
struct PlatePage<Content: View>: View {
    @Environment(\.palette) private var palette
    let title: String
    var back: (() -> Void)?
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let back {
                    Button("Réglages", action: back)
                        .buttonStyle(ReferenceButtonStyle())
                        .accessibilityHint("Retour")
                }
                Text(title)
                    .font(.system(size: 46, design: .serif))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                content()
            }
            .padding(.horizontal, 24)
            .padding(.top, back == nil ? 22 : 6)
            .padding(.bottom, 40)
        }
        .statusBarCover()
        .background(palette.field.ignoresSafeArea())
    }
}

struct PlateSection<Content: View>: View {
    @Environment(\.palette) private var palette
    let title: String
    var note: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.reading(.title3)).italic().foregroundStyle(palette.soft)
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
            content()
            Hairline()
            if let note {
                Text(note)
                    .font(.reading(.footnote))
                    .foregroundStyle(palette.soft)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .padding(.trailing, 36)
            }
        }
        .padding(.top, 36)
    }
}

/// Une ligne de réglage, posée sous un filet.
struct PlateRow<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 12) {
                Text(title).font(.reading(.body)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                trailing()
            }
            .frame(minHeight: 52)
        }
        .contentShape(Rectangle())
    }
}

/// Choix en toutes lettres : l'option retenue est soulignée de cuivre.
struct ChoiceRow<Value: Hashable & Identifiable>: View {
    @Environment(\.palette) private var palette
    let title: String
    let options: [Value]
    let label: (Value) -> String
    @Binding var selection: Value

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Hairline()
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Text(title).font(.reading(.body))
                    Spacer(minLength: 8)
                    choices
                }
                .frame(minHeight: 52)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.reading(.body)).padding(.top, 14)
                    choices
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var choices: some View {
        HStack(spacing: 18) {
            ForEach(options) { option in
                Button { selection = option } label: {
                    Text(label(option))
                        .font(.reading(.callout))
                        .foregroundStyle(option == selection ? palette.ink : palette.soft)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(option == selection ? palette.mark : .clear).frame(height: 1.5).offset(y: 4)
                        }
                        .fixedSize()
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == selection ? [.isSelected] : [])
            }
        }
    }
}

struct SwitchRow: View {
    @Environment(\.palette) private var palette
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            Toggle(isOn: $isOn) { Text(title).font(.reading(.body)) }
                .tint(palette.mark)
                .frame(minHeight: 52)
        }
    }
}
