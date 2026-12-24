import Foundation

/// Point d'entrée unique des données météo : cache d'abord, réseau seulement si nécessaire.
actor WeatherRepository {
    /// En dessous de cet âge, un instantané du même lieu est réutilisé sans appel réseau.
    static let freshness: TimeInterval = 10 * 60

    private let service: WeatherService
    private let cache: WeatherCache
    private var inFlight: (place: Place, task: Task<WeatherSnapshot, Error>)?

    init(service: WeatherService = WeatherService(), cache: WeatherCache = WeatherCache()) {
        self.service = service
        self.cache = cache
    }

    nonisolated func cached() -> WeatherSnapshot? { cache.snapshot() }

    /// Renvoie des prévisions à jour. Les demandes simultanées pour un même lieu partagent un seul appel.
    func weather(for place: Place, maxAge: TimeInterval = freshness, now: Date = Date()) async throws -> WeatherSnapshot {
        if let snapshot = cache.snapshot(), Self.covers(snapshot, place), snapshot.age(at: now) < maxAge {
            return snapshot
        }
        if let inFlight, inFlight.place == place { return try await inFlight.task.value }

        let task = Task { [service] in try await service.forecast(for: place, now: now) }
        inFlight = (place, task)
        defer { if inFlight?.place == place { inFlight = nil } }
        let snapshot = try await task.value
        // Un cache inaccessible ne doit pas priver l'utilisateur de ses prévisions.
        try? cache.save(snapshot)
        return snapshot
    }

    static func covers(_ snapshot: WeatherSnapshot, _ place: Place) -> Bool {
        snapshot.place.name == place.name && snapshot.place.coordinate.distance(to: place.coordinate) < 3
    }
}
