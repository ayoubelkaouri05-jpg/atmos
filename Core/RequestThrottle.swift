import Foundation

/// Limite le nombre de requêtes sur une fenêtre glissante (RainViewer : 100 par minute et par IP).
actor RequestThrottle {
    private let limit: Int
    private let window: TimeInterval
    private var stamps: [Date] = []

    init(limit: Int, window: TimeInterval = 60) {
        self.limit = limit
        self.window = window
    }

    /// Attend son tour, puis réserve une place.
    func acquire() async throws {
        while true {
            try Task.checkCancellation()
            let delay = reserve(at: Date())
            if delay <= 0 { return }
            try await Task.sleep(nanoseconds: UInt64(min(delay, 5) * 1_000_000_000))
        }
    }

    /// Renvoie 0 si la place est réservée, sinon le délai avant la prochaine place.
    func reserve(at now: Date) -> TimeInterval {
        stamps.removeAll { now.timeIntervalSince($0) >= window }
        guard stamps.count >= limit, let oldest = stamps.first else {
            stamps.append(now)
            return 0
        }
        return max(0.05, window - now.timeIntervalSince(oldest))
    }
}
