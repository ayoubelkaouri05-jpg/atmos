import Foundation

/// Recherche de villes par le service de géocodage d'Open-Meteo.
struct GeocodingService: Sendable {
    let client: HTTPClient

    init(client: HTTPClient = URLSessionHTTPClient()) { self.client = client }

    private struct Response: Decodable {
        struct Result: Decodable {
            let name: String
            let latitude: Double
            let longitude: Double
            let country: String?
            let admin1: String?
        }
        /// Absent quand rien ne correspond.
        let results: [Result]?
    }

    func search(_ text: String) async throws -> [Place] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2 else { return [] }
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        components.queryItems = [
            .init(name: "name", value: query),
            .init(name: "count", value: "12"),
            .init(name: "language", value: "fr"),
            .init(name: "format", value: "json"),
        ]
        do {
            let (data, status) = try await client.get(components.url!)
            try WeatherService.validate(data, status)
            let results = try JSONDecoder().decode(Response.self, from: data).results ?? []
            return results.map {
                Place(name: $0.name, region: $0.admin1, country: $0.country,
                      coordinate: Coordinate(latitude: $0.latitude, longitude: $0.longitude), source: .manual)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw AtmosError.wrap(error)
        }
    }
}
