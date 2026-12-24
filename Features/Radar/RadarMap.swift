import MapKit
import SwiftUI

/// Tuiles visibles en ce moment, relevées sur les demandes de MapKit et partagées avec le lecteur.
final class RadarViewport: @unchecked Sendable {
    private let lock = NSLock()
    private var requested: [Int: Set<RadarTile>] = [:]
    private var lastZoom = 0
    private var visible = MKMapRect.world

    func note(_ tile: RadarTile) {
        lock.lock(); defer { lock.unlock() }
        requested[tile.z, default: []].insert(tile)
        lastZoom = tile.z
    }

    func update(_ rect: MKMapRect) {
        lock.lock(); defer { lock.unlock() }
        visible = rect
    }

    /// Au plus 9 tuiles, pour rester sous la limite de RainViewer avec 13 images.
    func tiles() -> Set<RadarTile> {
        lock.lock(); defer { lock.unlock() }
        let candidates = (requested[lastZoom] ?? []).filter { tile in
            let side = MKMapSize.world.width / Double(1 << tile.z)
            return visible.intersects(MKMapRect(x: Double(tile.x) * side, y: Double(tile.y) * side, width: side, height: side))
        }
        return Set(candidates.prefix(9))
    }
}

struct RadarMap: UIViewRepresentable {
    let center: Coordinate?
    let showsUser: Bool
    let host: String?
    let radarFrame: RadarFrame?
    let service: RadarService
    let viewport: RadarViewport
    /// Change de valeur pour demander un recentrage.
    let recenter: Int
    let isDark: Bool

    func makeCoordinator() -> Coordinator { Coordinator(viewport: viewport) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        let configuration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        configuration.pointOfInterestFilter = .excludingAll
        configuration.showsTraffic = false
        map.preferredConfiguration = configuration
        map.isPitchEnabled = false
        map.isRotateEnabled = false
        map.showsCompass = false
        // En dessous de 60 km, les images radar (environ 1 à 2 km par pixel) n'apprennent plus rien.
        map.cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 60_000,
                                                        maxCenterCoordinateDistance: 6_000_000)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        map.overrideUserInterfaceStyle = isDark ? .dark : .light
        map.showsUserLocation = showsUser

        if let center, coordinator.lastRecenter != recenter || coordinator.lastCenter != center {
            let animated = coordinator.lastCenter != nil
            coordinator.lastRecenter = recenter
            coordinator.lastCenter = center
            let point = CLLocationCoordinate2D(latitude: center.latitude, longitude: center.longitude)
            map.setRegion(MKCoordinateRegion(center: point, latitudinalMeters: 420_000, longitudinalMeters: 420_000),
                          animated: animated)
            coordinator.placeMarker(on: map, at: showsUser ? nil : point)
        }
        coordinator.show(radarFrame, host: host, on: map, service: service)
    }

    static func dismantleUIView(_ map: MKMapView, coordinator: Coordinator) {
        map.removeOverlays(map.overlays)
        map.delegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate {
        var lastRecenter = -1
        var lastCenter: Coordinate?
        private let viewport: RadarViewport
        private var current: RadarTileOverlay?
        private var marker: MKPointAnnotation?

        init(viewport: RadarViewport) { self.viewport = viewport }

        func placeMarker(on map: MKMapView, at point: CLLocationCoordinate2D?) {
            if let marker { map.removeAnnotation(marker) }
            marker = nil
            guard let point else { return }
            let annotation = MKPointAnnotation()
            annotation.coordinate = point
            map.addAnnotation(annotation)
            marker = annotation
        }

        /// La nouvelle image est posée avant le retrait de l'ancienne, pour éviter un clignotement.
        func show(_ frame: RadarFrame?, host: String?, on map: MKMapView, service: RadarService) {
            guard current?.radarFrame != frame else { return }
            let old = current
            if let frame, let host {
                let viewport = viewport
                let overlay = RadarTileOverlay(host: host, frame: frame, service: service) { viewport.note($0) }
                current = overlay
                map.addOverlay(overlay, level: .aboveRoads)
            } else {
                current = nil
            }
            guard let old else { return }
            Task { @MainActor [weak map] in
                try? await Task.sleep(nanoseconds: 260_000_000)
                map?.removeOverlay(old)
            }
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let tiles = overlay as? MKTileOverlay else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKTileOverlayRenderer(tileOverlay: tiles)
            renderer.alpha = 0.78
            return renderer
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            viewport.update(mapView.visibleMapRect)
        }
    }
}
