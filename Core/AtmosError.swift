import Foundation

enum AtmosError: Error, Equatable, LocalizedError, Sendable {
    case offline
    case timeout
    case rateLimited
    case dailyQuota
    case server(Int)
    case api(String)
    case invalidResponse
    case locationDenied
    case locationUnavailable
    case storageUnavailable

    var errorDescription: String? {
        switch self {
        case .offline: return "Pas de connexion Internet."
        case .timeout: return "Le service météo met trop de temps à répondre."
        case .rateLimited: return "Trop de demandes en peu de temps. Réessayez dans une minute."
        case .dailyQuota: return "Le quota gratuit d’Open-Meteo est épuisé pour aujourd’hui sur ce réseau."
        case .server(let code): return "Le service météo est indisponible (erreur \(code))."
        case .api(let reason): return "Open-Meteo a refusé la demande : \(reason)"
        case .invalidResponse: return "La réponse du service météo est illisible."
        case .locationDenied: return "ATMOS n’a pas accès à votre position."
        case .locationUnavailable: return "Votre position est introuvable pour le moment."
        case .storageUnavailable: return "L’espace partagé avec les widgets est inaccessible."
        }
    }

    /// Vaut-il la peine de réessayer une fois ?
    var isTransient: Bool {
        switch self {
        case .timeout: return true
        case .server(let code): return code >= 500
        default: return false
        }
    }

    static func wrap(_ error: Error) -> AtmosError {
        if let error = error as? AtmosError { return error }
        if error is DecodingError { return .invalidResponse }
        if let error = error as? URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
                 .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .internationalRoamingOff:
                return .offline
            case .timedOut: return .timeout
            default: return .invalidResponse
            }
        }
        return .invalidResponse
    }
}
