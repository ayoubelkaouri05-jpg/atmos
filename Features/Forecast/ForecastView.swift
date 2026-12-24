import SwiftUI

/// Prévisions : une frise verticale où le temps descend la page, puis la semaine en une seule bande.
struct ForecastView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var measure: HourlyMeasure = .rain
    @State private var showsTwoDays = false
    @State private var selectedDay: Date?

    var body: some View {
        ZStack {
            palette.field.ignoresSafeArea()
            if let snapshot = model.snapshot {
                TimelineView(.everyMinute) { timeline in
                    content(snapshot, date: timeline.date)
                }
            } else if case .failed(let error) = model.phase {
                FailureView(error: error)
            } else {
                LoadingPlate()
            }
        }
    }

    private func content(_ snapshot: WeatherSnapshot, date: Date) -> some View {
        let f = model.formatter
        let hours = snapshot.hours(from: date, count: showsTwoDays ? 48 : 24)
        let days = snapshot.days(from: date, count: 7)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Prévisions")
                        .font(.system(size: 46, design: .serif))
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                    Text("\(snapshot.place.name), \(f.longDate(date))").font(.reading(.body)).italic().foregroundStyle(palette.soft)
                    FreshnessLine(snapshot: snapshot, date: date).padding(.top, 4)
                }
                .padding(.horizontal, 24)
                .padding(.top, 22)

                week(days, date: date, f: f)
                    .padding(.top, 34)

                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("Heure par heure").font(.reading(.title2)).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 12)
                }
                .padding(.horizontal, 24)
                .padding(.top, 44)

                MeasureSelector(selection: $measure)
                    .padding(.leading, 24)
                    .padding(.top, 6)

                HourRiver(hours: hours, measure: measure, formatter: f, date: date)
                    .padding(.top, 10)

                Button(showsTwoDays ? "Revenir à 24 heures" : "Afficher les 24 heures suivantes") {
                    withAnimation(.easeInOut(duration: 0.3)) { showsTwoDays.toggle() }
                }
                .buttonStyle(ReferenceButtonStyle())
                .padding(.horizontal, 24)
                .padding(.top, 14)

                Attribution(text: "Données Open-Meteo", url: "https://open-meteo.com/")
                    .padding(24)
            }
        }
        .defaultScrollAnchor(LaunchOptions.scrollAnchor)
        .statusBarCover()
        .refreshable { await model.refresh(force: true) }
    }

    // MARK: Semaine

    private func week(_ days: [DayForecast], date: Date, f: AtmosFormatter) -> some View {
        let chosen = days.first { $0.date == selectedDay } ?? days.first
        return VStack(alignment: .leading, spacing: 18) {
            WeekBand(days: days, formatter: f, date: date, selected: chosen?.date)
                .frame(height: 236)
                .overlay {
                    HStack(spacing: 0) {
                        ForEach(days) { day in
                            Button { selectedDay = day.date } label: { Color.clear.contentShape(Rectangle()) }
                                .buttonStyle(.plain)
                                .accessibilityLabel(spoken(day, date: date, f: f))
                                .accessibilityAddTraits(chosen?.date == day.date ? [.isSelected] : [])
                        }
                    }
                }
                .padding(.horizontal, 10)
            if let chosen {
                DayNote(day: chosen, date: date, formatter: f)
                    .padding(.horizontal, 24)
            }
        }
    }

    private func spoken(_ day: DayForecast, date: Date, f: AtmosFormatter) -> String {
        var text = "\(f.weekday(day.date, relativeTo: date)), \(day.code.label(isDay: true)), de \(f.temperature(day.minimum)) à \(f.temperature(day.maximum))"
        if let value = day.precipitationProbability { text += ", pluie \(f.percent(value))" }
        return text
    }
}

/// Mesure affichée dans la marge droite de la frise. La température, elle, est toujours visible.
enum HourlyMeasure: String, CaseIterable, Identifiable {
    case rain, wind, humidity
    var id: String { rawValue }
    var label: String {
        switch self {
        case .rain: return "Pluie"
        case .wind: return "Vent"
        case .humidity: return "Humidité"
        }
    }
}

