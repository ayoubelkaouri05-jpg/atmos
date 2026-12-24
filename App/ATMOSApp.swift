import SwiftUI

@main
struct ATMOSApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(colorScheme)
                .onOpenURL { model.open($0) }
                .task { await model.start() }
        }
        .onChange(of: scenePhase) { old, new in
            switch new {
            case .active where old != .active && model.snapshot != nil:
                Task { await model.refresh() }
            case .background:
                BackgroundRefresh.schedule(settings: model.settings)
            default:
                break
            }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            await BackgroundRefresh.run()
        }
    }

    private var colorScheme: ColorScheme? {
        switch model.settings.theme {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}
