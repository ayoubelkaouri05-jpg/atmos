import XCTest
#if canImport(AtmosCore)
@testable import AtmosCore
#else
@testable import ATMOS
#endif

final class DecodingTests: XCTestCase {
    func testDecodesOpenMeteoResponse() throws {
        let s = try Fixtures.snapshot()
        XCTAssertEqual(s.timeZoneIdentifier, "Europe/Paris")
        XCTAssertEqual(s.current.temperature, 6.6)
        XCTAssertEqual(s.current.code.label(isDay: true), "Couvert")
        XCTAssertEqual(s.hourly.count, 192)
        XCTAssertEqual(s.daily.count, 8)
        XCTAssertEqual(s.daily[0].humidityMean, 80)
        XCTAssertNil(s.hourly[191].uvIndex, "une valeur nulle ne doit pas faire échouer le décodage")
    }

    func testRainIsAttachedToTheHourWhereItFalls() throws {
        // Open-Meteo étiquette 17 h la pluie tombée entre 16 h et 17 h.
        let s = try Fixtures.snapshot(Fixtures.json(hourlyRain: { $0 == 17 ? 1.4 : 0 }))
        XCTAssertEqual(s.hourly[16].precipitation, 1.4)
        XCTAssertEqual(s.hourly[17].precipitation, 0)
        XCTAssertNil(s.hourly[191].precipitation)
    }

    func testRequestURL() {
        let url = WeatherService.url(for: Coordinate(latitude: 48.856612, longitude: 2.352222)).absoluteString
        XCTAssertTrue(url.contains("latitude=48.86&longitude=2.35"), "la position envoyée doit être arrondie : \(url)")
        XCTAssertTrue(url.contains("timeformat=unixtime"))
        XCTAssertFalse(url.contains("apikey"))
    }

    func testMissingCurrentIsAnError() {
        XCTAssertThrowsError(try JSONDecoder().decode(OpenMeteoResponse.self, from: Data("{}".utf8)))
    }
}

final class SnapshotTests: XCTestCase {
    func testHoursStartAtCurrentSlot() throws {
        let s = try Fixtures.snapshot()
        let hours = s.hours(from: Fixtures.now(), count: 4)
        XCTAssertEqual(hours.map { s.calendar.component(.hour, from: $0.date) }, [14, 15, 16, 17])
    }

    func testDaysStartToday() throws {
        let s = try Fixtures.snapshot()
        XCTAssertEqual(s.days(from: Fixtures.now(hour: 38), count: 3).first?.maximum, 9)
        XCTAssertEqual(s.days(from: Fixtures.now(hour: 23, minute: 59), count: 7).count, 7)
    }

    func testConditionsInterpolateThenExpire() throws {
        let s = try Fixtures.snapshot(Fixtures.json(hourlyTemperature: { Double($0) }))
        XCTAssertEqual(s.conditions(at: Fixtures.now())?.temperature, 6.6)
        XCTAssertEqual(s.conditions(at: Fixtures.now(hour: 18, minute: 30))?.temperature ?? 0, 18.5, accuracy: 0.001)
        XCTAssertNil(s.conditions(at: Fixtures.now(hour: 24 * 9)))
    }
}

final class FormatterTests: XCTestCase {
    let f = AtmosFormatter(timeZone: TimeZone(identifier: "Europe/Paris")!)

    func testTemperatures() {
        XCTAssertEqual(f.temperature(-0.4), "0°")
        XCTAssertEqual(f.temperature(-3.6), "−4°")
        var us = f; us.units.temperature = .fahrenheit
        XCTAssertEqual(us.temperature(0), "32°")
    }

    func testDatesUseTheTimeZoneOfThePlace() {
        XCTAssertEqual(f.hour(Fixtures.now()), "14\u{202F}h")
        XCTAssertEqual(f.time(Fixtures.now(hour: 9, minute: 5)), "09:05")
        let midnight = Date(timeIntervalSince1970: Fixtures.midnight)
        XCTAssertEqual(f.weekday(midnight, relativeTo: Fixtures.now()), "Aujourd’hui")
        XCTAssertEqual(f.weekday(midnight.addingTimeInterval(86400), relativeTo: Fixtures.now(), short: true), "Ven.")
    }