private struct MeasureSelector: View {
    @Environment(\.palette) private var palette
    @Binding var selection: HourlyMeasure

    var body: some View {
        HStack(spacing: 24) {
            ForEach(HourlyMeasure.allCases) { measure in
                Button { selection = measure } label: {
                    Text(measure.label)
                        .font(.reading(.body))
                        .foregroundStyle(selection == measure ? palette.ink : palette.soft)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(selection == measure ? palette.mark : .clear).frame(height: 1.5).offset(y: 5)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == measure ? [.isSelected] : [])
            }
        }
    }
}

/// Détail du jour choisi, rédigé en deux colonnes.
private struct DayNote: View {
    @Environment(\.palette) private var palette
    let day: DayForecast
    let date: Date
    let formatter: AtmosFormatter

    private struct Detail: Identifiable {
        let title: String
        let value: String
        var id: String { title }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            VStack(alignment: .leading, spacing: 4) {
                Text(formatter.weekday(day.date, relativeTo: date)).font(.reading(.title3, weight: .semibold))
                Text(day.code.label(isDay: true)).font(.reading(.callout)).italic().foregroundStyle(palette.soft)
            }
            .frame(width: 124, alignment: .leading)
            VStack(alignment: .leading, spacing: 7) {
                ForEach(details) { item in
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.title).foregroundStyle(palette.soft)
                        Spacer(minLength: 6)
                        Text(item.value).multilineTextAlignment(.trailing)
                    }
                    .font(.reading(.subheadline))
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var details: [Detail] {
        var rows: [Detail] = []
        func add(_ title: String, _ value: String) { rows.append(Detail(title: title, value: value)) }
        if let rain = day.precipitationSum {
            let chance = day.precipitationProbability.map { ", \(formatter.percent($0))" } ?? ""
            add("Pluie", formatter.precipitation(rain) + chance)
        }
        if let wind = day.windSpeedMax { add("Vent max.", formatter.wind(wind)) }
        if let gusts = day.windGustsMax { add("Rafales", formatter.wind(gusts)) }
        if let humidity = day.humidityMean { add("Humidité", formatter.percent(humidity)) }
        if let uv = day.uvIndexMax { add("Indice UV", AtmosFormatter.integer(uv)) }
        if let sunrise = day.sunrise, let sunset = day.sunset {
            add("Soleil", "\(formatter.time(sunrise)) – \(formatter.time(sunset))")
        }
        return rows
    }
}

/// La frise : une ligne par heure, la température serpente au centre, la mesure choisie dans la marge.
private struct HourRiver: View {
    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 40
    let hours: [HourForecast]
    let measure: HourlyMeasure
    let formatter: AtmosFormatter
    let date: Date

    private let leading: CGFloat = 116
    private let trailing: CGFloat = 128

