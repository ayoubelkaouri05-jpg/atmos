import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Binding var isPickingPlace: Bool

    var body: some View {
        ZStack {
            SkyBackground(scene: scene)
            switch model.phase {
            case .ready:
                if let snapshot = model.snapshot {
                    // Rafraîchit l'heure affichée chaque minute, sans appel réseau.
                    TimelineView(.everyMinute) { timeline in
                        if let now = snapshot.conditions(at: timeline.date) {
                            HomeContent(snapshot: snapshot, now: now, date: timeline.date, isPickingPlace: $isPickingPlace)
                        } else {
                            FailureView(error: model.notice ?? .offline)
                        }
                    }
                }
            case .failed(let error):
                FailureView(error: error)
            case .loading, .needsPlace:
                HomeSkeleton()
            }
        }
        .environment(\.palette, palette.onSky)
    }

    private var scene: SkyScene {
        guard let now = model.snapshot?.conditions(at: Date()) else { return .partlyNight }
        return now.code.scene(isDay: now.isDay)
    }
}

private struct HomeContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let snapshot: WeatherSnapshot
    let now: CurrentWeather
    let date: Date
    @Binding var isPickingPlace: Bool

    var body: some View {
        let f = model.formatter
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    Spacer(minLength: 24)
                    hero(f)
                        .padding(.bottom, 28)
                    HourStrip(hours: snapshot.hours(from: date, count: 24), formatter: f)
                }
                .frame(minHeight: proxy.size.height * 0.94)

                VStack(alignment: .leading, spacing: 0) {
                    shortcuts(f)
                    ConditionDetails(snapshot: snapshot, now: now, date: date, formatter: f)
                        .padding(.top, 28)
                    Attribution(text: "Prévisions Open-Meteo", url: "https://open-meteo.com/")
                        .padding(.vertical, 28)
                }
                .padding(.horizontal, 24)
                .background(alignment: .top) {
                    // Le contenu détaillé repose sur un fond uni : le ciel ne gêne pas la lecture.
                    palette.background.opacity(palette.isDark ? 0.72 : 0.80)
                        .padding(.bottom, -600)
                }
            }
            .scrollIndicators(.hidden)
            .refreshable { await model.refresh(force: true) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { isPickingPlace = true } label: {
                HStack(spacing: 6) {
                    Text(snapshot.place.name).font(.title2.weight(.medium))
                    Image(systemName: snapshot.place.source == .device ? "location.fill" : "chevron.down")
                        .font(.caption)
                        .foregroundStyle(palette.soft)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Lieu : \(snapshot.place.name)")
            .accessibilityHint("Changer de ville")
            FreshnessLine(snapshot: snapshot, date: date)
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
    }

    private func hero(_ f: AtmosFormatter) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(f.temperature(now.temperature))
                .figure(148, limit: 176)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.leading, -8)
                .padding(.vertical, -10)
                .contentTransition(.numericText())
            Text(now.code.label(isDay: now.isDay))
                .font(.title.weight(.regular))
            HStack(spacing: 14) {
                if let apparent = now.apparentTemperature {
                    Text("Ressenti \(f.temperature(apparent))")
                }
                if let day = snapshot.today(at: date) {
                    Text("Min. \(f.temperature(day.minimum))")
                    Text("Max. \(f.temperature(day.maximum))")
                }
            }
            .font(.body)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(palette.soft)
            .padding(.top, 6)
            Text(SummaryComposer.summary(for: snapshot, at: date, formatter: f))
                .font(.body.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
        }
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }

    private func shortcuts(_ f: AtmosFormatter) -> some View {
        let days = snapshot.days(from: date, count: 2)
        return VStack(spacing: 0) {
            if days.count == 2 {
                let tomorrow = days[1]
                ShortcutRow(symbol: tomorrow.code.symbol(isDay: true), title: "Demain, \(tomorrow.code.label(isDay: true).lowercased())",
                            detail: "\(f.temperature(tomorrow.minimum)) / \(f.temperature(tomorrow.maximum))") {
                    model.tab = .forecast
                }
                Hairline()
            }
            ShortcutRow(symbol: "map", title: "Radar des précipitations", detail: "2 dernières heures") {
                model.tab = .radar
            }
        }
        .padding(.top, 8)
    }
}

