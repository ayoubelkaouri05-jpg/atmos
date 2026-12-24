import SwiftUI
import UIKit

/// Premier lancement, ou position refusée sans ville choisie.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.openURL) private var openURL
    @Binding var isPickingPlace: Bool
    @State private var isAsking = false

    private var isDenied: Bool {
        model.locationStatus == .denied || model.locationStatus == .restricted
    }

    var body: some View {
        ZStack {
            AtmosphereView(state: AtmosphereState(scene: .partlyNight))
            GeometryReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(TightText.make("Atmos", size: 104))
                            .figureTitle()
                            .accessibilityAddTraits(.isHeader)
                        Text("Weather, made atmospheric.")
                            .font(.reading(.title3)).italic()
                            .foregroundStyle(palette.onSky.soft)
                            .padding(.leading, 4)
                        Spacer(minLength: 60)
                        Text(isDenied
                             ? "La position est désactivée pour ATMOS. Choisissez une ville, ou réactivez-la dans les Réglages d’iOS."
                             : "Un observatoire a besoin d’un lieu. Votre position est lue quand l’app est ouverte ou quand un widget s’actualise, et elle est arrondie à environ un kilomètre avant tout envoi.")
                            .font(.reading(.body))
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, 64)
                        VStack(alignment: .leading, spacing: 10) {
                            Button(isDenied ? "Ouvrir les Réglages" : "Utiliser ma position") {
                                if isDenied {
                                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                                } else {
                                    isAsking = true
                                    Task {
                                        await model.useDeviceLocation()
                                        isAsking = false
                                    }
                                }
                            }
                            .buttonStyle(InkButtonStyle())
                            .disabled(isAsking)
                            Button("Choisir une ville") { isPickingPlace = true }
                                .buttonStyle(ReferenceButtonStyle())
                        }
                        .padding(.leading, 64)
                        .padding(.top, 28)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 26)
                    .padding(.bottom, 24)
                    .frame(minHeight: proxy.size.height, alignment: .topLeading)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .environment(\.palette, palette.onSky)
        .foregroundStyle(palette.onSky.ink)
    }
}

private extension View {
    func figureTitle() -> some View { modifier(FigureStyle(size: 104, limit: 120)).lineLimit(1).minimumScaleFactor(0.6) }
}

struct PlacePicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool
    @State private var query = ""
    @State private var results: [Place] = []
    @State private var state: SearchState = .idle

    private enum SearchState: Equatable {
        case idle, searching, done, failed(String)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Lieu").font(.system(size: 42, design: .serif)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Fermer") { dismiss() }.buttonStyle(ReferenceButtonStyle())
            }
            TextField("", text: $query, prompt: Text("Ville ou code postal").foregroundStyle(palette.soft))
                .font(.reading(.title2))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
                .submitLabel(.search)
                .focused($isFocused)
                .frame(minHeight: 56)
                .accessibilityLabel("Ville ou code postal")
            Rectangle().fill(palette.mark).frame(height: 1.5)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if query.isEmpty, model.locationStatus != .denied, model.locationStatus != .restricted {
                        Button {
                            dismiss()
                            Task { await model.useDeviceLocation() }
                        } label: {
                            HStack(spacing: 14) {
                                StationMark()
                                Text("Ma position actuelle").font(.reading(.body))
                            }
                            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if let note {
                        Text(note).font(.reading(.callout)).italic().foregroundStyle(palette.soft).padding(.top, 18)
                    }
                    ForEach(results) { place in
                        Button {
                            dismiss()
                            Task { await model.choose(place) }
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(place.name).font(.reading(.title3))
                                Text(place.detail).font(.reading(.footnote)).foregroundStyle(palette.soft)
                            }
                            .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Hairline()
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(.horizontal, 24)
        .padding(.top, 26)
        .background(palette.field.ignoresSafeArea())
        .onAppear { isFocused = true }
        .task(id: query) { await search() }
    }

    private var note: String? {
        switch state {
        case .idle: return query.isEmpty ? nil : "Encore une lettre…"
        case .searching: return results.isEmpty ? "Recherche…" : nil
        case .done: return results.isEmpty ? "Aucune ville trouvée pour « \(query) »." : nil
        case .failed(let message): return message
        }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else {
            results = []
            state = .idle
            return
        }
        // Attend une pause de frappe : une requête par mot, pas par lettre.
        try? await Task.sleep(nanoseconds: 350_000_000)
        guard !Task.isCancelled else { return }
        state = .searching
        do {
            let found = try await model.geocoding.search(text)
            guard !Task.isCancelled else { return }
            results = found
            state = .done
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            state = .failed(AtmosError.wrap(error).errorDescription ?? "Recherche impossible.")
        }
    }
}