    func testOtherUnits() {
        XCTAssertEqual(f.precipitation(2.35), "2,4\u{202F}mm")
        XCTAssertEqual(f.precipitation(0), "0\u{202F}mm")
        XCTAssertEqual(AtmosFormatter.compass(230), "SO")
        XCTAssertEqual(AtmosFormatter.compass(359), "N")
        XCTAssertEqual(AtmosFormatter.age(12 * 60), "il y a 12\u{202F}min")
    }
}

final class SummaryTests: XCTestCase {
    let f = AtmosFormatter(timeZone: TimeZone(identifier: "Europe/Paris")!)

    func testDry() throws {
        let s = try Fixtures.snapshot()
        XCTAssertEqual(SummaryComposer.summary(for: s, at: Fixtures.now(), formatter: f),
                       "Pas de pluie prévue sur les 12 prochaines heures.")
    }

    func testRainLater() throws {
        let s = try Fixtures.snapshot(Fixtures.json(hourlyRain: { $0 >= 18 ? 0.8 : 0 },
                                                    hourlyProbability: { $0 >= 18 ? 70 : 5 }))
        XCTAssertEqual(SummaryComposer.summary(for: s, at: Fixtures.now(), formatter: f),
                       "Pluie vers 17\u{202F}h (70\u{202F}%).")
    }

    func testRainEndsAndGusts() throws {
        let s = try Fixtures.snapshot(Fixtures.json(currentCode: 61, currentRain: 0.3,
                                                    hourlyRain: { $0 <= 17 ? 0.8 : 0 },
                                                    hourlyProbability: { $0 <= 17 ? 80 : 10 },
                                                    gusts: { $0 == 16 ? 64 : 20 }))
        XCTAssertEqual(SummaryComposer.summary(for: s, at: Fixtures.now(), formatter: f),
                       "Pluie jusque vers 17\u{202F}h. Rafales jusqu’à 64\u{202F}km/h.")
    }
}

final class AlertTests: XCTestCase {
    let f = AtmosFormatter(timeZone: TimeZone(identifier: "Europe/Paris")!)

    private func rainy(probability: Double = 80, place: Place = Fixtures.place,
                       quarters: [Double] = [0, 0, 0, 0.4, 0.6, 0.5, 0, 0, 0, 0, 0, 0]) throws -> WeatherSnapshot {
        try Fixtures.snapshot(Fixtures.json(hourlyProbability: { _ in probability }, quarters: quarters), place: place)
    }

    func testImminentRain() throws {
        let alert = AlertEngine.imminentRain(in: try rainy(), at: Fixtures.now(), formatter: f)
        XCTAssertEqual(alert?.title, "Pluie vers 14:45")
    }

    func testNoRainAlertWithoutConfirmation() throws {
        XCTAssertNil(AlertEngine.imminentRain(in: try rainy(probability: 40), at: Fixtures.now(), formatter: f))
        XCTAssertNil(AlertEngine.imminentRain(in: try rainy(quarters: [0, 0, 0, 0.4, 0, 0, 0, 0, 0, 0, 0, 0]),
                                              at: Fixtures.now(), formatter: f), "trace isolée")
        XCTAssertNil(AlertEngine.imminentRain(in: try rainy(), at: Fixtures.now(minute: 55), formatter: f), "données trop vieilles")
    }

    func testNoRainAlertWhereQuarterHoursAreInterpolated() throws {
        let dakar = Place(name: "Dakar", region: nil, country: "Sénégal",
                          coordinate: Coordinate(latitude: 14.7, longitude: -17.4), source: .manual)
        XCTAssertNil(AlertEngine.imminentRain(in: try rainy(place: dakar), at: Fixtures.now(), formatter: f))
    }

