import SwiftUI

/// Pendant le chargement : la page existe déjà, ses lignes attendent leurs mesures.
struct LoadingPlate: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDim = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            StationMark()
            Text("Relevé en cours").font(.reading(.title2))
            Spacer()
            ForEach([0.72, 0.5, 0.86] as [CGFloat], id: \.self) { width in
                Rectangle().fill(palette.rule).frame(height: 1).scaleEffect(x: width, anchor: .leading)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .opacity(isDim ? 0.5 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { isDim = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chargement de la météo")
    }
}

struct FailureView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let error: AtmosError

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            Text(error == .offline ? "Hors connexion" : "Aucun relevé")
                .font(.reading(.largeTitle))
            Text(message)
                .font(.reading(.body))
                .foregroundStyle(palette.soft)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.trailing, 40)
            Button { Task { await model.refresh(force: true) } } label: {
                Text(model.isRefreshing ? "Nouvel essai…" : "Réessayer")
            }
            .buttonStyle(InkButtonStyle())
            .disabled(model.isRefreshing)
            .padding(.top, 8)
        }
        .padding(28)
        .padding(.bottom, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var message: String {
        error == .offline
            ? "Aucune prévision récente n’est enregistrée sur cet iPhone. ATMOS se remettra à jour dès le retour du réseau."
            : (error.errorDescription ?? "Réessayez dans un instant.")
    }
}

/// Action principale : un aplat d'encre, angles vifs.
struct InkButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.reading(.body, weight: .semibold))
            .foregroundStyle(palette.field)
            .padding(.horizontal, 24)
            .frame(minHeight: 52)
            .background(palette.ink)
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
    }
}

/// Action secondaire : du texte souligné, comme un renvoi de page.
struct ReferenceButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.reading(.body))
            .underline(true, color: palette.mark)
            .multilineTextAlignment(.leading)
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct Attribution: View {
    let text: String
    let url: String

    var body: some View {
        if let url = URL(string: url) {
            Link(destination: url) { Annotation(text).frame(minHeight: 44, alignment: .leading) }
        }
    }
}

/// Âge des données, et problème éventuel.
struct FreshnessLine: View {
    @Environment(AppModel.self) private var model
    let snapshot: WeatherSnapshot
    let date: Date

    var body: some View {
        Annotation(text).fixedSize(horizontal: false, vertical: true)
    }

    private var text: String {
        let age = AtmosFormatter.age(snapshot.age(at: date))
        if let notice = model.notice {
            return notice == .offline ? "Hors connexion, relevé reçu \(age)" : (notice.errorDescription ?? "")
        }
        return model.isRefreshing ? "Actualisation…" : "Relevé reçu \(age)"
    }
}

private struct StatusBarCover: ViewModifier {
    @Environment(\.palette) private var palette
    let opacity: Double

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            Color.clear
                .frame(height: 0)
                .background { palette.field.opacity(0.95).ignoresSafeArea(edges: .top) }
                .opacity(opacity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// Le texte qui défile ne se mêle pas à l'heure ni aux icônes d'iOS.
    func statusBarCover(opacity: Double = 1) -> some View { modifier(StatusBarCover(opacity: opacity)) }
}
