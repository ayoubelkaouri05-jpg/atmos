import SwiftUI
import WidgetKit

/// « 7° Couvert, pluie 40 % »
struct InlineWeather: View {
    let entry: AtmosEntry

    var body: some View {
        if let now = entry.now {
            let line = WeatherLine(entry: entry, now: now)
            let chance = line.rainChance(hours: 6) ?? 0
            let text = "\(line.temperature) \(line.condition)"
                + (chance >= 30 && !now.code.isPrecipitation ? ", pluie \(entry.formatter.percent(chance))" : "")
            Label(text, systemImage: now.code.symbol(isDay: now.isDay))
        } else {
            Label("Ouvrir ATMOS", systemImage: "cloud")
        }
    }
}

/// Cadran gradué : l'aiguille situe la température entre le minimum et le maximum du jour.
struct CircularWeather: View {
    let entry: AtmosEntry

    var body: some View {
        if let now = entry.now {
            let line = WeatherLine(entry: entry, now: now)
            let day = entry.snapshot?.today(at: entry.date)
            ZStack {
                DialTicks(progress: progress(now, day))
                VStack(spacing: -1) {
                    Text(line.temperature)
                        .font(.system(size: 25, weight: .medium, design: .serif))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.leading, 4)
                    Image(systemName: now.code.symbol(isDay: now.isDay)).font(.system(size: 11, weight: .medium))
                }
                .padding(.horizontal, 9)
            }
            .widgetAccentable()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(line.spoken)
        } else {
            Image(systemName: "cloud").accessibilityLabel("Ouvrir ATMOS pour charger la météo")
        }
    }

    private func progress(_ now: CurrentWeather, _ day: DayForecast?) -> Double? {
        guard let day, day.maximum > day.minimum else { return nil }
        return min(max((now.temperature - day.minimum) / (day.maximum - day.minimum), 0), 1)
    }
}

private struct DialTicks: View {
    let progress: Double?

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2), radius = min(size.width, size.height) / 2 - 2
            func mark(_ t: Double, _ length: CGFloat, _ width: CGFloat, _ opacity: Double) {
                let a = (-135 + 270 * t) * .pi / 180
                var path = Path()
                path.move(to: CGPoint(x: center.x + sin(a) * (radius - length), y: center.y - cos(a) * (radius - length)))
                path.addLine(to: CGPoint(x: center.x + sin(a) * radius, y: center.y - cos(a) * radius))
                context.stroke(path, with: .color(.white.opacity(opacity)), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            for i in 0...30 { mark(Double(i) / 30, i % 15 == 0 ? 5 : 3, 1, 0.55) }
            if let progress { mark(progress, 9, 2.8, 1) }
        }
        .accessibilityHidden(true)
    }
}

struct RectangularWeather: View {
    let entry: AtmosEntry

    var body: some View {
        if let snapshot = entry.snapshot, let now = entry.now {
            let line = WeatherLine(entry: entry, now: now)
            HStack(alignment: .center, spacing: 9) {
                Text(line.temperature)
                    .font(.system(size: 43, weight: .medium, design: .serif))
                    .tracking(-1.5)
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Image(systemName: now.code.symbol(isDay: now.isDay)).font(.system(size: 12, weight: .semibold))
                        Text(line.condition).font(.system(.subheadline, design: .serif, weight: .semibold))
                    }
                    if let day = snapshot.today(at: entry.date) {
                        Text("\(entry.formatter.temperature(day.minimum)) à \(entry.formatter.temperature(day.maximum))")
                            .font(.system(.footnote, design: .serif))
                    }
                    Text(entry.staleTime ?? line.rainLine)
                        .font(.system(.footnote, design: .serif))
                        .foregroundStyle(.secondary)
                }
                .minimumScaleFactor(0.7)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(line.spoken)
        } else {
            VStack(alignment: .leading) {
                Text("Atmos").font(.system(.headline, design: .serif)).widgetAccentable()
                Text("Ouvrez l’app pour charger la météo.").font(.system(.footnote, design: .serif))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
