import Foundation
import UserNotifications

/// Notifications locales. Les décisions sont prises par `AlertEngine` ; ce service ne fait que les présenter.
struct NotificationService: Sendable {
    let cache: WeatherCache

    func status() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// À appeler après une actualisation en arrière-plan.
    func process(old: WeatherSnapshot?, new: WeatherSnapshot, settings: AtmosSettings, now: Date = Date()) async {
        let preferences = settings.notifications
        guard preferences.anyEnabled else { return }
        if preferences.quietNight, AlertEngine.isQuietHour(now, in: new.timeZone) { return }
        let authorization = await status()
        guard authorization == .authorized || authorization == .provisional else { return }

        let formatter = AtmosFormatter(units: settings.units, timeZone: new.timeZone)
        var candidates: [WeatherAlert] = []
        if preferences.rainEnabled,
           let alert = AlertEngine.imminentRain(in: new, at: now, formatter: formatter) {
            candidates.append(alert)
        }
        if preferences.changesEnabled, let old,
           let alert = AlertEngine.significantChange(from: old, to: new, at: now, formatter: formatter) {
            candidates.append(alert)
        }

        var ledger = cache.ledger()
        for alert in candidates where !ledger.isDuplicate(alert, at: now) {
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.sound = .default
            content.threadIdentifier = "atmos.weather"
            let request = UNNotificationRequest(identifier: "atmos.\(alert.kind.rawValue)", content: content, trigger: nil)
            guard (try? await UNUserNotificationCenter.current().add(request)) != nil else { continue }
            ledger.record(alert, at: now)
        }
        try? cache.save(ledger)
    }
}
