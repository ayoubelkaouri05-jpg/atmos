import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var isPickingPlace = false

    var body: some View {
        @Bindable var model = model
        PaletteProvider(scene: model.scene) {
            Group {
                if model.phase == .needsPlace {
                    OnboardingView(isPickingPlace: $isPickingPlace)
                        .transition(.opacity)
                } else {
                    // TabView garde l'état de chaque rubrique ; sa barre est remplacée par la nôtre.
                    TabView(selection: $model.tab) {
                        page(.home) { HomeView(isPickingPlace: $isPickingPlace) }
                        page(.forecast) { ForecastView() }
                        page(.radar) { RadarView() }
                        page(.settings) { SettingsView(isPickingPlace: $isPickingPlace) }
                    }
                }
            }
            .animation(.easeInOut(duration: 0.4), value: model.phase == .needsPlace)
        }
        .sheet(isPresented: $isPickingPlace) {
            PaletteProvider(scene: model.scene) { PlacePicker() }
        }
    }

    private func page(_ tab: AppTab, @ViewBuilder content: () -> some View) -> some View {
        content()
            .toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ObservatoryNavigation(selection: Binding(get: { model.tab }, set: { model.tab = $0 }))
            }
            .tag(tab)
    }
}
