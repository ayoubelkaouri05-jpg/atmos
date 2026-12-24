import SwiftUI
import WidgetKit

@main
struct AtmosWidgetBundle: WidgetBundle {
    var body: some Widget {
        AtmosHomeWidget()
        AtmosLockWidget()
    }
}

/// Lit l'instantané partagé. Le réseau n'est sollicité que si cet instantané est périmé ou si l'iPhone
/// a changé de ville, et une seule fois pour tous les widgets d'un même réveil.
struct AtmosProvider: TimelineProvider {
    private static let repository = WeatherRepository()
    /// Âge à partir duquel un widget peut demander des données fraîches.
    private static let staleAfter: TimeInterval = 40 * 60

    func placeholder(in context: Context) -> AtmosEntry {
        AtmosEntry(date: Date(), snapshot: nil, settings: AtmosSettings())
    }

    func getSnapshot(in context: Context, completion: @escaping (AtmosEntry) -> Void) {
        completion(Self.entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AtmosEntry>) -> Void) {
        Task {
            let cache = WeatherCache()
            let settings = cache.settings()
            var snapshot = cache.snapshot()
            let now = Date()
            var refreshed = true

            if settings.widgets.selfRefresh,
               let place = await LocationService.widgets.widgetPlace(manual: settings.manualPlace, known: snapshot?.place) {
                do {
                    // Réutilise le cache s'il concerne ce lieu et a moins de 40 minutes.
                    snapshot = try await Self.repository.weather(for: place, maxAge: Self.staleAfter)
                } catch {
                    refreshed = false // Hors connexion : on garde le dernier instantané, qui porte le nom de sa ville.
                }
            }
            // La carte de pression se garde trois heures : ce n'est le plus souvent qu'une lecture du cache.
            if settings.widgets.selfRefresh, let place = snapshot?.place {
                _ = try? await PressureService().field(around: place.coordinate)
            }
            completion(Self.timeline(snapshot: snapshot, settings: settings, chart: Self.chart(for: snapshot, at: now),
                                     now: now, refreshed: refreshed))
        }
    }

    static func entry(at date: Date) -> AtmosEntry {
        let cache = WeatherCache()
        let snapshot = cache.snapshot(), chart = chart(for: snapshot, at: date)
        return AtmosEntry(date: date, snapshot: snapshot, settings: cache.settings(), chart: chart?.chart, chartDate: chart?.date)
    }

    private static func chart(for snapshot: WeatherSnapshot?, at date: Date) -> (chart: IsobarChart, date: Date)? {
        guard let snapshot, let field = WeatherCache().pressure(),
              field.isUsable(for: snapshot.place.coordinate, at: date) else { return nil }
        return (IsobarTracer.chart(for: field), field.fetchedAt)
    }

    /// Une entrée tout de suite, puis une par heure pleine : même sans réveil, le widget suit la prévision.
    /// iOS décide du moment réel du rafraîchissement ; `.after` n'est qu'une demande.
    static func timeline(snapshot: WeatherSnapshot?, settings: AtmosSettings,
                         chart: (chart: IsobarChart, date: Date)?, now: Date, refreshed: Bool) -> Timeline<AtmosEntry> {
        var dates = [now]
        if snapshot != nil {
            let nextHour = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 3600).rounded(.down) * 3600 + 3600)
            dates += (0..<12).map { nextHour.addingTimeInterval(Double($0) * 3600) }
        }
        let entries = dates.map { AtmosEntry(date: $0, snapshot: snapshot, settings: settings, chart: chart?.chart, chartDate: chart?.date) }
        let delay: TimeInterval = refreshed ? 60 * 60 : 30 * 60
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(delay)))
    }
}

struct AtmosHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "app.atmos.home", provider: AtmosProvider()) { entry in
            HomeWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("ATMOS")
        .description("La météo du moment et des prochaines heures.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

private struct HomeWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AtmosEntry

    var body: some View {
        let view = HomeWidgetView(entry: entry, format: format)
        WidgetTheme(settings: entry.settings, scene: view.scene) { view }
            .containerBackground(for: .widget) {
                WidgetTheme(settings: entry.settings, scene: view.scene) { WidgetSky(entry: entry, scene: view.scene) }
            }
            .widgetURL(URL(string: format == .small ? "atmos://home" : "atmos://forecast"))
    }

    private var format: HomeWidgetFormat {
        switch family {
        case .systemMedium: return .medium
        case .systemLarge: return .large
        default: return .small
        }
    }
}

struct AtmosLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "app.atmos.lock", provider: AtmosProvider()) { entry in
            LockWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("ATMOS")
        .description("La météo sur l’écran verrouillé.")
        .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

private struct LockWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AtmosEntry

    var body: some View {
        Group {
            switch family {
            case .accessoryInline: InlineWeather(entry: entry)
            case .accessoryCircular: CircularWeather(entry: entry)
            default: RectangularWeather(entry: entry)
            }
        }
        .containerBackground(for: .widget) { AccessoryBackdrop(isCircular: family == .accessoryCircular) }
        .widgetURL(URL(string: "atmos://home"))
    }
}

private struct AccessoryBackdrop: View {
    let isCircular: Bool
    var body: some View {
        if isCircular { AccessoryWidgetBackground() } else { Color.clear }
    }
}
