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
            SkyBackground(scene: .partlyNight)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("ATMOS")
                        .figure(58, weight: .thin)
                        .accessibilityAddTraits(.isHeader)
                    Text("Weather, made atmospheric.")
                        .font(.title3)
                        .foregroundStyle(palette.soft)
                    Text(isDenied
                         ? "La position est désactivée pour ATMOS. Choisissez une ville, ou réactivez-la dans les Réglages d’iOS."
                         : "ATMOS a besoin d’un lieu. Votre position est lue quand l’app est ouverte ou quand un widget s’actualise, et elle est arrondie à environ un kilomètre avant tout envoi.")
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 36)
                    VStack(spacing: 12) {
                        Button {
                            if isDenied {
                                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            } else {
                                isAsking = true
                                Task {
                                    await model.useDeviceLocation()
                                    isAsking = false
                                }
                            }
                        } label: {
                            Text(isDenied ? "Ouvrir les Réglages" : "Utiliser ma position").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(isAsking)
                        Button { isPickingPlace = true } label: {
                            Text("Choisir une ville").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                    .padding(.top, 32)
                }
                .padding(28)
            }
            .defaultScrollAnchor(.bottom)
            .scrollBounceBehavior(.basedOnSize)
        }
        .environment(\.palette, palette.onSky)
    }
}

struct PlacePicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [Place] = []
    @State private var state: SearchState = .idle

    private enum SearchState: Equatable {
        case idle, searching, done, failed(String)
    }

    var body: some View {
        NavigationStack {
            List {
                if model.locationStatus != .denied, model.locationStatus != .restricted {
                    Button {
                        dismiss()
                        Task { await model.useDeviceLocation() }
                    } label: {
                        Label("Ma position", systemImage: "location")
                    }
                    .listRowBackground(palette.surface)
                }
                switch state {
                case .idle:
                    note("Tapez au moins deux lettres d’une ville ou un code postal.")
                case .searching where results.isEmpty:
                    note("Recherche…")
                case .done where results.isEmpty:
                    note("Aucune ville trouvée pour « \(query) ».")
                case .failed(let message):
                    note(message)
                default:
                    ForEach(results) { place in
                        Button {
                            dismiss()
                            Task { await model.choose(place) }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(place.name)
                                Text(place.detail).font(.footnote).foregroundStyle(palette.soft)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(palette.surface)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.background)
            .navigationTitle("Lieu")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ville ou code postal")
            .autocorrectionDisabled()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .task(id: query) { await search() }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(palette.soft).listRowBackground(Color.clear)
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
