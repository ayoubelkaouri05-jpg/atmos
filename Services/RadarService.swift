import Foundation

/// Métadonnées et tuiles RainViewer, avec cache mémoire et disque.
actor RadarService {
    static let indexURL = URL(string: "https://api.rainviewer.com/public/weather-maps.json")!
    private static let indexLifetime: TimeInterval = 5 * 60
    private static let tileLifetime: TimeInterval = 3 * 3600
    /// Tuile vide renvoyée quand le radar ne couvre pas une zone.
    static let emptyTile = Data()

    private let client: HTTPClient
    private let throttle: RequestThrottle
    private let directory: URL
    private var index: (value: RadarIndex, loadedAt: Date)?
    private var memory: [String: Data] = [:]
    private var memoryOrder: [String] = []
    private var inFlight: [String: Task<Data, Error>] = [:]

    init(client: HTTPClient = URLSessionHTTPClient(),
         throttle: RequestThrottle = RequestThrottle(limit: 85),
         directory: URL? = nil) {
        self.client = client
        self.throttle = throttle
        let base = directory
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.directory = base.appendingPathComponent("radar", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    // MARK: Métadonnées

    /// Hors connexion, renvoie le dernier index connu : ses images sont datées à l'écran.
    func loadIndex(force: Bool = false, now: Date = Date()) async throws -> (index: RadarIndex, isStale: Bool) {
        if !force, let index, now.timeIntervalSince(index.loadedAt) < Self.indexLifetime {
            return (index.value, false)
        }
        do {
            let (data, status) = try await client.get(Self.indexURL)
            try WeatherService.validate(data, status)
            let value = try JSONDecoder().decode(RadarIndex.self, from: data)
            index = (value, now)
            try? data.write(to: indexFile, options: .atomic)
            purge(now: now)
            return (value, false)
        } catch {
            if let data = try? Data(contentsOf: indexFile),
               let value = try? JSONDecoder().decode(RadarIndex.self, from: data),
               let last = value.frames.last, now.timeIntervalSince(last.date) < Self.tileLifetime {
                return (value, true)
            }
            throw AtmosError.wrap(error)
        }
    }

    // MARK: Tuiles

    func tile(host: String, frame: RadarFrame, tile: RadarTile) async throws -> Data {
        guard let url = RadarIndex.url(host: host, frame: frame, tile: tile) else { return Self.emptyTile }
        let key = Self.key(for: url)
        if let data = memory[key] { return data }
        let file = directory.appendingPathComponent(key)
        if let data = try? Data(contentsOf: file) {
            remember(data, key)
            return data
        }
        if let task = inFlight[key] { return try await task.value }

        let task = Task { [client, throttle] () throws -> Data in
            try await throttle.acquire()
            let (data, status) = try await client.get(url)
            if status == 404 { return Self.emptyTile }
            try WeatherService.validate(data, status)
            return data
        }
        inFlight[key] = task
        defer { inFlight[key] = nil }
        do {
            let data = try await task.value
            remember(data, key)
            try? data.write(to: file, options: .atomic)
            return data
        } catch {
            throw AtmosError.wrap(error)
        }
    }

    func isCached(host: String, frame: RadarFrame, tile: RadarTile) -> Bool {
        guard let url = RadarIndex.url(host: host, frame: frame, tile: tile) else { return true }
        let key = Self.key(for: url)
        return memory[key] != nil || FileManager.default.fileExists(atPath: directory.appendingPathComponent(key).path)
    }

    /// Précharge des tuiles pour une image. Les échecs isolés n'arrêtent pas la lecture.
    func preload(host: String, frame: RadarFrame, tiles: Set<RadarTile>) async {
        await withTaskGroup(of: Void.self) { group in
            for item in tiles {
                group.addTask { _ = try? await self.tile(host: host, frame: frame, tile: item) }
            }
        }
    }

    // MARK: Cache

    private var indexFile: URL { directory.appendingPathComponent("index.json") }

    static func key(for url: URL) -> String {
        url.path.map { $0.isLetter || $0.isNumber ? String($0) : "_" }.joined() + ".png"
    }

    private func remember(_ data: Data, _ key: String) {
        guard memory[key] == nil else { return }
        memory[key] = data
        memoryOrder.append(key)
        if memoryOrder.count > 220 {
            memory[memoryOrder.removeFirst()] = nil
        }
    }

    private func purge(now: Date) {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys))) ?? []
        for file in files where file.pathExtension == "png" {
            let modified = (try? file.resourceValues(forKeys: keys))?.contentModificationDate ?? .distantPast
            if now.timeIntervalSince(modified) > Self.tileLifetime {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }
}
