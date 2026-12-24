import Foundation

/// Stockage JSON partagé. Écritures atomiques : un widget ne lit jamais un fichier à moitié écrit.
struct WeatherCache: Sendable {
    let directory: URL

    init(directory: URL = SharedContainer.directory) { self.directory = directory }

    private enum File: String {
        case snapshot = "weather.json"
        case settings = "settings.json"
        case ledger = "alerts.json"
        case pressure = "pressure.json"
    }

    func snapshot() -> WeatherSnapshot? {
        guard let snapshot: WeatherSnapshot = read(.snapshot),
              snapshot.schema == WeatherSnapshot.currentSchema else { return nil }
        return snapshot
    }

    func save(_ snapshot: WeatherSnapshot) throws { try write(snapshot, to: .snapshot) }

    func clearSnapshot() {
        try? FileManager.default.removeItem(at: url(.snapshot))
    }

    func settings() -> AtmosSettings { read(.settings) ?? AtmosSettings() }

    func save(_ settings: AtmosSettings) throws { try write(settings, to: .settings) }

    func pressure() -> PressureField? { read(.pressure) }

    func save(_ field: PressureField) throws { try write(field, to: .pressure) }

    func ledger() -> AlertLedger { read(.ledger) ?? AlertLedger() }

    func save(_ ledger: AlertLedger) throws { try write(ledger, to: .ledger) }

    private func url(_ file: File) -> URL { directory.appendingPathComponent(file.rawValue) }

    private func read<T: Decodable>(_ file: File) -> T? {
        guard let data = try? Data(contentsOf: url(file)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(T.self, from: data)
    }

    private func write<T: Encodable>(_ value: T, to file: File) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        do {
            let data = try encoder.encode(value)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            #if os(iOS)
            // Lisible par les widgets de l'écran verrouillé dès le premier déverrouillage.
            try data.write(to: url(file), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try data.write(to: url(file), options: .atomic)
            #endif
        } catch {
            throw AtmosError.storageUnavailable
        }
    }
}