    func testSignificantChange() throws {
        let old = try Fixtures.snapshot(at: Fixtures.now(hour: 11))
        let same = try Fixtures.snapshot()
        XCTAssertNil(AlertEngine.significantChange(from: old, to: same, at: Fixtures.now(), formatter: f))
        let colder = try Fixtures.snapshot(Fixtures.json(hourlyTemperature: { -3 + 3 * sin(Double($0 - 8) / 24 * 2 * .pi) }))
        XCTAssertEqual(AlertEngine.significantChange(from: old, to: colder, at: Fixtures.now(), formatter: f)?.title,
                       "Plus froid que prévu")
        let storm = try Fixtures.snapshot(Fixtures.json(hourlyProbability: { _ in 70 }, hourlyCode: { $0 == 18 ? 95 : 3 }))
        XCTAssertEqual(AlertEngine.significantChange(from: old, to: storm, at: Fixtures.now(), formatter: f)?.kind, .severe)
    }

    func testDuplicates() throws {
        let alert = try XCTUnwrap(AlertEngine.imminentRain(in: try rainy(), at: Fixtures.now(), formatter: f))
        var ledger = AlertLedger()
        XCTAssertFalse(ledger.isDuplicate(alert, at: Fixtures.now()))
        ledger.record(alert, at: Fixtures.now())
        XCTAssertTrue(ledger.isDuplicate(alert, at: Fixtures.now(hour: 15)))
        let later = WeatherAlert(kind: .rain, title: "", body: "", eventDate: Fixtures.now(hour: 21))
        XCTAssertFalse(ledger.isDuplicate(later, at: Fixtures.now(hour: 20)))
    }

    func testQuietHours() {
        let paris = TimeZone(identifier: "Europe/Paris")!
        XCTAssertTrue(AlertEngine.isQuietHour(Fixtures.now(hour: 23), in: paris))
        XCTAssertTrue(AlertEngine.isQuietHour(Fixtures.now(hour: 6), in: paris))
        XCTAssertFalse(AlertEngine.isQuietHour(Fixtures.now(hour: 7), in: paris))
    }
}

final class StorageTests: XCTestCase {
    func testRoundTrip() throws {
        let cache = WeatherCache(directory: temporaryDirectory())
        XCTAssertNil(cache.snapshot())
        let s = try Fixtures.snapshot()
        try cache.save(s)
        XCTAssertEqual(cache.snapshot(), s)
        var settings = AtmosSettings()
        settings.theme = .light
        settings.manualPlace = Fixtures.place
        try cache.save(settings)
        XCTAssertEqual(cache.settings(), settings)
    }

    func testCorruptedFileIsIgnored() throws {
        let directory = temporaryDirectory()
        try Data("{\"schema\":".utf8).write(to: directory.appendingPathComponent("weather.json"))
        XCTAssertNil(WeatherCache(directory: directory).snapshot())
    }

