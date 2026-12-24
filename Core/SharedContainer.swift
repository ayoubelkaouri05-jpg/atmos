import Foundation

/// Trouve le dossier commun à l'app et aux widgets.
///
/// Les outils d'installation sans Mac (AltStore, SideStore, Sideloadly) re-signent l'app et renomment
/// souvent l'App Group en y ajoutant l'identifiant d'équipe. L'identifiant codé en dur ne suffit donc
/// pas : on lit d'abord celui réellement accordé à cette copie de l'app.
enum SharedContainer {
    static let declaredGroup = "group.app.atmos.weather"

    static let groupURL: URL? = candidateGroups().lazy.compactMap {
        FileManager.default.atmosContainerURL(group: $0)
    }.first

    /// `true` quand l'app et les widgets partagent bien leurs données.
    static var isShared: Bool { groupURL != nil }

    /// Dossier de travail. Sans App Group, l'app reste utilisable avec son dossier privé.
    static let directory: URL = {
        let base = groupURL
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let url = base.appendingPathComponent("ATMOS", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func candidateGroups(bundle: Bundle = .main) -> [String] {
        var groups = bundle.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        if let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: url) {
            groups += provisionedGroups(in: data)
        }
        // Le groupe d'ATMOS passe avant d'éventuels autres groupes du même profil.
        groups.sort { $0.contains("atmos") && !$1.contains("atmos") }
        return groups + [declaredGroup]
    }

    /// Extrait les App Groups du plist contenu dans un profil d'approvisionnement signé.
    static func provisionedGroups(in data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }
}

private extension FileManager {
    func atmosContainerURL(group: String) -> URL? {
        #if os(iOS)
        return containerURL(forSecurityApplicationGroupIdentifier: group)
        #else
        return nil
        #endif
    }
}
