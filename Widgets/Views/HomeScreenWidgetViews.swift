import SwiftUI
import WidgetKit

enum HomeWidgetFormat {
    case small, medium, large
}

struct HomeWidgetView: View {
    let entry: AtmosEntry
    let format: HomeWidgetFormat

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, let now = entry.now {
                let line = WeatherLine(entry: entry, now: now)
                switch format {
                case .small: SmallWeather(entry: entry, snapshot: snapshot, line: line)
                case .medium: MediumWeather(entry: entry, snapshot: snapshot, line: line)
                case .large: LargeWeather(entry: entry, snapshot: snapshot, line: line)
                }
            } else {
                WidgetNotice(entry: entry)
            }
        }
        .padding(format == .large ? 18 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    var scene: SkyScene { entry.now.map { $0.code.scene(isDay: $0.isDay) } ?? .cloudy }
}

/// État sans données : il dit quoi faire, sans afficher de faux chiffres.
private struct WidgetNotice: View {
    @Environment(\.palette) private var palette
    let entry: AtmosEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("ATMOS").font(.caption.weight(.medium)).foregroundStyle(palette.soft)
            Spacer(minLength: 0)
            Text(entry.snapshot == nil ? "Pas encore de météo" : "Prévisions expirées")
                .font(.headline)
            Text(SharedContainer.isShared
                 ? "Ouvrez l’app pour la charger."
                 : "L’app n’est pas reliée aux widgets. Voir Réglages, Widgets.")
                .font(.caption)
                .foregroundStyle(palette.soft)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct PlaceHeader: View {
    @Environment(\.palette) private var palette
    let entry: AtmosEntry
    let snapshot: WeatherSnapshot

    var body: some View {
        HStack(spacing: 4) {
            Text(snapshot.place.name)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let stale = entry.staleTime {
                Text(stale).font(.caption2).foregroundStyle(palette.soft).lineLimit(1)
            }
        }
    }
}

private struct SmallWeather: View {
    @Environment(\.palette) private var palette
    let entry: AtmosEntry
    let snapshot: WeatherSnapshot
    let line: WeatherLine

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                PlaceHeader(entry: entry, snapshot: snapshot)
                Spacer(minLength: 6)
                Image(systemName: line.now.code.symbol(isDay: line.now.isDay))
                    .font(.subheadline)
                    .foregroundStyle(palette.soft)
                    .widgetAccentable()
            }
            Spacer(minLength: 0)
            Text(line.temperature)
                .figure(64, limit: 68)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.leading, -3)
                .widgetAccentable()
            Text(line.now.code.shortLabel(isDay: line.now.isDay))
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let apparent = line.apparent {
                Text(apparent)
                    .font(.caption)
                    .foregroundStyle(palette.soft)
                    .lineLimit(1)
                    .padding(.top, 1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spoken)
    }
}

private struct MediumWeather: View {
    @Environment(\.palette) private var palette
    let entry: AtmosEntry
    let snapshot: WeatherSnapshot
    let line: WeatherLine

    var body: some View {
        let hours = Array(snapshot.hours(from: entry.date, count: 6).dropFirst())
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                PlaceHeader(entry: entry, snapshot: snapshot).layoutPriority(1)
                Spacer(minLength: 0)
                Text(line.rainLine)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(line.temperature)
                        .figure(60, limit: 64)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.leading, -3)
                        .widgetAccentable()
                    Text(line.now.code.shortLabel(isDay: line.now.isDay))
                        .font(.footnote.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let apparent = line.apparent {
                        Text(apparent).font(.caption).foregroundStyle(palette.soft).lineLimit(1).padding(.top, 1)
                    }
                }
                .frame(width: 104, alignment: .leading)
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(hours) { hour in
                        HourColumn(entry: entry, hour: hour)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spoken)
    }
}

private struct HourColumn: View {
    @Environment(\.palette) private var palette
    let entry: AtmosEntry
    let hour: HourForecast

    var body: some View {
        VStack(spacing: 7) {
            Text(entry.formatter.hour(hour.date))
                .font(.caption2)
                .foregroundStyle(palette.soft)
            Image(systemName: hour.code.symbol(isDay: hour.isDay))
                .font(.footnote)
                .frame(height: 18)
                .widgetAccentable()
            Text(entry.formatter.temperature(hour.temperature))
                .font(.callout.weight(.medium))
                .monospacedDigit()
            Text(hour.precipitationProbability.map { entry.formatter.percent($0) } ?? "–")
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle((hour.precipitationProbability ?? 0) >= 40 ? palette.accent : palette.soft)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 2.5)
        .frame(maxWidth: .infinity)
    }
}

