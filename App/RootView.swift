import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var isPickingPlace = false

    var body: some View {
        @Bindable var model = model
        PaletteProvider {
            Group {
                if model.phase == .needsPlace {
                    OnboardingView(isPickingPlace: $isPickingPlace)
                        .transition(.opacity)
                } else {
                    TabView(selection: $model.tab) {
                        HomeView(isPickingPlace: $isPickingPlace)
                            .tabItem { Label("Maintenant", systemImage: "thermometer.medium") }
                            .tag(AppTab.home)
                        ForecastView()
                            .tabItem { Label("Prévisions", systemImage: "calendar") }
                            .tag(AppTab.forecast)
                        RadarView()
                            .tabItem { Label("Radar", systemImage: "map") }
                            .tag(AppTab.radar)
                        SettingsView(isPickingPlace: $isPickingPlace)
                            .tabItem { Label("Réglages", systemImage: "slider.horizontal.3") }
                            .tag(AppTab.settings)
                    }
                }
            }
            .animation(.easeInOut(duration: 0.4), value: model.phase == .needsPlace)
        }
        .sheet(isPresented: $isPickingPlace) {
            PaletteProvider { PlacePicker() }
        }
    }
}
