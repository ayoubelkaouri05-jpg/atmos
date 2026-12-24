import SwiftUI

/// Le bulletin : une page de ciel, le lieu posé sur sa carte de pression, puis les instruments.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Binding var isPickingPlace: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                AtmosphereView(state: state, isVisible: model.tab == .home)
                switch model.phase {
                case .ready:
                    if let snapshot = model.snapshot {
                        // Rafraîchit l'heure affichée chaque minute, sans appel réseau.
                        TimelineView(.everyMinute) { timeline in
                            if let now = snapshot.conditions(at: timeline.date) {
                                BulletinPage(snapshot: snapshot, now: now, date: timeline.date,
                                             safeTop: proxy.safeAreaInsets.top, isPickingPlace: $isPickingPlace)
                            } else {
                                FailureView(error: model.notice ?? .offline)
                            }
                        }
                    }
                case .failed(let error): FailureView(error: error)
                case .loading, .needsPlace: LoadingPlate()
                }
            }
        }
        .environment(\.palette, palette.onSky)
        .foregroundStyle(palette.onSky.ink)
    }

    private var state: AtmosphereState {
        model.snapshot.flatMap { AtmosphereState(snapshot: $0, at: Date()) } ?? AtmosphereState()
    }
}

private struct BulletinPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let snapshot: WeatherSnapshot
    let now: CurrentWeather
    let date: Date
    let safeTop: CGFloat
    @Binding var isPickingPlace: Bool
    @State private var scroll: CGFloat = 0

    /// Position du repère cuivre : les isobares sont calées dessus.
    private let mark = CGPoint(x: 31, y: 38)

    var body: some View {
        let f = model.formatter
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                IsobarLayer(chart: model.isobars, anchor: CGPoint(x: mark.x, y: mark.y + safeTop))
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.30), .init(color: .black.opacity(0.25), location: 0.62),
                                                 .init(color: .clear, location: 0.80)], startPoint: .top, endPoint: .bottom))
                    .ignoresSafeArea()
                    // La carte reste solidaire du lieu et s'efface quand on descend vers les instruments.
                    .offset(y: scroll * -0.55)
                    .opacity(chartOpacity)

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        cover(f)
                            .frame(minHeight: proxy.size.height)
                        InstrumentSheet(snapshot: snapshot, now: now, date: date, formatter: f)
                    }
                    .background(LegacyScrollProbe())
                }
                .modifier(ScrollReporter { scroll = max($0, 0) })
                .defaultScrollAnchor(LaunchOptions.scrollAnchor)
                .coordinateSpace(name: "bulletin")
                .scrollIndicators(.hidden)
                .refreshable { await model.refresh(force: true) }
            }
            .statusBarCover(opacity: min(max(Double(scroll) / 140, 0), 1))
        }
    }

    private var chartOpacity: Double {
        let faded = Double(scroll) / 320
        return faded >= 1 ? 0 : 1 - faded
    }

    // MARK: Première page

    private func cover(_ f: AtmosFormatter) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            masthead(f)
            Spacer(minLength: 40)
            TemperatureFigure(text: f.temperature(now.temperature), size: 232, limit: 250)
                .padding(.leading, 14)
                .contentTransition(.opacity)
            report(f)
                .padding(.top, 26)
            hours(f)
                .padding(.top, 22)
        }
    }

    private func masthead(_ f: AtmosFormatter) -> some View {
        HStack(alignment: .top, spacing: 0) {
            StationMark()
                .padding(.leading, mark.x - 6.5)
                .padding(.top, mark.y - 6.5)
            Button { isPickingPlace = true } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Text(snapshot.place.name)
                        .font(.reading(.title))
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .multilineTextAlignment(.leading)
                    Annotation("\(AtmosFormatter.latitude(snapshot.place.coordinate.latitude))   \(AtmosFormatter.longitude(snapshot.place.coordinate.longitude))")
                    FreshnessLine(snapshot: snapshot, date: date)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 12)
            .padding(.top, mark.y - 20)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Changer de ville")
            Spacer(minLength: 0)
        }
    }

    /// Une marge étroite pour les mesures, une colonne large pour la phrase : la page d'une revue.
    private func report(_ f: AtmosFormatter) -> some View {
        let day = snapshot.today(at: date)
        return HStack(alignment: .firstTextBaseline, spacing: 18) {
            VStack(alignment: .leading, spacing: 7) {
                if let apparent = now.apparentTemperature { margin("Ressenti", f.temperature(apparent)) }
                if let day {
                    margin("Min.", f.temperature(day.minimum))
                    margin("Max.", f.temperature(day.maximum))
                }
            }
            .frame(width: 112, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                Text(now.code.label(isDay: now.isDay) + ".")
                    .font(.reading(.title3, weight: .semibold))
                Text(SummaryComposer.summary(for: snapshot, at: date, formatter: f))
                    .font(.reading(.body))
                    .lineSpacing(3)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }

    private func margin(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Annotation(title)
            Spacer(minLength: 2)
            Text(value).font(.reading(.callout))
        }
    }

    private func hours(_ f: AtmosFormatter) -> some View {
        let hours = snapshot.hours(from: date, count: 25)
        let step: CGFloat = 38
        return ScrollView(.horizontal) {
            HourTrace(hours: hours, formatter: f, showsConditions: true)
                .frame(width: step * CGFloat(max(hours.count - 1, 1)) + 48, height: 196)
                .overlay(alignment: .leading) {
                    // Une zone lisible par VoiceOver pour chaque heure.
                    HStack(spacing: 0) {
                        ForEach(hours) { hour in
                            Color.clear
                                .frame(width: step)
                                .accessibilityElement()
                                .accessibilityLabel(HourSpeech.text(hour, f, isNow: hour.id == hours.first?.id))
                        }
                    }
                    .padding(.leading, 5)
                }
        }
        .scrollIndicators(.hidden)
        .padding(.bottom, 8)
    }
}

