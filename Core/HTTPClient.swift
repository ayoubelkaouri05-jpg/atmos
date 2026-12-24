import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

protocol HTTPClient: Sendable {
    func get(_ url: URL) async throws -> (data: Data, status: Int)
}

struct URLSessionHTTPClient: HTTPClient {
    private let session: URLSession

    init(timeout: TimeInterval = 12) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout * 2
        configuration.httpAdditionalHeaders = ["User-Agent": "ATMOS/1.0 (iOS; usage personnel)"]
        session = URLSession(configuration: configuration)
    }

    func get(_ url: URL) async throws -> (data: Data, status: Int) {
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse else { throw AtmosError.invalidResponse }
        return (data, http.statusCode)
    }
}