/// Âge des données, et problème éventuel.
struct FreshnessLine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let snapshot: WeatherSnapshot
    let date: Date

    var body: some View {
        HStack(spacing: 6) {
            if let notice = model.notice {
                Image(systemName: notice == .offline ? "wifi.slash" : "exclamationmark.circle")
                Text(notice == .offline ? "Hors connexion. Prévisions reçues " + AtmosFormatter.age(snapshot.age(at: date))
                     : (notice.errorDescription ?? ""))
            } else if model.isRefreshing {
                Text("Actualisation…")
            } else {
                Text("Actualisé " + AtmosFormatter.age(snapshot.age(at: date)))
            }
        }
        .font(.footnote)
        .foregroundStyle(palette.soft)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct HourStrip: View {
    @Environment(\.palette) private var palette
    let hours: [HourForecast]
    let formatter: AtmosFormatter

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(hours.enumerated()), id: \.element.id) { index, hour in
                    VStack(spacing: 9) {
                        Text(index == 0 ? "Mnt" : formatter.hour(hour.date))
                            .font(.footnote)
                            .foregroundStyle(palette.soft)
                        Image(systemName: hour.code.symbol(isDay: hour.isDay))
                            .font(.body)
                            .frame(height: 22)
                        Text(formatter.temperature(hour.temperature))
                            .font(.body.weight(.medium))
                            .monospacedDigit()
                        Text(hour.precipitationProbability.map { formatter.percent($0) } ?? "–")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle((hour.precipitationProbability ?? 0) >= 40 ? palette.accent : palette.soft)
                    }
                    .frame(minWidth: 58)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken(hour, isNow: index == 0))
                }
            }
            .padding(.horizontal, 12)
        }
        .scrollIndicators(.hidden)
        .padding(.vertical, 16)
        .overlay(alignment: .top) { Hairline().padding(.horizontal, 24) }
    }

    private func spoken(_ hour: HourForecast, isNow: Bool) -> String {
        var text = "\(isNow ? "Maintenant" : formatter.hour(hour.date)), \(formatter.temperature(hour.temperature)), \(hour.code.label(isDay: hour.isDay))"
        if let chance = hour.precipitationProbability { text += ", pluie \(formatter.percent(chance))" }
        return text
    }
}

private struct ShortcutRow: View {
    @Environment(\.palette) private var palette
    let symbol: String
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).frame(width: 26).foregroundStyle(palette.soft)
                Text(title).font(.body.weight(.medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text(detail).font(.subheadline).foregroundStyle(palette.soft).monospacedDigit()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(palette.soft)
            }
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct ConditionDetails: View {
    @Environment(\.palette) private var palette
    let snapshot: WeatherSnapshot
    let now: CurrentWeather
    let date: Date
    let formatter: AtmosFormatter

    private struct Item: Identifiable {
        let title: String
        let value: String
        let note: String?
        var id: String { title }
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 24, alignment: .topLeading),
                            GridItem(.flexible(), spacing: 24, alignment: .topLeading)],
                  alignment: .leading, spacing: 26) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title).font(.footnote).foregroundStyle(palette.soft)
                    Text(item.value).font(.title2.weight(.light)).monospacedDigit()
                    if let note = item.note {
                        Text(note).font(.footnote).foregroundStyle(palette.soft)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// Une donnée absente n'est pas affichée, plutôt que remplacée par un zéro.
    private var items: [Item] {
        var items: [Item] = []
        if let wind = now.windSpeed {
            let direction = now.windDirection.map { "De \(AtmosFormatter.compass($0))" }
            let gusts = now.windGusts.map { "rafales \(formatter.wind($0))" }
            items.append(Item(title: "Vent", value: formatter.wind(wind),
                              note: [direction, gusts].compactMap { $0 }.joined(separator: ", ")))
        }
        if let humidity = now.humidity {
            items.append(Item(title: "Humidité", value: formatter.percent(humidity), note: nil))
        }
        if let day = snapshot.today(at: date) {
            if let rain = day.precipitationSum {
                items.append(Item(title: "Précipitations du jour", value: formatter.precipitation(rain), note: nil))
            }
            if let uv = day.uvIndexMax {
                items.append(Item(title: "Indice UV max.", value: AtmosFormatter.integer(uv), note: uvLabel(uv)))
            }
            if let sunrise = day.sunrise { items.append(Item(title: "Lever du soleil", value: formatter.time(sunrise), note: nil)) }
            if let sunset = day.sunset { items.append(Item(title: "Coucher du soleil", value: formatter.time(sunset), note: nil)) }
        }
        return items
    }

    private func uvLabel(_ value: Double) -> String {
        switch value.rounded() {
        case ..<3: return "Faible"
        case ..<6: return "Modéré"
        case ..<8: return "Élevé"
        case ..<11: return "Très élevé"
        default: return "Extrême"
        }
    }
}