/// Défilement de la page : mesure native à partir d'iOS 18, sonde géométrique sur iOS 17.
private struct ScrollReporter: ViewModifier {
    let report: (CGFloat) -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, offset in
                report(offset)
            }
        } else {
            content.onPreferenceChange(ScrollKey.self) { report($0) }
        }
    }
}

private struct LegacyScrollProbe: View {
    var body: some View {
        if #available(iOS 18, *) {
            Color.clear
        } else {
            GeometryReader { proxy in
                Color.clear.preference(key: ScrollKey.self, value: -proxy.frame(in: .named("bulletin")).minY)
            }
        }
    }
}

private struct ScrollKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    // `max` : une vue voisine sans valeur ne doit pas remettre la mesure à zéro.
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

enum HourSpeech {
    static func text(_ hour: HourForecast, _ f: AtmosFormatter, isNow: Bool) -> String {
        var parts = [isNow ? "Maintenant" : f.hour(hour.date), f.temperature(hour.temperature), hour.code.label(isDay: hour.isDay)]
        if let chance = hour.precipitationProbability { parts.append("pluie \(f.percent(chance))") }
        if let rain = hour.precipitation, rain > 0 { parts.append(f.precipitation(rain)) }
        if let wind = hour.windSpeed { parts.append("vent \(f.wind(wind))") }
        if let humidity = hour.humidity { parts.append("humidité \(f.percent(humidity))") }
        return parts.joined(separator: ", ")
    }
}

/// Les instruments : chaque mesure a le dessin qui lui convient.
private struct InstrumentSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let snapshot: WeatherSnapshot
    let now: CurrentWeather
    let date: Date
    let formatter: AtmosFormatter

    var body: some View {
        let day = snapshot.today(at: date)
        VStack(alignment: .leading, spacing: 0) {
            tomorrow
            wind.padding(.top, 34)
            pressure.padding(.top, 42)
            sun(day).padding(.top, 42)
            table(day).padding(.top, 34)
            Attribution(text: "Données Open-Meteo", url: "https://open-meteo.com/").padding(.top, 26)
        }
        .padding(.horizontal, 24)
        .padding(.top, 30)
        .padding(.bottom, 30)
        .background { palette.field.opacity(0.88).padding(.bottom, -700) }
    }

    @ViewBuilder private var tomorrow: some View {
        let days = snapshot.days(from: date, count: 2)
        if days.count == 2 {
            Button { model.tab = .forecast } label: {
                Text("Demain, \(days[1].code.label(isDay: true).lowercased()), de \(formatter.temperature(days[1].minimum)) à \(formatter.temperature(days[1].maximum)).")
            }
            .buttonStyle(ReferenceButtonStyle())
            .accessibilityHint("Ouvrir les prévisions")
        }
    }

    @ViewBuilder private var wind: some View {
        if let speed = now.windSpeed {
            HStack(alignment: .center, spacing: 26) {
                if let direction = now.windDirection {
                    WindRose(direction: direction).frame(width: 138, height: 138)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Annotation("Vent")
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(formatter.windValue(speed)).font(.system(size: 50, design: .serif))
                        Text(formatter.units.wind.label).font(.reading(.callout)).foregroundStyle(palette.soft)
                    }
                    if let direction = now.windDirection {
                        Text("De secteur \(AtmosFormatter.compass(direction))").font(.reading(.callout))
                    }
                    if let gusts = now.windGusts {
                        Text("Rafales \(formatter.wind(gusts))").font(.reading(.callout)).foregroundStyle(palette.soft)
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var pressure: some View {
        let values = snapshot.hours(from: date, count: 25).compactMap(\.pressure)
        if let current = now.pressure, values.count > 12 {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(formatter.pressure(current)).font(.reading(.title2))
                    if let trend = snapshot.pressureTrend(at: date) {
                        Text(trend.label).font(.reading(.callout)).italic().foregroundStyle(palette.soft)
                    }
                    Spacer()
                    Annotation("24 h")
                }
                Barograph(values: values).frame(height: 112)
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private func sun(_ day: DayForecast?) -> some View {
        if let sunrise = day?.sunrise, let sunset = day?.sunset {
            VStack(spacing: 6) {
                SunArc(progress: SunCourse.progress(at: date, sunrise: sunrise, sunset: sunset))
                    .frame(height: 92)
                    .padding(.horizontal, 34)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Annotation("Lever")
                        Text(formatter.time(sunrise)).font(.reading(.title3))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Annotation("Coucher")
                        Text(formatter.time(sunset)).font(.reading(.title3))
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// Une donnée absente n'est pas affichée, plutôt que remplacée par un zéro.
    private func table(_ day: DayForecast?) -> some View {
        VStack(spacing: 0) {
            if let humidity = now.humidity { line("Humidité", formatter.percent(humidity)) }
            if let rain = day?.precipitationSum { line("Précipitations du jour", formatter.precipitation(rain)) }
            if let uv = day?.uvIndexMax { line("Indice UV maximal", "\(AtmosFormatter.integer(uv)), \(uvLabel(uv))") }
        }
    }

    private func line(_ title: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(alignment: .firstTextBaseline) {
                Text(title).foregroundStyle(palette.soft)
                Spacer()
                Text(value)
            }
            .font(.reading(.body))
            .frame(minHeight: 48)
        }
        .accessibilityElement(children: .combine)
    }

    private func uvLabel(_ value: Double) -> String {
        switch value.rounded() {
        case ..<3: return "faible"
        case ..<6: return "modéré"
        case ..<8: return "élevé"
        case ..<11: return "très élevé"
        default: return "extrême"
        }
    }
}
