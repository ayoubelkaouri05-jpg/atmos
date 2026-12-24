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
    @State private var showsWidgets = false
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined

    var body: some View {
        Group {
            if showsWidgets {
                WidgetSettingsView { showsWidgets = false }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                page.transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.28), value: showsWidgets)
        .task(id: scenePhase) { notificationStatus = await model.notifications.status() }
        #if DEBUG
        .onAppear { if UserDefaults.standard.bool(forKey: "atmosWidgets") { showsWidgets = true } }
        #endif
    }

    private var page: some View {
        @Bindable var model = model
        return PlatePage(title: "Réglages") {
            PlateSection(title: "Apparence") {
                ChoiceRow(title: "Thème", options: ThemePreference.allCases, label: \.label, selection: $model.settings.theme)
                Button { showsWidgets = true } label: {
                    PlateRow(title: "Widgets") { Text("Aperçus et options").font(.reading(.callout)).foregroundStyle(palette.soft) }
                }
                .buttonStyle(.plain)
            }

            PlateSection(title: "Unités") {
                ChoiceRow(title: "Température", options: TemperatureUnit.allCases, label: \.label, selection: $model.settings.units.temperature)
                ChoiceRow(title: "Vent", options: WindUnit.allCases, label: \.label, selection: $model.settings.units.wind)
                ChoiceRow(title: "Précipitations", options: PrecipitationUnit.allCases, label: \.label, selection: $model.settings.units.precipitation)
            }

            PlateSection(title: "Lieu", note: "Position lue quand l’app est ouverte ou quand un widget s’actualise, puis arrondie à environ un kilomètre. iOS vous demandera d’autoriser les widgets séparément.") {
                Button { isPickingPlace = true } label: {
                    PlateRow(title: "Station affichée") {
                        Text(model.settings.manualPlace?.name ?? model.snapshot?.place.name ?? "À choisir")
                            .font(.reading(.callout)).underline(true, color: palette.mark)
                    }
                }
                .buttonStyle(.plain)
                PlateRow(title: "Position de l’iPhone") {
                    Text(locationLabel).font(.reading(.callout)).foregroundStyle(palette.soft)
                }
                if model.locationStatus == .denied || model.locationStatus == .restricted { systemSettingsButton }
            }

            PlateSection(title: "Notifications", note: notificationNote) {
                SwitchRow(title: "Pluie imminente", isOn: Binding(
                    get: { model.settings.notifications.rainEnabled },
                    set: { value in update { await model.setNotifications(rain: value) } }))
                SwitchRow(title: "Changement important", isOn: Binding(
                    get: { model.settings.notifications.changesEnabled },
                    set: { value in update { await model.setNotifications(changes: value) } }))
                SwitchRow(title: "Silence de 22 h à 7 h", isOn: $model.settings.notifications.quietNight)
                    .disabled(!model.settings.notifications.anyEnabled)
                    .opacity(model.settings.notifications.anyEnabled ? 1 : 0.5)
                if notificationStatus == .denied { systemSettingsButton }
            }

            PlateSection(title: "Sources", note: "Services gratuits, réservés à un usage personnel et non commercial. ATMOS n’a ni compte, ni publicité, ni suivi. Prévisions indicatives : pour votre sécurité, fiez-vous aux vigilances officielles.") {
                Link(destination: URL(string: "https://open-meteo.com/")!) {
                    PlateRow(title: "Prévisions et pression") { Text("Open-Meteo, CC BY 4.0").font(.reading(.callout)).foregroundStyle(palette.soft) }
                }
                Link(destination: URL(string: "https://www.rainviewer.com/")!) {
                    PlateRow(title: "Radar") { Text("RainViewer").font(.reading(.callout)).foregroundStyle(palette.soft) }
                }
                if let snapshot = model.snapshot {
                    PlateRow(title: "Dernier relevé") {
                        Text(model.formatter.time(snapshot.fetchedAt)).font(.reading(.callout)).foregroundStyle(palette.soft)
                    }
                }
                PlateRow(title: "Version") {
                    Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")
                        .font(.reading(.callout)).foregroundStyle(palette.soft)
                }
            }
            .foregroundStyle(palette.ink)
        }
    }

    private var systemSettingsButton: some View {
        Button("Ouvrir les Réglages d’iOS") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
        .buttonStyle(ReferenceButtonStyle())
        .padding(.vertical, 4)
    }

    private func update(_ change: @escaping () async -> Bool) {
        Task {
            _ = await change()
            notificationStatus = await model.notifications.status()
        }
    }

    private var locationLabel: String {
        switch model.locationStatus {
        case .authorizedWhenInUse, .authorizedAlways: return "Autorisée"
        case .denied, .restricted: return "Refusée"
        default: return "Non demandée"
        }
    }

    private var notificationNote: String {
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
    let back: () -> Void

    var body: some View {
        @Bindable var model = model
        PlatePage(title: "Widgets", back: back) {
            VStack(alignment: .leading, spacing: 18) {
                preview(.large, width: 338, height: 354)
                preview(.medium, width: 338, height: 158)
                preview(.small, width: 158, height: 158)
            }
            .padding(.top, 24)

            PlateSection(title: "Options", note: "Quand ses données ont plus de 40 minutes, un widget peut les actualiser une fois sans ouvrir l’app. Il suit aussi votre position si vous l’autorisez. iOS fixe le rythme réel, souvent entre 15 et 60 minutes.") {
                ChoiceRow(title: "Thème", options: WidgetThemePreference.allCases, label: \.label, selection: $model.settings.widgets.theme)
                SwitchRow(title: "Actualisation autonome", isOn: $model.settings.widgets.selfRefresh)
                PlateRow(title: "Liaison avec l’app") {
                    Text(SharedContainer.isShared ? "Active" : "Absente").font(.reading(.callout)).foregroundStyle(palette.soft)
                }
            }
            if !SharedContainer.isShared {
                Text("L’outil d’installation n’a pas conservé l’App Group d’ATMOS. Les widgets ne peuvent pas lire la météo de l’app : réinstallez-la avec les App Groups activés.")
                    .font(.reading(.footnote)).foregroundStyle(palette.markText).padding(.top, 8)
            }

            PlateSection(title: "Les ajouter") {
                Text("Écran d’accueil : appuyez longuement sur le fond, touchez Modifier, Ajouter un widget, puis cherchez ATMOS.\n\nÉcran verrouillé : appuyez longuement dessus, touchez Personnaliser, puis la zone des widgets.")
                    .font(.reading(.body))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 16)
            }
        }
    }

    private func preview(_ format: HomeWidgetFormat, width: CGFloat, height: CGFloat) -> some View {
        let entry = AtmosEntry(date: Date(), snapshot: model.snapshot, settings: model.settings, chart: model.isobars, chartDate: Date())
        let view = HomeWidgetView(entry: entry, format: format)
        return WidgetTheme(settings: model.settings, scene: view.scene) {
            view
                .frame(width: width, height: height)
                .background { WidgetSky(entry: entry, scene: view.scene) }
                // Même découpe que celle qu'iOS applique à l'écran d'accueil.
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
}
