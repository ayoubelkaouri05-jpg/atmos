import SwiftUI

/// Reprend la mise en page de l'accueil pendant le chargement.
struct HomeSkeleton: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDim = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            bar(130, 22)
            bar(96, 12)
            Spacer()
            bar(190, 104)
            bar(170, 26)
            bar(230, 16)
            HStack(spacing: 30) {
                ForEach(0..<5, id: \.self) { _ in bar(30, 74) }
            }
            .padding(.top, 34)
        }
        .padding(24)
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(isDim ? 0.45 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { isDim = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chargement de la météo")
    }

    private func bar(_ width: CGFloat, _ height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: min(height / 2, 12), style: .continuous)
            .fill(palette.soft.opacity(0.16))
            .frame(width: width, height: height)
    }
}

struct FailureView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let error: AtmosError

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: error == .offline ? "wifi.slash" : "cloud")
                .font(.title)
                .foregroundStyle(palette.soft)
            Text(error == .offline ? "Hors connexion" : "Météo indisponible")
                .font(.title.weight(.medium))
            Text(message)
                .foregroundStyle(palette.soft)
                .fixedSize(horizontal: false, vertical: true)
            Button { Task { await model.refresh(force: true) } } label: {
                Text(model.isRefreshing ? "Nouvel essai…" : "Réessayer").frame(minWidth: 120)
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(model.isRefreshing)
            .padding(.top, 10)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var message: String {
        error == .offline
            ? "Aucune prévision récente n’est enregistrée sur cet iPhone. ATMOS se remettra à jour dès le retour du réseau."
            : (error.errorDescription ?? "Réessayez dans un instant.")
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(palette.background)
            .padding(.horizontal, 22)
            .frame(minHeight: 50)
            .background(palette.ink, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .padding(.horizontal, 22)
            .frame(minHeight: 50)
            .overlay(Capsule().strokeBorder(palette.soft.opacity(0.5), lineWidth: 1))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct Attribution: View {
    @Environment(\.palette) private var palette
    let text: String
    let url: String

    var body: some View {
        if let url = URL(string: url) {
            Link(destination: url) {
                HStack(spacing: 4) {
                    Text(text)
                    Image(systemName: "arrow.up.right").imageScale(.small)
                }
                .font(.footnote)
                .foregroundStyle(palette.soft)
                .frame(minHeight: 32)
            }
        }
    }
}
