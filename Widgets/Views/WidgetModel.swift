import SwiftUI
import WidgetKit

struct AtmosEntry: TimelineEntry {
    let date: Date
    let snapshot: WeatherSnapshot?
    let settings: AtmosSettings
    var chart: IsobarChart?
    var chartDate: Date?

    var formatter: AtmosFormatter {
        AtmosFormatter(units: settings.units, timeZone: snapshot?.timeZone ?? .current)
    }

    /// Conditions à l'heure de l'entrée, ou `nil` si les données ne couvrent plus ce moment.
    var now: CurrentWeather? { snapshot?.conditions(at: date) }

    /// Isobares, tant qu'elles décrivent encore la situation.
    var isobars: IsobarChart? {
        guard let chart, let chartDate, !chart.isobars.isEmpty, date.timeIntervalSince(chartDate) < 6 * 3600 else { return nil }
        return chart
    }

    /// Au-delà de 3 h, l'heure des données est affichée : un widget ne fait pas passer du vieux pour du neuf.
    var staleTime: String? {
        guard let snapshot, snapshot.age(at: date) > 3 * 3600 else { return nil }
        return snapshot.age(at: date) < 20 * 3600
            ? "relevé de \(formatter.time(snapshot.fetchedAt))"
            : AtmosFormatter.age(snapshot.age(at: date))
    }
}

/// Raccourcis de texte communs aux formats.
struct WeatherLine {
    let entry: AtmosEntry
    let now: CurrentWeather

    var temperature: String { entry.formatter.temperature(now.temperature) }
    var condition: String { now.code.shortLabel(isDay: now.isDay) }

    var apparent: String? {
        now.apparentTemperature.map { "Ressenti \(entry.formatter.temperature($0))" }
    }

    /// Probabilité maximale de pluie sur les prochaines heures.
    func rainChance(hours: Int) -> Double? {
        entry.snapshot?.hours(from: entry.date, count: hours).compactMap(\.precipitationProbability).max()
    }

    var rainLine: String {
        guard let snapshot = entry.snapshot else { return "" }
        if now.code.isPrecipitation { return now.code.label(isDay: now.isDay) + " en cours" }
        guard let wet = SummaryComposer.nextWetHour(in: snapshot, at: entry.date) else { return "Sec sur 12\u{202F}h" }
        let noun = SummaryComposer.noun(for: wet.code)
        let chance = wet.precipitationProbability.map { ", \(entry.formatter.percent($0))" } ?? ""
        return wet.date <= entry.date
            ? "\(noun) dans l’heure\(chance)"
            : "\(noun) vers \(entry.formatter.hour(wet.date))\(chance)"
    }

    var spoken: String {
        var parts = [entry.snapshot?.place.name ?? "", temperature, now.code.label(isDay: now.isDay)]
        if let apparent { parts.append(apparent) }
        parts.append(rainLine)
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// Position du repère cuivre dans tous les widgets d'accueil. Les isobares sont calées dessus.
enum WidgetStation {
    static let mark = CGPoint(x: 22, y: 25)
}

/// Fond d'un widget : le ciel, puis les isobares réelles. iOS le retire de lui-même en mode teinté ou transparent.
struct WidgetSky: View {
    @Environment(\.palette) private var palette
    let entry: AtmosEntry
    let scene: SkyScene

    var body: some View {
        GeometryReader { proxy in
            Image("w-\(scene.rawValue)-\(palette.suffix)")
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .center)
                .clipped()
        }
        .background(palette.field)
        .overlay { LegibilityVeil(surface: .widget) }
        .overlay {
            if let chart = entry.isobars {
                IsobarLayer(chart: chart, anchor: WidgetStation.mark, lineWidth: 0.7, opacity: 0.23, showsLabels: false)
            }
        }
    }
}

/// Applique le thème choisi dans l'app, ou celui d'iOS.
struct WidgetTheme<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let settings: AtmosSettings
    var scene: SkyScene?
    @ViewBuilder let content: () -> Content

    var body: some View {
        let palette = AtmosPalette(isDark: settings.widgetForcesDark ?? (colorScheme == .dark), scene: scene, isOnSky: true)
        content()
            .environment(\.palette, palette)
            .foregroundStyle(palette.ink)
    }
}