private struct LargeWeather: View {
    @Environment(\.palette) private var palette
    let entry: AtmosEntry
    let snapshot: WeatherSnapshot
    let line: WeatherLine

    var body: some View {
        let hours = snapshot.hours(from: entry.date, count: 13)
        let days = Array(snapshot.days(from: entry.date, count: 5).dropFirst())
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    PlaceHeader(entry: entry, snapshot: snapshot)
                    Text(line.temperature)
                        .figure(68, limit: 72)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.leading, -3)
                        .padding(.vertical, -4)
                        .widgetAccentable()
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(line.now.code.label(isDay: line.now.isDay))
                        .font(.subheadline.weight(.medium))
                        .minimumScaleFactor(0.75)
                    if let apparent = line.apparent {
                        Text(apparent).font(.caption).foregroundStyle(palette.soft)
                    }
                    if let wind = line.now.windSpeed {
                        Label(entry.formatter.wind(wind), systemImage: "wind")
                            .font(.caption).foregroundStyle(palette.soft)
                    }
                    Label(line.rainLine, systemImage: "drop")
                        .font(.caption.weight(.medium)).foregroundStyle(palette.accent)
                        .minimumScaleFactor(0.75)
                }
                .lineLimit(1)
                .labelStyle(TightLabelStyle())
            }
            Spacer(minLength: 6)
            HourlyGraph(hours: hours, formatter: entry.formatter)
                .frame(height: 98)
            Spacer(minLength: 8)
            Hairline()
            Spacer(minLength: 6)
            DayTable(days: days, entry: entry)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spoken)
    }
}

struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
    }
}

/// Courbe de température sur 12 h, avec la probabilité de pluie en barres fines.
struct HourlyGraph: View {
    @Environment(\.palette) private var palette
    let hours: [HourForecast]
    let formatter: AtmosFormatter

    var body: some View {
        GeometryReader { proxy in
            let inset: CGFloat = 12
            let area = CGRect(x: inset, y: 20, width: proxy.size.width - 2 * inset, height: 28)
            let points = CurveMath.points(hours.map { formatter.units.temperature.convert($0.temperature) }, in: area)
            let base = proxy.size.height - 16
            ZStack(alignment: .topLeading) {
                ForEach(Array(hours.enumerated()), id: \.element.id) { index, hour in
                    if points.indices.contains(index), let chance = hour.precipitationProbability, chance >= 10 {
                        let height = max(3, 24 * CGFloat(chance) / 100)
                        Capsule()
                            .fill(chance >= 40 ? palette.accent : palette.hairline)
                            .frame(width: 3, height: height)
                            .position(x: points[index].x, y: base - height / 2)
                    }
                }
                CurveMath.path(points)
                    .stroke(palette.ink, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .widgetAccentable()
                if let first = points.first {
                    Circle().fill(palette.ink).frame(width: 6, height: 6).position(first).widgetAccentable()
                }
                ForEach(Array(stride(from: 0, to: hours.count, by: 3)), id: \.self) { index in
                    if points.indices.contains(index) {
                        Text(formatter.temperature(hours[index].temperature))
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .fixedSize()
                            .position(x: points[index].x + 2, y: points[index].y - 13)
                        Text(index == 0 ? "Mnt" : formatter.hour(hours[index].date))
                            .font(.caption2)
                            .foregroundStyle(palette.soft)
                            .fixedSize()
                            .position(x: points[index].x, y: proxy.size.height - 5)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct DayTable: View {
    @Environment(\.palette) private var palette
    let days: [DayForecast]
    let entry: AtmosEntry

    var body: some View {
        let low = days.map(\.minimum).min() ?? 0
        let high = days.map(\.maximum).max() ?? 1
        VStack(spacing: 8) {
            ForEach(days) { day in
                HStack(spacing: 10) {
                    Text(entry.formatter.weekday(day.date, relativeTo: entry.date, short: true))
                        .frame(width: 34, alignment: .leading)
                    Image(systemName: day.code.symbol(isDay: true))
                        .frame(width: 20)
                        .widgetAccentable()
                    Text((day.precipitationProbability ?? 0) >= 20 ? entry.formatter.percent(day.precipitationProbability ?? 0) : "")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(palette.accent)
                        .frame(width: 32, alignment: .leading)
                    Text(entry.formatter.temperature(day.minimum))
                        .foregroundStyle(palette.soft)
                        .frame(width: 30, alignment: .trailing)
                    TemperatureRangeBar(low: day.minimum, high: day.maximum, weekLow: low, weekHigh: high)
                    Text(entry.formatter.temperature(day.maximum))
                        .frame(width: 30, alignment: .trailing)
                }
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
        }
    }
}
