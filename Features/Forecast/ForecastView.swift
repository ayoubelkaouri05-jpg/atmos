import SwiftUI

struct ForecastView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var metric: HourlyMetric = .temperature
    @State private var openDay: Date?

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()
            if let snapshot = model.snapshot {
                TimelineView(.everyMinute) { timeline in
                    content(snapshot, date: timeline.date)
                }
            } else if case .failed(let error) = model.phase {
                FailureView(error: error)
            } else {
                HomeSkeleton()
            }
        }
    }

    private func content(_ snapshot: WeatherSnapshot, date: Date) -> some View {
        let f = model.formatter
        let hours = snapshot.hours(from: date, count: 48)
        let days = snapshot.days(from: date, count: 7)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Prévisions").font(.largeTitle.weight(.medium)).accessibilityAddTraits(.isHeader)
                    Text(snapshot.place.name).font(.title3).foregroundStyle(palette.soft)
                    FreshnessLine(snapshot: snapshot, date: date).padding(.top, 2)
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)

                Picker("Donnée affichée", selection: $metric) {
                    ForEach(HourlyMetric.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 24)
                .padding(.top, 24)

                HourlyChart(hours: hours, metric: metric, formatter: f, date: date)
                    .padding(.top, 18)

                Text("7 jours")
                    .font(.title2.weight(.medium))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 24)
                    .padding(.top, 36)
                    .padding(.bottom, 6)

                let low = days.map(\.minimum).min() ?? 0
                let high = days.map(\.maximum).max() ?? 1
                ForEach(days) { day in
                    DayRow(day: day, date: date, weekLow: low, weekHigh: high, formatter: f, isOpen: openDay == day.date) {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            openDay = openDay == day.date ? nil : day.date
                        }
                    }
                    .padding(.horizontal, 24)
                    if day.id != days.last?.id { Hairline().padding(.horizontal, 24) }
                }

                Attribution(text: "Prévisions Open-Meteo", url: "https://open-meteo.com/")
                    .padding(24)
            }
        }
        .refreshable { await model.refresh(force: true) }
    }
}

enum HourlyMetric: String, CaseIterable, Identifiable {
    case temperature, rain, wind, humidity
    var id: String { rawValue }

    var label: String {
        switch self {
        case .temperature: return "Temp."
        case .rain: return "Pluie"
        case .wind: return "Vent"
        case .humidity: return "Humidité"
        }
    }

    func value(_ hour: HourForecast) -> Double? {
        switch self {
        case .temperature: return hour.temperature
        case .rain: return hour.precipitationProbability
        case .wind: return hour.windSpeed
        case .humidity: return hour.humidity
        }
    }

    func text(_ value: Double, _ f: AtmosFormatter) -> String {
        switch self {
        case .temperature: return f.temperature(value)
        case .rain, .humidity: return f.percent(value)
        case .wind: return f.windValue(value)
        }
    }
}