    var body: some View {
        ZStack(alignment: .topLeading) {
            river
            VStack(spacing: 0) {
                ForEach(Array(hours.enumerated()), id: \.element.id) { index, hour in
                    row(index, hour)
                        .frame(height: rowHeight)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(HourSpeech.text(hour, formatter, isNow: index == 0))
                }
            }
        }
        .frame(height: rowHeight * CGFloat(hours.count))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var river: some View {
        Canvas { context, size in
            let channel = CGRect(x: leading, y: 0, width: size.width - leading - trailing - 34, height: size.height)
            let ratios = CurveMath.normalized(hours.map { formatter.units.temperature.convert($0.temperature) })
            let points = ratios.enumerated().map {
                CGPoint(x: channel.minX + $0.element * channel.width, y: rowHeight * (CGFloat($0.offset) + 0.5))
            }
            guard points.count > 1 else { return }

            // Graduation du temps, à gauche du chenal.
            var ticks = Path()
            let axis = leading - 14
            ticks.move(to: CGPoint(x: axis, y: points[0].y)); ticks.addLine(to: CGPoint(x: axis, y: points[points.count - 1].y))
            for (i, point) in points.enumerated() {
                ticks.move(to: CGPoint(x: axis, y: point.y)); ticks.addLine(to: CGPoint(x: axis - (i % 3 == 0 ? 8 : 4), y: point.y))
            }
            context.stroke(ticks, with: .color(palette.rule), lineWidth: 0.75)

            context.stroke(CurveMath.verticalPath(points), with: .color(palette.ink),
                           style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            for (i, point) in points.enumerated() {
                context.draw(Text(formatter.temperature(hours[i].temperature)).font(.system(size: 18, design: .serif)).foregroundStyle(palette.ink),
                             at: CGPoint(x: point.x + 11, y: point.y), anchor: .leading)
            }
            var now = Path()
            now.move(to: CGPoint(x: axis - 8, y: points[0].y)); now.addLine(to: points[0])
            context.stroke(now, with: .color(palette.mark), lineWidth: 1)
            context.fill(Path(ellipseIn: CGRect(x: points[0].x - 3.5, y: points[0].y - 3.5, width: 7, height: 7)), with: .color(palette.mark))
        }
        .accessibilityHidden(true)
    }

    private func row(_ index: Int, _ hour: HourForecast) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if index == 0 {
                    Text("Maintenant").font(.reading(.footnote, weight: .semibold))
                } else if isMidnight(hour) {
                    Text(formatter.weekday(hour.date, relativeTo: date)).font(.reading(.callout, weight: .semibold))
                } else {
                    Text(formatter.hour(hour.date)).font(.system(.footnote, weight: .medium)).monospacedDigit().foregroundStyle(palette.soft)
                }
                // Le temps est nommé là où il change.
                if index == 0 || hours[index - 1].code.shortLabel(isDay: true) != hour.code.shortLabel(isDay: true) {
                    Text(hour.code.shortLabel(isDay: hour.isDay)).font(.reading(.caption)).italic()
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: leading - 50, alignment: .leading)
            Spacer(minLength: 0)
            margin(hour).frame(width: trailing, alignment: .trailing)
        }
        .padding(.horizontal, 24)
    }

    private func isMidnight(_ hour: HourForecast) -> Bool { formatter.hour(hour.date).hasPrefix("0") }

    @ViewBuilder private func margin(_ hour: HourForecast) -> some View {
        switch measure {
        case .rain:
            if let chance = hour.precipitationProbability {
                HStack(spacing: 8) {
                    if let rain = hour.precipitation, rain > 0 {
                        Text(formatter.precipitation(rain)).font(.reading(.caption)).foregroundStyle(palette.soft).lineLimit(1).fixedSize()
                    }
                    RainHatch(chance: chance).frame(width: 30, height: 20)
                    value(formatter.percent(chance), isStrong: chance >= 40)
                }
            }
        case .wind:
            if let speed = hour.windSpeed {
                HStack(spacing: 10) {
                    if let direction = hour.windDirection { WindBarbView(speed: speed, direction: direction, size: 24) }
                    value(formatter.windValue(speed), isStrong: speed >= 40)
                }
            }
        case .humidity:
            if let humidity = hour.humidity {
                HStack(spacing: 8) {
                    Rectangle().fill(palette.rain).frame(width: 46 * CGFloat(humidity / 100), height: 1.5)
                        .frame(width: 46, alignment: .trailing)
                    value(formatter.percent(humidity), isStrong: false)
                }
            }
        }
    }

    private func value(_ text: String, isStrong: Bool) -> some View {
        Text(text)
            .font(.system(.footnote, weight: isStrong ? .semibold : .regular))
            .monospacedDigit()
            .foregroundStyle(isStrong ? palette.ink : palette.soft)
            .frame(width: 42, alignment: .trailing)
    }
}

/// Même gravure que sur les tracés : plus il y a de traits, plus la pluie est probable.
struct RainHatch: View {
    @Environment(\.palette) private var palette
    let chance: Double

    var body: some View {
        Canvas { context, size in
            guard chance >= 10 else { return }
            let count = 1 + Int(chance / 15)
            var path = Path()
            for i in 0..<count {
                let x = size.width - 2 - CGFloat(i) * 4
                path.move(to: CGPoint(x: x + 1.5, y: 2)); path.addLine(to: CGPoint(x: x - 1.5, y: 2 + (size.height - 4) * CGFloat(chance / 100)))
            }
            context.stroke(path, with: .color(palette.rain), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}
