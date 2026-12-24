import MapKit
import UIKit

/// Couche MapKit alimentée par `RadarService`.
final class RadarTileOverlay: MKTileOverlay {
    let radarFrame: RadarFrame
    private let host: String
    private let service: RadarService
    private let onRequest: @Sendable (RadarTile) -> Void

    init(host: String, frame: RadarFrame, service: RadarService, onRequest: @escaping @Sendable (RadarTile) -> Void) {
        self.host = host
        self.radarFrame = frame
        self.service = service
        self.onRequest = onRequest
        super.init(urlTemplate: nil)
        tileSize = CGSize(width: 512, height: 512)
        minimumZ = 1
        maximumZ = 12
        canReplaceMapContent = false
    }

    override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, Error?) -> Void) {
        let requested = RadarTile(z: path.z, x: path.x, y: path.y)
        let source = requested.source
        onRequest(source.tile)
        let (host, frame, service) = (host, radarFrame, service)
        Task.detached(priority: .userInitiated) {
            do {
                let data = try await service.tile(host: host, frame: frame, tile: source.tile)
                guard !data.isEmpty else { return result(Self.transparent, nil) }
                guard source.size < 1 else { return result(data, nil) }
                result(Self.crop(data, x: source.originX, y: source.originY, size: source.size), nil)
            } catch {
                result(nil, error)
            }
        }
    }

    private static let transparent: Data = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1), format: format).pngData { _ in }
    }()

    /// Agrandit la portion utile d'une tuile de zoom 7 : RainViewer ne sert rien de plus fin.
    private static func crop(_ data: Data, x: Double, y: Double, size: Double) -> Data {
        guard let image = UIImage(data: data)?.cgImage else { return transparent }
        let w = Double(image.width), h = Double(image.height)
        let rect = CGRect(x: x * w, y: y * h, width: size * w, height: size * h)
        guard let part = image.cropping(to: rect) else { return transparent }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let bounds = CGRect(x: 0, y: 0, width: 512, height: 512)
        return UIGraphicsImageRenderer(bounds: bounds, format: format).pngData { context in
            context.cgContext.interpolationQuality = .high
            UIImage(cgImage: part).draw(in: bounds)
        }
    }
}