    func testUnknownSettingsFallBack() throws {
        let data = Data(#"{"theme":"sepia","widgets":{"theme":"dark","selfRefresh":false}}"#.utf8)
        let settings = try JSONDecoder().decode(AtmosSettings.self, from: data)
        XCTAssertEqual(settings.theme, .dark)
        XCTAssertEqual(settings.widgets.selfRefresh, false)
        XCTAssertEqual(settings.widgetForcesDark, true)
    }

    func testAppGroupIsReadFromProvisioningProfile() {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>Entitlements</key><dict>\
        <key>com.apple.security.application-groups</key><array><string>group.app.atmos.weather.ABC123</string></array>\
        </dict></dict></plist>
        """
        let data = Data([0x30, 0x82, 0x01]) + Data(plist.utf8) + Data([0, 1, 2])
        XCTAssertEqual(SharedContainer.provisionedGroups(in: data), ["group.app.atmos.weather.ABC123"])
        XCTAssertEqual(SharedContainer.provisionedGroups(in: Data("rien".utf8)), [])
    }
}

final class RepositoryTests: XCTestCase {
    func testFreshCacheAvoidsNetwork() async throws {
        let client = StubClient { _ in (Fixtures.json(), 200) }
        let repository = WeatherRepository(service: WeatherService(client: client),
                                           cache: WeatherCache(directory: temporaryDirectory()))
        _ = try await repository.weather(for: Fixtures.place, now: Fixtures.now())
        _ = try await repository.weather(for: Fixtures.place, now: Fixtures.now(minute: 25))
        var calls = await client.log.urls.count
        XCTAssertEqual(calls, 1)
        _ = try await repository.weather(for: Fixtures.place, now: Fixtures.now(minute: 40))
        calls = await client.log.urls.count
        XCTAssertEqual(calls, 2)
    }

    func testOfflineKeepsCache() async throws {
        let cache = WeatherCache(directory: temporaryDirectory())
        try cache.save(try Fixtures.snapshot())
        let client = StubClient { _ in throw URLError(.notConnectedToInternet) }
        let repository = WeatherRepository(service: WeatherService(client: client), cache: cache)
        do {
            _ = try await repository.weather(for: Fixtures.place, now: Fixtures.now(hour: 20))
            XCTFail("une erreur était attendue")
        } catch {
            XCTAssertEqual(error as? AtmosError, .offline)
        }
        XCTAssertNotNil(repository.cached())
    }

    func testAPIErrorIsReported() async {
        let client = StubClient { _ in (Data(#"{"error":true,"reason":"Latitude invalide"}"#.utf8), 400) }
        do {
            _ = try await WeatherService(client: client).forecast(for: Fixtures.place)
            XCTFail("une erreur était attendue")
        } catch {
            XCTAssertEqual(error as? AtmosError, .api("Latitude invalide"))
        }
    }

    func testDailyQuotaIsExplained() async {
        // Réponse réelle d'Open-Meteo quand le quota gratuit est épuisé.
        let body = #"{"reason":"Daily API request limit exceeded. Please try again tomorrow.","error":true}"#
        let client = StubClient { _ in (Data(body.utf8), 429) }
        do {
            _ = try await WeatherService(client: client).forecast(for: Fixtures.place)
            XCTFail("une erreur était attendue")
        } catch {
            XCTAssertEqual(error as? AtmosError, .dailyQuota)
        }
    }

    func testGeocodingWithoutResult() async throws {
        let client = StubClient { _ in (Data(#"{"generationtime_ms":0.4}"#.utf8), 200) }
        let places = try await GeocodingService(client: client).search("zzzz")
        XCTAssertTrue(places.isEmpty)
    }
}

final class RadarTests: XCTestCase {
    static let index = Data(#"{"version":"2.0","generated":1798115100,"host":"https://tilecache.rainviewer.com","radar":{"past":[{"time":1798114800,"path":"/v2/radar/b2c4"},{"time":1798114200,"path":"/v2/radar/a1f0"}],"nowcast":[]},"satellite":{"infrared":[]}}"#.utf8)

    func testIndexAndURL() throws {
        let index = try JSONDecoder().decode(RadarIndex.self, from: Self.index)
        XCTAssertEqual(index.frames.map(\.path), ["/v2/radar/a1f0", "/v2/radar/b2c4"])
        let url = RadarIndex.url(host: index.host, frame: index.frames[0], tile: RadarTile(z: 6, x: 32, y: 22))
        XCTAssertEqual(url?.absoluteString, "https://tilecache.rainviewer.com/v2/radar/a1f0/512/6/32/22/2/1_1.png")
        XCTAssertNil(RadarIndex.url(host: "https://exemple.com", frame: index.frames[0], tile: RadarTile(z: 1, x: 0, y: 0)))
    }

    func testOverzoomUsesTheParentTile() {
        let source = RadarTile(z: 9, x: 259, y: 176).source
        XCTAssertEqual(source.tile, RadarTile(z: 7, x: 64, y: 44))
        XCTAssertEqual(source.originX, 0.75)
        XCTAssertEqual(source.originY, 0)
        XCTAssertEqual(source.size, 0.25)
    }

    func testTilesAreCachedAndShared() async throws {
        let client = StubClient { _ in (Data([1, 2, 3]), 200) }
        let directory = temporaryDirectory()
        let service = RadarService(client: client, directory: directory)
        let frame = RadarFrame(time: 1, path: "/v2/radar/a1f0")
        let tile = RadarTile(z: 5, x: 16, y: 11)
        async let a = service.tile(host: "https://tilecache.rainviewer.com", frame: frame, tile: tile)
        async let b = service.tile(host: "https://tilecache.rainviewer.com", frame: frame, tile: tile)
        _ = try await (a, b)
        let calls = await client.log.urls.count
        XCTAssertEqual(calls, 1)
        // Un nouveau service relit le disque, sans réseau.
        let offline = RadarService(client: StubClient { _ in throw URLError(.notConnectedToInternet) }, directory: directory)
        let data = try await offline.tile(host: "https://tilecache.rainviewer.com", frame: frame, tile: tile)
        XCTAssertEqual(data, Data([1, 2, 3]))
    }

    func testStaleIndexOffline() async throws {
        let directory = temporaryDirectory()
        let now = Date(timeIntervalSince1970: 1_798_115_200)
        _ = try await RadarService(client: StubClient { _ in (Self.index, 200) }, directory: directory).loadIndex(now: now)
        let offline = RadarService(client: StubClient { _ in throw URLError(.notConnectedToInternet) }, directory: directory)
        let result = try await offline.loadIndex(now: now.addingTimeInterval(1800))
        XCTAssertTrue(result.isStale)
        do {
            _ = try await RadarService(client: StubClient { _ in throw URLError(.notConnectedToInternet) }, directory: directory)
                .loadIndex(now: now.addingTimeInterval(5 * 3600))
            XCTFail("des images de plus de 3 h ne doivent pas être proposées")
        } catch {
            XCTAssertEqual(error as? AtmosError, .offline)
        }
    }

    func testThrottle() async {
        let throttle = RequestThrottle(limit: 2, window: 60)
        let start = Date(timeIntervalSince1970: 0)
        var delay = await throttle.reserve(at: start); XCTAssertEqual(delay, 0)
        delay = await throttle.reserve(at: start.addingTimeInterval(10)); XCTAssertEqual(delay, 0)
        delay = await throttle.reserve(at: start.addingTimeInterval(20)); XCTAssertEqual(delay, 40)
        delay = await throttle.reserve(at: start.addingTimeInterval(61)); XCTAssertEqual(delay, 0)
    }
}

final class PressureTests: XCTestCase {
    /// Anticyclone circulaire centré sur le lieu.
    static func field(_ value: (Double, Double) -> Double = { x, y in 1030 - (x * x + y * y) / 60_000 },
                      at date: Date = Fixtures.now()) -> PressureField {
        let rows = PressureGrid.rows, columns = PressureGrid.columns
        let values = (0..<rows).flatMap { r in
            (0..<columns).map { c -> Double in
                let x = -PressureGrid.halfWidth + 2 * PressureGrid.halfWidth * Double(c) / Double(columns - 1)
                let y = -PressureGrid.halfHeight + 2 * PressureGrid.halfHeight * Double(r) / Double(rows - 1)
                return value(x, y)
            }
        }
        return PressureField(schema: 1, center: Fixtures.place.coordinate, fetchedAt: date, rows: rows, columns: columns, values: values)
    }

    func testIsobarsFollowTheField() {
        let chart = IsobarTracer.chart(for: Self.field())
        XCTAssertEqual(chart.interval, 4)
        // À 1 026 hPa près, la ligne 1 024 est un cercle de rayon sqrt(6 × 60 000) = 600 km.
        let line = chart.isobars.first { $0.level == 1024 && $0.isClosed }
        XCTAssertNotNil(line)
        for p in line?.points ?? [] {
            XCTAssertEqual((p.x * p.x + p.y * p.y).squareRoot(), 600, accuracy: 25)
        }
        XCTAssertEqual(chart.centers.count, 1)
        XCTAssertEqual(chart.centers.first?.isHigh, true)
        XCTAssertEqual(chart.centers.first?.value, 1030)
    }

    func testFlatAndSlopingFields() {
        XCTAssertTrue(IsobarTracer.chart(for: Self.field { _, _ in 1013.4 }).isobars.isEmpty)
        let slope = IsobarTracer.chart(for: Self.field { x, _ in 1000.5 + (x + 950) / 95 })
        XCTAssertEqual(slope.isobars.map(\.level), [1004, 1008, 1012, 1016, 1020])
        XCTAssertTrue(slope.centers.isEmpty)
    }

    func testGridCoversThePlace() {
        let points = PressureGrid.coordinates(around: Fixtures.place.coordinate)
        XCTAssertEqual(points.count, 63)
        XCTAssertGreaterThan(points[0].latitude, points[62].latitude)
        XCTAssertLessThan(points[0].longitude, points[62].longitude)
        XCTAssertEqual(points[31].latitude, Fixtures.place.coordinate.latitude, accuracy: 0.02)
        XCTAssertTrue(PressureGrid.coordinates(around: Coordinate(latitude: 80, longitude: 179)).allSatisfy(\.isValid))
        XCTAssertLessThan(PressureService.url(around: Fixtures.place.coordinate).absoluteString.count, 1500)
    }

    func testServiceCachesForThreeHours() async throws {
        let body = "[" + Array(repeating: #"{"latitude":48,"current":{"time":"2026-12-24T14:00","interval":900,"pressure_msl":1012.5}}"#, count: 63).joined(separator: ",") + "]"
        let client = StubClient { _ in (Data(body.utf8), 200) }
        let service = PressureService(client: client, cache: WeatherCache(directory: temporaryDirectory()))
        _ = try await service.field(around: Fixtures.place.coordinate, now: Fixtures.now())
        _ = try await service.field(around: Fixtures.place.coordinate, now: Fixtures.now(hour: 16))
        var calls = await client.log.urls.count
        XCTAssertEqual(calls, 1)
        _ = try await service.field(around: Fixtures.place.coordinate, now: Fixtures.now(hour: 18))
        calls = await client.log.urls.count
        XCTAssertEqual(calls, 2)
    }

    func testIncompleteGridIsRejected() async {
        let client = StubClient { _ in (Data(#"[{"current":{"pressure_msl":1012.5}}]"#.utf8), 200) }
        let service = PressureService(client: client, cache: WeatherCache(directory: temporaryDirectory()))
        do {
            _ = try await service.field(around: Fixtures.place.coordinate)
            XCTFail("une erreur était attendue")
        } catch { XCTAssertEqual(error as? AtmosError, .invalidResponse) }
    }

    func testInstruments() throws {
        XCTAssertEqual(WindBarb(kilometersPerHour: 120), WindBarb(kilometersPerHour: 65 * 1.852))
        let barb = WindBarb(kilometersPerHour: 65 * 1.852)
        XCTAssertEqual([barb.pennants, barb.feathers, barb.halfFeathers], [1, 1, 1])
        XCTAssertTrue(WindBarb(kilometersPerHour: 3).isCalm)
        XCTAssertEqual(try Fixtures.snapshot().pressureTrend(at: Fixtures.now()), .falling)
        XCTAssertEqual(AtmosFormatter.latitude(48.86), "48,86°\u{202F}N")
        XCTAssertEqual(AtmosFormatter.longitude(-1.5), "1,50°\u{202F}O")
        XCTAssertEqual(AtmosFormatter(timeZone: TimeZone(identifier: "Europe/Paris")!).longDate(Fixtures.now()), "jeudi 24 décembre")
        let noon = Fixtures.now(hour: 12, minute: 0)
        XCTAssertEqual(SunCourse.progress(at: noon, sunrise: Fixtures.now(hour: 9, minute: 0), sunset: Fixtures.now(hour: 17, minute: 0)) ?? 0, 0.375, accuracy: 0.001)
        XCTAssertNil(SunCourse.progress(at: Fixtures.now(hour: 20), sunrise: Fixtures.now(hour: 9), sunset: Fixtures.now(hour: 17)))
    }
}
