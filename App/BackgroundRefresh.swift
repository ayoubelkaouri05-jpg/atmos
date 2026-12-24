import BackgroundTasks
import Foundation
import WidgetKit

/// Actualisation en arrière-plan. iOS choisit le moment et la fréquence selon l'usage de l'app :
/// rien ne garantit qu'une alerte parte à l'heure voulue, et l'interface le dit.
enum BackgroundRefresh {
    static let identifier = "app.atmos.weather.refresh"

    static func schedule(settings: AtmosSettings) {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        // Avec l'alerte pluie on demande un réveil plus fréquent.
        request.earliestBeginDate = Date(timeIntervalSinceNow: settings.notifications.rainEnabled ? 15 * 60 : 45 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func run() async {
        let cache = WeatherCache()
        let settings = cache.settings()
        schedule(settings: settings)
        guard let old = cache.snapshot() else { return }
        // Pas de localisation en arrière-plan : on garde le dernier lieu connu.
        let place = settings.manualPlace ?? old.place
        guard let new = try? await WeatherRepository(cache: cache).weather(for: place, maxAge: 10 * 60) else { return }
        await NotificationService(cache: cache).process(old: old, new: new, settings: settings)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
