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
        if coordinator.isDark != isDark {
            coordinator.isDark = isDark
            map.overrideUserInterfaceStyle = isDark ? .dark : .light
            map.tintColor = UIColor(red: 0xB7 / 255, green: 0x7F / 255, blue: 0x60 / 255, alpha: 1)
            coordinator.tint(map)
        }
        map.showsUserLocation = showsUser

        if let center, coordinator.lastRecenter != recenter || coordinator.lastCenter != center {
            let animated = coordinator.lastCenter != nil
            coordinator.lastRecenter = recenter
            coordinator.lastCenter = center
            let point = CLLocationCoordinate2D(latitude: center.latitude, longitude: center.longitude)
            map.setRegion(MKCoordinateRegion(center: point, latitudinalMeters: 420_000, longitudinalMeters: 420_000),
                          animated: animated)
            coordinator.placeMarker(on: map, at: showsUser ? nil : point)
            coordinator.drawRange(on: map, around: point)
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
        var isDark: Bool?
        private var wash: MKPolygon?
        private var rings: [MKCircle] = []
        private var ringLabels: [RangeLabel] = []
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

        /// Lavis uniforme sous la pluie : la carte s'efface, seules les précipitations gardent leur couleur.
        func tint(_ map: MKMapView) {
            if let wash { map.removeOverlay(wash) }
            let corners = [(84.9, -179.9), (84.9, 0), (84.9, 179.9), (-84.9, 179.9), (-84.9, 0), (-84.9, -179.9)]
                .map { CLLocationCoordinate2D(latitude: $0.0, longitude: $0.1) }
            let polygon = MKPolygon(coordinates: corners, count: corners.count)
            wash = polygon
            map.insertOverlay(polygon, at: 0, level: .aboveRoads)
        }

        /// Cercles de distance réels, comme sur un écran de radar météorologique.
        func drawRange(on map: MKMapView, around point: CLLocationCoordinate2D) {
            map.removeOverlays(rings)
            map.removeAnnotations(ringLabels)
            rings = [50, 100, 200].map { MKCircle(center: point, radius: CLLocationDistance($0) * 1000) }
            ringLabels = [100, 200].map { kilometers in
                let label = RangeLabel()
                label.coordinate = CLLocationCoordinate2D(latitude: point.latitude + Double(kilometers) / 111.2, longitude: point.longitude)
                label.kilometers = kilometers
                return label
            }
            map.addOverlays(rings, level: .aboveLabels)
            map.addAnnotations(ringLabels)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let label = annotation as? RangeLabel {
                let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
                let text = UILabel()
                text.text = "\(label.kilometers) km"
                text.font = .systemFont(ofSize: 10, weight: .medium)
                text.textColor = (isDark == false ? UIColor.black : UIColor.white).withAlphaComponent(0.85)
                text.sizeToFit()
                text.center = CGPoint(x: 0, y: -8)
                view.addSubview(text)
                view.isAccessibilityElement = false
                view.isUserInteractionEnabled = false
                return view
            }
            guard annotation is MKPointAnnotation else { return nil }
            let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
            let copper = UIColor(red: 0xB7 / 255, green: 0x7F / 255, blue: 0x60 / 255, alpha: 1)
            let ring = UIView(frame: CGRect(x: -8, y: -8, width: 16, height: 16))
            ring.layer.cornerRadius = 8
            ring.layer.borderWidth = 1.5
            ring.layer.borderColor = copper.cgColor
            let dot = UIView(frame: CGRect(x: 4.5, y: 4.5, width: 7, height: 7))
            dot.layer.cornerRadius = 3.5
            dot.backgroundColor = copper
            ring.addSubview(dot)
            view.addSubview(ring)
            return view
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
            if let polygon = overlay as? MKPolygon {
                let renderer = MKPolygonRenderer(polygon: polygon)
                renderer.fillColor = isDark == false
                    ? UIColor(red: 0xD5 / 255, green: 0xD0 / 255, blue: 0xC5 / 255, alpha: 0.62)
                    : UIColor(red: 0x16 / 255, green: 0x22 / 255, blue: 0x2D / 255, alpha: 0.66)
                return renderer
            }
            if let circle = overlay as? MKCircle {
                let renderer = MKCircleRenderer(circle: circle)
                renderer.strokeColor = (isDark == false ? UIColor.black : UIColor.white).withAlphaComponent(0.42)
                renderer.lineWidth = 0.8
                return renderer
            }
            guard let tiles = overlay as? MKTileOverlay else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKTileOverlayRenderer(tileOverlay: tiles)
            renderer.alpha = 0.86
            return renderer
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            viewport.update(mapView.visibleMapRect)
        }
    }
}

/// Étiquette posée sur un cercle de distance.
final class RangeLabel: MKPointAnnotation {
    var kilometers = 0
}
