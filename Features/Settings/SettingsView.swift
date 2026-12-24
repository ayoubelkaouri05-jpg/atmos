import CoreLocation
import SwiftUI
import UIKit
import UserNotifications

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Binding var isPickingPlace: Bool
    #if DEBUG
    @State private var opensWidgets = UserDefaults.standard.bool(forKey: "atmosWidgets")
    #endif
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section("Apparence") {
                    Picker("Thème", selection: $model.settings.theme) {
                        ForEach(ThemePreference.allCases) { Text($0.label).tag($0) }
                    }
                    NavigationLink("Widgets") { WidgetSettingsView() }
                }
                .listRowBackground(palette.surface)

                Section("Unités") {
                    Picker("Température", selection: $model.settings.units.temperature) {
                        ForEach(TemperatureUnit.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Vent", selection: $model.settings.units.wind) {
                        ForEach(WindUnit.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Précipitations", selection: $model.settings.units.precipitation) {
                        ForEach(PrecipitationUnit.allCases) { Text($0.label).tag($0) }
                    }
                }
                .listRowBackground(palette.surface)

                Section {
                    Button { isPickingPlace = true } label: {
                        LabeledContent("Lieu", value: model.settings.manualPlace?.name ?? model.snapshot?.place.name ?? "À choisir")
                    }
                    .foregroundStyle(palette.ink)
                    LabeledContent("Position de l’iPhone", value: locationLabel)
                    if model.locationStatus == .denied || model.locationStatus == .restricted {
                        Button("Ouvrir les Réglages d’iOS", action: openSystemSettings)
                    }
                } header: {
                    Text("Lieu")
                } footer: {
                    Text("Position lue quand l’app est ouverte ou quand un widget s’actualise, puis arrondie à environ un kilomètre. iOS vous demandera d’autoriser les widgets séparément.")
                }
                .listRowBackground(palette.surface)

                Section {
                    Toggle("Pluie imminente", isOn: Binding(
                        get: { model.settings.notifications.rainEnabled },
                        set: { value in update { await model.setNotifications(rain: value) } }))
                    Toggle("Changement important", isOn: Binding(
                        get: { model.settings.notifications.changesEnabled },
                        set: { value in update { await model.setNotifications(changes: value) } }))
                    Toggle("Silence de 22 h à 7 h", isOn: $model.settings.notifications.quietNight)
                        .disabled(!model.settings.notifications.anyEnabled)
                    if notificationStatus == .denied {
                        Button("Autoriser dans les Réglages d’iOS", action: openSystemSettings)
                    }
                } header: {
                    Text("Notifications")
                } footer: {
                    Text(notificationFooter)
                }
                .listRowBackground(palette.surface)

                Section {
                    Link("Prévisions : Open-Meteo (CC BY 4.0)", destination: URL(string: "https://open-meteo.com/")!)
                    Link("Radar : RainViewer", destination: URL(string: "https://www.rainviewer.com/")!)
                    if let snapshot = model.snapshot {
                        LabeledContent("Dernière actualisation", value: model.formatter.time(snapshot.fetchedAt))
                    }
                } header: {
                    Text("Sources météo")
                } footer: {
                    Text("Services gratuits, réservés à un usage personnel et non commercial. ATMOS n’a ni compte, ni publicité, ni suivi. Prévisions indicatives : pour votre sécurité, fiez-vous aux vigilances officielles.")
                }
                .listRowBackground(palette.surface)

                Section {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")
                }
                .listRowBackground(palette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(palette.background)
            .navigationTitle("Réglages")
            #if DEBUG
            .navigationDestination(isPresented: $opensWidgets) { WidgetSettingsView() }
            #endif
        }
        .task(id: scenePhase) { notificationStatus = await model.notifications.status() }
    }

    private func update(_ change: @escaping () async -> Bool) {
        Task {
            _ = await change()
            notificationStatus = await model.notifications.status()
        }
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    private var locationLabel: String {
        switch model.locationStatus {
        case .authorizedWhenInUse, .authorizedAlways: return "Autorisée"
        case .denied, .restricted: return "Refusée"
        default: return "Non demandée"
        }
    }

    private var notificationFooter: String {
        var text = "iOS décide quand ATMOS peut vérifier la météo en arrière-plan : une alerte peut arriver tard ou ne pas partir."
        if model.settings.notifications.rainEnabled, let place = model.snapshot?.place,
           !AlertEngine.hasNativeQuarterHours(place.coordinate) {
            text += " À \(place.name), les prévisions au quart d’heure ne sont pas assez précises : aucune alerte de pluie imminente ne sera envoyée."
        }
        return text
    }
}

/// Aperçus avec les vraies données de l'utilisateur, et réglages des widgets.
struct WidgetSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                ScrollView(.horizontal) {
                    HStack(spacing: 16) {
                        preview(.small, width: 158, height: 158)
                        preview(.medium, width: 338, height: 158)
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
                preview(.large, width: 338, height: 354)
                    .frame(maxWidth: .infinity)
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            Section {
                Picker("Thème des widgets", selection: $model.settings.widgets.theme) {
                    ForEach(WidgetThemePreference.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Actualisation autonome", isOn: $model.settings.widgets.selfRefresh)
            } footer: {
                Text("Quand ses données ont plus de 40 minutes, un widget peut les actualiser une fois sans ouvrir l’app. Il suit aussi votre position si vous l’autorisez. iOS fixe le rythme réel, souvent entre 15 et 60 minutes.")
            }
            .listRowBackground(palette.surface)

            Section("Ajouter un widget") {
                Text("Écran d’accueil : appuyez longuement sur le fond, touchez Modifier, Ajouter un widget, puis cherchez ATMOS.")
                Text("Écran verrouillé : appuyez longuement dessus, touchez Personnaliser, puis la zone des widgets.")
            }
            .font(.subheadline)
            .listRowBackground(palette.surface)

            Section {
                LabeledContent("Liaison avec l’app", value: SharedContainer.isShared ? "Active" : "Absente")
            } footer: {
                if !SharedContainer.isShared {
                    Text("L’outil d’installation n’a pas conservé l’App Group d’ATMOS. Les widgets ne peuvent pas lire la météo de l’app : réinstallez-la avec les App Groups activés.")
                }
            }
            .listRowBackground(palette.surface)
        }
        .scrollContentBackground(.hidden)
        .background(palette.background)
        .navigationTitle("Widgets")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func preview(_ format: HomeWidgetFormat, width: CGFloat, height: CGFloat) -> some View {
        let entry = AtmosEntry(date: Date(), snapshot: model.snapshot, settings: model.settings)
        let view = HomeWidgetView(entry: entry, format: format)
        return WidgetTheme(settings: model.settings) {
            view
                .frame(width: width, height: height)
                .background { WidgetSky(scene: view.scene) }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
}
