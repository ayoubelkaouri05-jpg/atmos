import Foundation
import Observation

/// Charge la liste des images et pilote la lecture.
@MainActor
@Observable
final class RadarPlayer {
    enum Phase: Equatable {
        case loading, ready, empty
        case failed(AtmosError)
    }

    private(set) var phase: Phase = .loading
    private(set) var frames: [RadarFrame] = []
    private(set) var host: String?
    /// Vrai quand la liste vient du cache, faute de réseau.
    private(set) var isStale = false
    private(set) var isPlaying = false
    private(set) var isBuffering = false
    var position = 0

    @ObservationIgnored let service: RadarService
    @ObservationIgnored let viewport = RadarViewport()
    @ObservationIgnored private var playback: Task<Void, Never>?

    init(service: RadarService) { self.service = service }

    var frame: RadarFrame? { frames.indices.contains(position) ? frames[position] : nil }

    func load(force: Bool = false) async {
        if frames.isEmpty { phase = .loading }
        do {
            let (index, stale) = try await service.loadIndex(force: force)
            let wasLatest = frames.isEmpty || position == frames.count - 1
            let shown = frame
            frames = index.frames
            host = index.host
            isStale = stale
            if wasLatest {
                position = max(0, frames.count - 1)
            } else {
                position = shown.flatMap { frames.firstIndex(of: $0) } ?? max(0, frames.count - 1)
            }
            phase = frames.isEmpty ? .empty : .ready
        } catch {
            if frames.isEmpty { phase = .failed(AtmosError.wrap(error)) } else { isStale = true }
        }
    }

    func select(_ index: Int) {
        pause()
        position = min(max(index, 0), max(frames.count - 1, 0))
    }

    func toggle() { isPlaying ? pause() : play() }

    func pause() {
        playback?.cancel()
        playback = nil
        isPlaying = false
        isBuffering = false
    }

    private func play() {
        guard frames.count > 1, let host else { return }
        isPlaying = true
        playback = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.frames.count > 1 else { return }
                let next = (self.position + 1) % self.frames.count
                let tiles = self.viewport.tiles()
                // On n'avance que lorsque l'image suivante est prête : pas de carte vide pendant la lecture.
                self.isBuffering = await !self.isReady(host, self.frames[next], tiles)
                if self.isBuffering {
                    await self.service.preload(host: host, frame: self.frames[next], tiles: tiles)
                }
                guard !Task.isCancelled else { return }
                self.isBuffering = false
                self.position = next
                let isLast = next == self.frames.count - 1
                try? await Task.sleep(nanoseconds: isLast ? 1_600_000_000 : 520_000_000)
            }
        }
    }

    private func isReady(_ host: String, _ frame: RadarFrame, _ tiles: Set<RadarTile>) async -> Bool {
        for tile in tiles where await !service.isCached(host: host, frame: frame, tile: tile) { return false }
        return true
    }
}