/// 48 heures défilables. La pluie se lit en barres (probabilité), le reste en courbe.
private struct HourlyChart: View {
    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .footnote) private var step: CGFloat = 58
    let hours: [HourForecast]
    let metric: HourlyMetric
    let formatter: AtmosFormatter
    let date: Date

    private let plotHeight: CGFloat = 116

    var body: some View {
        // Une série continue est nécessaire : on s'arrête à la première valeur manquante.
        let series = Array(hours.prefix { metric.value($0) != nil })
        let values = series.compactMap { metric.value($0) }
        if series.count < 2 {
            Text("Donnée indisponible pour ce lieu.")
                .foregroundStyle(palette.soft)
                .frame(maxWidth: .infinity, minHeight: 200)
        } else {
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    plot(series: series, values: values)
                    HStack(spacing: 0) {
                        ForEach(Array(series.enumerated()), id: \.element.id) { index, hour in
                            column(index, hour)
                        }
                    }
                }
                .padding(.horizontal, 6)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func plot(series: [HourForecast], values: [Double]) -> some View {
        let width = step * CGFloat(series.count)
        let area = CGRect(x: step / 2, y: 34, width: width - step, height: plotHeight - 48)
        let points = metric == .rain ? barTops(values, area: area) : CurveMath.points(values, in: area)
        return ZStack(alignment: .topLeading) {
            if metric == .rain {
                Path { path in
                    for point in points {
                        path.move(to: CGPoint(x: point.x, y: area.maxY))
                        path.addLine(to: point)
                    }
                }
                .stroke(palette.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            } else {
                CurveMath.path(points)
                    .stroke(palette.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                if let first = points.first {
                    Circle().fill(palette.ink).frame(width: 7, height: 7).position(first)
                }
            }
            ForEach(points.indices, id: \.self) { index in
                Text(metric.text(values[index], formatter))
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
                    .fixedSize()
                    .position(x: points[index].x, y: points[index].y - 18)
            }
        }
        .frame(width: width, height: plotHeight)
        .accessibilityHidden(true)
    }

    private func barTops(_ values: [Double], area: CGRect) -> [CGPoint] {
        values.enumerated().map { index, value in
            CGPoint(x: area.minX + CGFloat(index) * step, y: area.maxY - max(1, area.height * CGFloat(value) / 100))
        }
    }

    private func column(_ index: Int, _ hour: HourForecast) -> some View {
        VStack(spacing: 8) {
            Image(systemName: metric == .wind ? "arrow.up" : hour.code.symbol(isDay: hour.isDay))
                .font(metric == .wind ? .footnote : .body)
                // La flèche montre où va le vent ; l'API donne d'où il vient.
                .rotationEffect(.degrees(metric == .wind ? (hour.windDirection ?? 0) + 180 : 0))
                .frame(height: 22)
            Text(detail(hour))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(palette.accent)
                .frame(minHeight: 16)
            Text(label(index, hour))
                .font(.footnote)
                .foregroundStyle(palette.soft)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(width: step)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(index, hour))
    }

    private func detail(_ hour: HourForecast) -> String {
        switch metric {
        case .temperature: return hour.precipitationProbability.map { $0 >= 20 ? formatter.percent($0) : "" } ?? ""
        case .rain: return hour.precipitation.map { $0 > 0 ? formatter.precipitation($0) : "" } ?? ""
        case .wind: return hour.windDirection.map { AtmosFormatter.compass($0) } ?? ""
        case .humidity: return ""
        }
    }

    private func label(_ index: Int, _ hour: HourForecast) -> String {
        if index == 0 { return "Mnt" }
        let text = formatter.hour(hour.date)
        // Minuit : on nomme le nouveau jour.
        return text.hasPrefix("0") ? formatter.weekday(hour.date, relativeTo: date, short: true) : text
    }

    private func spoken(_ index: Int, _ hour: HourForecast) -> String {
        var parts = [index == 0 ? "Maintenant" : formatter.hour(hour.date),
                     formatter.temperature(hour.temperature), hour.code.label(isDay: hour.isDay)]
        if let chance = hour.precipitationProbability { parts.append("pluie \(formatter.percent(chance))") }
        if let rain = hour.precipitation, rain > 0 { parts.append(formatter.precipitation(rain)) }
        if let wind = hour.windSpeed { parts.append("vent \(formatter.wind(wind))") }
        if let humidity = hour.humidity { parts.append("humidité \(formatter.percent(humidity))") }
        return parts.joined(separator: ", ")
    }
}

private struct DayRow: View {
    @Environment(\.palette) private var palette
    let day: DayForecast
    let date: Date
    let weekLow: Double
    let weekHigh: Double
    let formatter: AtmosFormatter
    let isOpen: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 12) {
                    Text(formatter.weekday(day.date, relativeTo: date))
                        .font(.body.weight(.medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(1)
                    HStack(spacing: 6) {
                        Image(systemName: day.code.symbol(isDay: true)).frame(width: 26)
                        Text(chance).font(.footnote.weight(.medium)).foregroundStyle(palette.accent)
                            .frame(width: 42, alignment: .leading)
                    }
                    HStack(spacing: 8) {
                        Text(formatter.temperature(day.minimum)).foregroundStyle(palette.soft)
                            .frame(minWidth: 32, alignment: .trailing)
                        TemperatureRangeBar(low: day.minimum, high: day.maximum, weekLow: weekLow, weekHigh: weekHigh)
                            .frame(width: 62)
                        Text(formatter.temperature(day.maximum)).fontWeight(.medium)
                            .frame(minWidth: 32, alignment: .trailing)
                    }
                    .monospacedDigit()
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(spoken)
            .accessibilityHint(isOpen ? "Masquer le détail" : "Afficher le détail")

            if isOpen {
                VStack(alignment: .leading, spacing: 10) {
                    Text(day.code.label(isDay: true)).font(.body.weight(.medium))
                    ForEach(details) { item in
                        HStack {
                            Text(item.title).foregroundStyle(palette.soft)
                            Spacer()
                            Text(item.value).monospacedDigit()
                        }
                        .font(.subheadline)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.bottom, 18)
                .transition(.opacity)
            }
        }
    }

    private var chance: String {
        guard let value = day.precipitationProbability, value >= 10 else { return "" }
        return formatter.percent(value)
    }

    private struct Detail: Identifiable {
        let title: String
        let value: String
        var id: String { title }
    }

    private var details: [Detail] {
        var rows: [Detail] = []
        func add(_ title: String, _ value: String) { rows.append(Detail(title: title, value: value)) }
        if let rain = day.precipitationSum { add("Précipitations", formatter.precipitation(rain)) }
        if let wind = day.windSpeedMax { add("Vent max.", formatter.wind(wind)) }
        if let gusts = day.windGustsMax { add("Rafales max.", formatter.wind(gusts)) }
        if let humidity = day.humidityMean { add("Humidité moyenne", formatter.percent(humidity)) }
        if let uv = day.uvIndexMax { add("Indice UV max.", AtmosFormatter.integer(uv)) }
        if let sunrise = day.sunrise, let sunset = day.sunset {
            add("Soleil", "\(formatter.time(sunrise)) – \(formatter.time(sunset))")
        }
        return rows
    }

    private var spoken: String {
        var text = "\(formatter.weekday(day.date, relativeTo: date)), \(day.code.label(isDay: true)), de \(formatter.temperature(day.minimum)) à \(formatter.temperature(day.maximum))"
        if let value = day.precipitationProbability { text += ", pluie \(formatter.percent(value))" }
        return text
    }
}
