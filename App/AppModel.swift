import CoreLocation
import Observation
import SwiftUI
import WidgetKit

enum AppTab: String, Hashable, CaseIterable {
    case home, forecast, radar, settings

    var title: String {
        switch self {
        case .home: return "Maintenant"
        case .forecast: return "Prévisions"
        case .radar: return "Radar"
        case .settings: return "Réglages"
        }
    }
}

/// Position de départ des pages, modifiable seulement par les captures automatiques.
enum LaunchOptions {
    static var scrollAnchor: UnitPoint {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "atmosBottom") { return .bottom }
        #endif
        return .top
    }
}

/// État de l'application. Les vues n'appellent jamais le réseau directement.
@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable {
        case loading
        case needsPlace
        case ready
        case failed(AtmosError)
    }

    private(set) var phase: Phase = .loading
    private(set) var snapshot: WeatherSnapshot?
    private(set) var isRefreshing = false
    /// Isobares autour du lieu, vides tant qu'aucune carte récente n'est disponible.
    private(set) var isobars: IsobarChart = .empty
    /// Dernier problème rencontré alors que des données restent affichables.
    private(set) var notice: AtmosError?
    private(set) var locationStatus: CLAuthorizationStatus
    var tab: AppTab = .home

    var settings: AtmosSettings {
        didSet {
            guard settings != oldValue else { return }
            try? cache.save(settings)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    @ObservationIgnored let cache: WeatherCache
    @ObservationIgnored let repository: WeatherRepository
    @ObservationIgnored let location: LocationService
    @ObservationIgnored let notifications: NotificationService
    @ObservationIgnored let radar = RadarService()
    @ObservationIgnored let pressure: PressureService
    @ObservationIgnored let geocoding = GeocodingService()
    @ObservationIgnored private var generation = 0

    init(cache: WeatherCache = WeatherCache()) {
        let location = LocationService()
        self.cache = cache
        self.location = location
        repository = WeatherRepository(cache: cache)
        notifications = NotificationService(cache: cache)
        pressure = PressureService(cache: cache)
        settings = cache.settings()
        locationStatus = location.status
        #if DEBUG
        // Réglages de lancement des captures automatiques.
        if let name = UserDefaults.standard.string(forKey: "atmosTab"), let tab = AppTab(rawValue: name) {
            self.tab = tab
        }
        if let name = UserDefaults.standard.string(forKey: "atmosTheme"), let theme = ThemePreference(rawValue: name) {
            settings.theme = theme
        }
        #endif
    }

    var formatter: AtmosFormatter {
        AtmosFormatter(units: settings.units, timeZone: snapshot?.timeZone ?? .current)
    }

    /// Temps affiché, qui donne leur nuance aux pages.
    var scene: SkyScene? {
        snapshot?.conditions(at: Date()).map { $0.code.scene(isDay: $0.isDay) }
    }

    // MARK: Cycle de vie

    func start() async {
        if let cached = cache.snapshot(), cached.conditions(at: Date()) != nil {
            snapshot = cached
            phase = .ready
            if let field = cache.pressure(), field.isUsable(for: cached.place.coordinate, at: Date()) {
                isobars = IsobarTracer.chart(for: field)
            }
        }
        await refresh()
    }

    /// Actualise les prévisions du lieu choisi ou de la position de l'iPhone.
    func refresh(force: Bool = false) async {
        locationStatus = location.status
        guard settings.manualPlace != nil || location.isAuthorized else {
            // Position refusée ou jamais demandée, sans ville choisie : on l'explique.
            if snapshot?.place.source != .device || snapshot == nil {
                snapshot = nil
                phase = .needsPlace
                return
            }
            notice = .locationDenied
            return
        }
        generation += 1
        let request = generation
        isRefreshing = true
        if snapshot == nil { phase = .loading }
        defer { if request == generation { isRefreshing = false } }

        do {
            let place = try await resolvePlace()
            guard request == generation else { return }
            if let snapshot, !WeatherRepository.covers(snapshot, place), settings.manualPlace != nil {
                self.snapshot = nil
                phase = .loading
            }
            let fresh = try await repository.weather(for: place, maxAge: force ? 60 : WeatherRepository.freshness)
            guard request == generation else { return }
            let changed = fresh != snapshot
            snapshot = fresh
            phase = .ready
            notice = nil
            await loadIsobars(for: fresh.place)
            if changed { WidgetCenter.shared.reloadAllTimelines() }
        } catch is CancellationError {
            return
        } catch {
            guard request == generation else { return }
            let failure = AtmosError.wrap(error)
            if let snapshot, snapshot.conditions(at: Date()) != nil {
                notice = failure
                phase = .ready
            } else {
                snapshot = nil
                phase = .failed(failure)
            }
        }
    }

    /// La carte de pression est un plus : son absence ne bloque jamais la météo.
    private func loadIsobars(for place: Place) async {
        guard let field = try? await pressure.field(around: place.coordinate) else {
            if cache.pressure()?.isUsable(for: place.coordinate, at: Date()) != true { isobars = .empty }
            return
        }
        isobars = await Task.detached(priority: .userInitiated) { IsobarTracer.chart(for: field) }.value
    }

    private func resolvePlace() async throws -> Place {
        if let manual = settings.manualPlace { return manual }
        do {
            return try await location.currentPlace()
        } catch {
            // La position échoue mais on connaît la dernière : mieux vaut rafraîchir celle-ci.
            if let known = snapshot?.place, known.source == .device { return known }
            throw error
        }
    }

    // MARK: Lieu

    /// Appelé par un bouton explicite : c'est le seul moment où iOS demande la permission.
    func useDeviceLocation() async {
        let status = await location.requestAuthorization()
        locationStatus = status
        guard location.isAuthorized else {
            if snapshot == nil { phase = .needsPlace }
            return
        }
        settings.manualPlace = nil
        if snapshot?.place.source != .device { snapshot = nil }
        await refresh(force: true)
    }

    func choose(_ place: Place) async {
        settings.manualPlace = place
        await refresh(force: true)
    }

    // MARK: Notifications

    /// Renvoie `false` si iOS a refusé l'autorisation.
    func setNotifications(rain: Bool? = nil, changes: Bool? = nil) async -> Bool {
        if rain == true || changes == true {
            guard await notifications.requestAuthorization() else { return false }
        }
        if let rain { settings.notifications.rainEnabled = rain }
        if let changes { settings.notifications.changesEnabled = changes }
        BackgroundRefresh.schedule(settings: settings)
        return true
    }

    // MARK: Liens des widgets

    func open(_ url: URL) {
        guard url.scheme == "atmos", let host = url.host, let tab = AppTab(rawValue: host) else { return }
        self.tab = tab
    }
}
