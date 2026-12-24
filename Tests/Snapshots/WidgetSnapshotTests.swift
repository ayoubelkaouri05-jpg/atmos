import SwiftUI
import XCTest
@testable import ATMOS

/// Rend chaque format de widget en PNG pour un contrôle visuel. Données d'aperçu, réservées aux tests.
@MainActor
final class WidgetSnapshotTests: XCTestCase {
    private func entry(_ code: Int, day: Bool = true, temperature: Double = 7, rainFrom: Int? = 3,
                       light: Bool = false, city: String = "Paris") -> AtmosEntry {
        var settings = AtmosSettings()
        settings.widgets.theme = light ? .light : .dark
        let snapshot = PreviewData.snapshot(code: code, isDay: day, temperature: temperature, rainFrom: rainFrom, city: city)
        return AtmosEntry(date: PreviewData.date, snapshot: snapshot, settings: settings, chart: PreviewData.chart, chartDate: PreviewData.date)
    }

    private func save(_ view: some View, _ name: String) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        let data = try XCTUnwrap(renderer.uiImage?.pngData(), "rendu impossible : \(name)")
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let folder = ProcessInfo.processInfo.environment["ATMOS_SNAPSHOTS"] {
            try data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
        }
    }

    private func home(_ entry: AtmosEntry, _ format: HomeWidgetFormat, _ size: CGSize, _ name: String) throws {
        let view = HomeWidgetView(entry: entry, format: format)
        try save(WidgetTheme(settings: entry.settings, scene: view.scene) {
            view.frame(width: size.width, height: size.height)
                .background { WidgetSky(entry: entry, scene: view.scene) }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }, name)
    }

    func testHomeScreenWidgets() throws {
        let small = CGSize(width: 158, height: 158), medium = CGSize(width: 338, height: 158), large = CGSize(width: 338, height: 354)
        let cases: [(String, AtmosEntry)] = [
            ("couvert", entry(3)),
            ("nuit-claire", entry(0, day: false, temperature: -12, rainFrom: nil)),
            ("pluie", entry(61, rainFrom: 0)),
            ("orage", entry(95, temperature: 24)),
            ("neige-clair", entry(71, temperature: -1, light: true)),
            ("eclaircies-clair", entry(2, light: true, city: "Saint-Germain-en-Laye")),
            ("sans-donnees", AtmosEntry(date: PreviewData.date, snapshot: nil, settings: AtmosSettings())),
        ]
        for (name, entry) in cases {
            try home(entry, .small, small, "petit-\(name)")
            try home(entry, .medium, medium, "moyen-\(name)")
            try home(entry, .large, large, "grand-\(name)")
        }
    }

    func testLockScreenWidgets() throws {
        let entry = entry(3)
        func lock(_ view: some View, _ width: CGFloat, _ height: CGFloat) -> some View {
            view.frame(width: width, height: height).padding(8)
                .background(Color(hex: AtmosPalette.deepInk)).environment(\.colorScheme, .dark).foregroundStyle(.white)
        }
        try save(lock(CircularWeather(entry: entry), 72, 72), "verrouille-rond")
        try save(lock(RectangularWeather(entry: entry), 160, 72), "verrouille-rectangle")
        try save(lock(InlineWeather(entry: entry), 230, 26), "verrouille-ligne")
    }
}

/// Appels réels aux services. Activés uniquement par la compilation cloud.
final class LiveServiceTests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ATMOS_LIVE"] == "1")
    }

    func testOpenMeteo() async throws {
        do {
            let snapshot = try await WeatherService().forecast(for: Fixtures.place)
            XCTAssertEqual(snapshot.timeZoneIdentifier, "Europe/Paris")
            XCTAssertGreaterThanOrEqual(snapshot.days(from: Date(), count: 7).count, 7)
            XCTAssertGreaterThanOrEqual(snapshot.hours(from: Date(), count: 48).count, 48)
            XCTAssertNotNil(snapshot.conditions(at: Date()))
            XCTAssertGreaterThanOrEqual(snapshot.quarterHours.count, 8)
        } catch let error as AtmosError where [.dailyQuota, .rateLimited, .timeout, .offline].contains(error) {
            throw XCTSkip("Quota Open-Meteo atteint sur l'adresse IP partagée du serveur.")
        }
    }

    func testPressureMap() async throws {
        do {
            let service = PressureService(cache: WeatherCache(directory: temporaryDirectory()))
            let field = try await service.field(around: Fixtures.place.coordinate)
            XCTAssertTrue(field.isValid)
            XCTAssertFalse(IsobarTracer.chart(for: field).isobars.isEmpty)
        } catch let error as AtmosError where [.dailyQuota, .rateLimited, .timeout, .offline].contains(error) {
            throw XCTSkip("Quota Open-Meteo atteint sur l'adresse IP partagée du serveur.")
        }
    }

    func testRainViewer() async throws {
        do {
            let service = RadarService(directory: temporaryDirectory())
            let index = try await service.loadIndex().index
            let frame = try XCTUnwrap(index.frames.last)
            let data = try await service.tile(host: index.host, frame: frame, tile: RadarTile(z: 5, x: 16, y: 11))
            XCTAssertNotNil(UIImage(data: data))
        } catch let error as AtmosError where error == .timeout || error == .offline || error == .rateLimited {
            throw XCTSkip("RainViewer injoignable depuis le serveur de compilation.")
        }
    }
}
