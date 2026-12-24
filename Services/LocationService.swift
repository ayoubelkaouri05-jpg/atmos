import CoreLocation
import Foundation

/// Position ponctuelle, uniquement pendant l'utilisation de l'app. Aucun suivi continu.
@MainActor
final class LocationService: NSObject {
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var authorizationWaiters: [CheckedContinuation<CLAuthorizationStatus, Never>] = []
    private var locationWaiters: [CheckedContinuation<CLLocation, Error>] = []
    private var timeout: Task<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        // Un kilomètre suffit pour la météo, et ménage la batterie comme la vie privée.
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    var status: CLAuthorizationStatus { manager.authorizationStatus }

    var isAuthorized: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }

    /// Affiche la demande d'iOS si elle n'a jamais été présentée.
    func requestAuthorization() async -> CLAuthorizationStatus {
        guard status == .notDetermined else { return status }
        return await withCheckedContinuation { continuation in
            authorizationWaiters.append(continuation)
            if authorizationWaiters.count == 1 { manager.requestWhenInUseAuthorization() }
        }
    }

    func currentPlace() async throws -> Place {
        guard isAuthorized else { throw AtmosError.locationDenied }
        let location = try await currentLocation()
        let coordinate = Coordinate(latitude: location.coordinate.latitude,
                                    longitude: location.coordinate.longitude).privacyRounded
        let placemark = try? await geocoder.reverseGeocodeLocation(
            location, preferredLocale: Locale(identifier: "fr_FR")).first
        let name = placemark?.locality ?? placemark?.subAdministrativeArea ?? placemark?.name ?? "Ma position"
        return Place(name: name, region: placemark?.administrativeArea, country: placemark?.country,
                     coordinate: coordinate, source: .device)
    }

    private func currentLocation() async throws -> CLLocation {
        if let last = manager.location, Date().timeIntervalSince(last.timestamp) < 10 * 60,
           last.horizontalAccuracy >= 0, last.horizontalAccuracy < 10_000 {
            return last
        }
        return try await withCheckedThrowingContinuation { continuation in
            locationWaiters.append(continuation)
            guard locationWaiters.count == 1 else { return }
            manager.requestLocation()
            timeout = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard !Task.isCancelled else { return }
                self?.finish(.failure(AtmosError.locationUnavailable))
            }
        }
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        timeout?.cancel()
        timeout = nil
        let waiters = locationWaiters
        locationWaiters = []
        waiters.forEach { $0.resume(with: result) }
    }

    private func authorizationChanged() {
        guard status != .notDetermined else { return }
        let waiters = authorizationWaiters
        authorizationWaiters = []
        waiters.forEach { $0.resume(returning: status) }
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in self.finish(.success(location)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let denied = (error as? CLError)?.code == .denied
        Task { @MainActor in
            self.finish(.failure(denied ? AtmosError.locationDenied : AtmosError.locationUnavailable))
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.authorizationChanged() }
    }
}
