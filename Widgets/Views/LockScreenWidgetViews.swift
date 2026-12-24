import SwiftUI
import WidgetKit

/// « 7° Couvert · 40 % »
struct InlineWeather: View {
    let entry: AtmosEntry

    var body: some View {
        if let now = entry.now {
            let line = WeatherLine(entry: entry, now: now)
            let chance = line.rainChance(hours: 6) ?? 0
            let text = "\(line.temperature) \(now.code.shortLabel(isDay: now.isDay))"
                + (chance >= 30 ? " · \(entry.formatter.percent(chance))" : "")
            Label(text, systemImage: now.code.symbol(isDay: now.isDay))
        } else {
            Label("Ouvrir ATMOS", systemImage: "cloud")
        }
    }
}

/// Température actuelle située entre le minimum et le maximum du jour.
struct CircularWeather: View {
    let entry: AtmosEntry

    var body: some View {
        if let now = entry.now {
            let line = WeatherLine(entry: entry, now: now)
            if let day = entry.snapshot?.today(at: entry.date), day.maximum > day.minimum {
                let low = min(day.minimum, now.temperature)
                let high = max(day.maximum, now.temperature)
                Gauge(value: now.temperature, in: low...high) {
                    Image(systemName: now.code.symbol(isDay: now.isDay))
                } currentValueLabel: {
                    Text(line.temperature).monospacedDigit()
                } minimumValueLabel: {
                    Text(number(low)).monospacedDigit()
                } maximumValueLabel: {
                    Text(number(high)).monospacedDigit()
                }
                .gaugeStyle(.accessoryCircular)
                .widgetAccentable()
                .accessibilityLabel(line.spoken)
            } else {
                VStack(spacing: 1) {
                    Image(systemName: now.code.symbol(isDay: now.isDay)).font(.caption)
                    Text(line.temperature).font(.title3.weight(.medium))
                }
                .accessibilityLabel(line.spoken)
            }
        } else {
            Image(systemName: "cloud").accessibilityLabel("Ouvrir ATMOS pour charger la météo")
        }
    }

    private func number(_ celsius: Double) -> String {
        AtmosFormatter.integer(entry.settings.units.temperature.convert(celsius))
    }
}

struct RectangularWeather: View {
    let entry: AtmosEntry

    var body: some View {
        if let snapshot = entry.snapshot, let now = entry.now {
            let line = WeatherLine(entry: entry, now: now)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Image(systemName: now.code.symbol(isDay: now.isDay))
                    Text("\(line.temperature) \(now.code.shortLabel(isDay: now.isDay))")
                }
                .font(.headline)
                .widgetAccentable()
                Text(second(line, snapshot))
                    .font(.footnote)
                Text(entry.staleTime.map { "Données de \($0)" } ?? line.rainLine)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(line.spoken)
        } else {
            VStack(alignment: .leading) {
                Text("ATMOS").font(.headline).widgetAccentable()
                Text("Ouvrez l’app pour charger la météo.").font(.footnote)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func second(_ line: WeatherLine, _ snapshot: WeatherSnapshot) -> String {
        var parts: [String] = []
        if let apparent = line.apparent { parts.append(apparent) }
        if let day = snapshot.today(at: entry.date) {
            parts.append("\(entry.formatter.temperature(day.minimum)) / \(entry.formatter.temperature(day.maximum))")
        }
        return parts.joined(separator: " · ")
    }
}
