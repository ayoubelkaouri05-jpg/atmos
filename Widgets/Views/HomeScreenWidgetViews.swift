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
                case .small: SmallPlate(entry: entry, snapshot: snapshot, line: line)
                case .medium: MediumPlate(entry: entry, snapshot: snapshot, line: line)
                case .large: LargePlate(entry: entry, snapshot: snapshot, line: line)
                }
            } else {
                EmptyPlate(entry: entry)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    var scene: SkyScene { entry.now.map { $0.code.scene(isDay: $0.isDay) } ?? .cloudy }
}

/// Repère et nom du lieu, à l'endroit exact d'où partent les isobares.
private struct StationTitle: View {
    @Environment(\.palette) private var palette
    let entry: AtmosEntry
    let name: String
    var detail: String?

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            StationMark(size: 11)
                .padding(.leading, WidgetStation.mark.x - 5.5)
                .padding(.top, WidgetStation.mark.y - 5.5)
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.reading(.subheadline, weight: .semibold))
                    .minimumScaleFactor(0.75)
                if let line = entry.staleTime ?? detail {
                    Text(line).font(.reading(.caption)).foregroundStyle(palette.soft).minimumScaleFactor(0.8)
                }
            }
            .lineLimit(1)
            .padding(.top, WidgetStation.mark.y - 10)
        }
    }
}

/// État sans données : il dit quoi faire, sans afficher de faux chiffres.
private struct EmptyPlate: View {
    @Environment(\.palette) private var palette
    let entry: AtmosEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            StationTitle(entry: AtmosEntry(date: entry.date, snapshot: nil, settings: entry.settings), name: "Atmos")
            Spacer(minLength: 0)
            Group {
                Text(entry.snapshot == nil ? "Aucun relevé" : "Relevé expiré").font(.reading(.title3))
                Text(SharedContainer.isShared
                     ? "Ouvrez l’app pour le recevoir."
                     : "App non reliée : voir Réglages, Widgets.")
                    .font(.reading(.caption))
                    .foregroundStyle(palette.soft)
            }
            .padding(.horizontal, 17)
        }
        .padding(.bottom, 16)
        .accessibilityElement(children: .combine)
    }
}

/// Petit : un chiffre qui occupe la plaque, débordant vers la droite.
private struct SmallPlate: View {
    @Environment(\.palette) private var palette
    let entry: AtmosEntry
    let snapshot: WeatherSnapshot
    let line: WeatherLine

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StationTitle(entry: entry, name: snapshot.place.name)
                .padding(.trailing, 12)
            Spacer(minLength: 0)
            TemperatureFigure(text: line.temperature, size: 98, limit: 100)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 10)
                .padding(.leading, 12)
                .widgetAccentable()
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(line.condition).font(.reading(.footnote, weight: .semibold)).minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                if let apparent = line.now.apparentTemperature {
                    // Entre parenthèses : le ressenti, comme une note en marge.
                    Text("(\(entry.formatter.temperature(apparent)))").font(.reading(.footnote)).foregroundStyle(palette.soft)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 17)
            .padding(.bottom, 15)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spoken)
    }
}

/// Moyen : le chiffre à gauche, le tracé des prochaines heures traverse le reste de la plaque.
private struct MediumPlate: View {
    @Environment(\.palette) private var palette
    let entry: AtmosEntry
    let snapshot: WeatherSnapshot
    let line: WeatherLine

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                StationTitle(entry: entry, name: snapshot.place.name).layoutPriority(1)
                Spacer(minLength: 0)
                Text(line.rainLine)
                    .font(.reading(.footnote)).italic()
                    .foregroundStyle(palette.soft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.top, WidgetStation.mark.y - 9)
                    .padding(.trailing, 18)
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 0) {
                VStack(alignment: .leading, spacing: 9) {
                    TemperatureFigure(text: line.temperature, size: 82, limit: 84).widgetAccentable()
                    Text(line.condition).font(.reading(.footnote, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(width: 112, alignment: .leading)
                .padding(.leading, 14)
                .padding(.bottom, 15)
                HourTrace(hours: snapshot.hours(from: entry.date, count: 10), formatter: entry.formatter,
                          stride: 3, inset: 14, temperatureSize: 15, hourSize: 10)
                    .frame(height: 104)
                    .padding(.bottom, 9)
                    .widgetAccentable()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spoken)
    }
}

/// Grand : la page complète, du ciel à la tendance de la semaine.
private struct LargePlate: View {
    @Environment(\.palette) private var palette
    let entry: AtmosEntry
    let snapshot: WeatherSnapshot
    let line: WeatherLine

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 14) {
                    StationTitle(entry: entry, name: snapshot.place.name)
                    TemperatureFigure(text: line.temperature, size: 108, limit: 110)
                        .padding(.leading, 13)
                        .widgetAccentable()
                }
                .layoutPriority(1)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(line.condition).font(.reading(.subheadline, weight: .semibold))
                    if let apparent = line.apparent { note(apparent) }
                    note(line.rainLine)
                    if let speed = line.now.windSpeed {
                        HStack(spacing: 7) {
                            if let direction = line.now.windDirection {
                                WindBarbView(speed: speed, direction: direction, size: 17).foregroundStyle(palette.soft)
                            }
                            note("Vent \(entry.formatter.wind(speed))")
                        }
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.top, WidgetStation.mark.y - 10)
                .padding(.trailing, 18)
            }
            Spacer(minLength: 4)
            HourTrace(hours: snapshot.hours(from: entry.date, count: 13), formatter: entry.formatter,
                      stride: 3, inset: 20, temperatureSize: 15, hourSize: 10)
                .frame(height: 94)
                .widgetAccentable()
            Spacer(minLength: 4)
            WeekBand(days: snapshot.days(from: entry.date, count: 7), formatter: entry.formatter, date: entry.date,
                     figureSize: 13.5, labelSize: 10, showsRain: false)
                .frame(height: 98)
                .padding(.horizontal, 6)
                .padding(.bottom, 9)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spoken)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.reading(.caption)).foregroundStyle(palette.soft)
    }
}
