import Foundation

/// Carte de pression autour du lieu, par Open-Meteo.
///
/// Chaque point de la grille compte comme un appel (63 par carte). Le résultat est donc gardé trois heures :
/// environ 500 appels par jour au maximum, pour une limite gratuite de 10 000.
struct PressureService: Sendable {
    static let lifetime: TimeInterval = 3 * 3600

    let client: HTTPClient
    let cache: WeatherCache

    init(client: HTTPClient = URLSessionHTTPClient(), cache: WeatherCache = WeatherCache()) {
        self.client = client
        self.cache = cache
    }

    private struct Response: Decodable {
        struct Current: Decodable { let pressure_msl: Double? }
        let current: Current
    }

    static func url(around center: Coordinate) -> URL {
        let points = PressureGrid.coordinates(around: center.privacyRounded)
        var components = URLComponents(string: WeatherService.endpoint)!
        components.queryItems = [
            .init(name: "latitude", value: points.map { String($0.latitude) }.joined(separator: ",")),
            .init(name: "longitude", value: points.map { String($0.longitude) }.joined(separator: ",")),
            .init(name: "current", value: "pressure_msl"),
            .init(name: "forecast_days", value: "1"),
        ]
        return components.url!
    }

    func field(around center: Coordinate, now: Date = Date()) async throws -> PressureField {
        if let cached = cache.pressure(), cached.isUsable(for: center, at: now),
           now.timeIntervalSince(cached.fetchedAt) < Self.lifetime {
            return cached
        }
        do {
            let (data, status) = try await client.get(Self.url(around: center))
            try WeatherService.validate(data, status)
            let values = try JSONDecoder().decode([Response].self, from: data).compactMap(\.current.pressure_msl)
            let field = PressureField(schema: PressureField.currentSchema, center: center.privacyRounded, fetchedAt: now,
                                      rows: PressureGrid.rows, columns: PressureGrid.columns, values: values)
            // Une grille incomplète donnerait de fausses lignes.
            guard field.isValid else { throw AtmosError.invalidResponse }
            try? cache.save(field)
            return field
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw AtmosError.wrap(error)
        }
    }
}
