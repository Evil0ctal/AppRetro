import Foundation
import os.log

/// Queries the version-history service for the historical
/// `external_identifier` list of an app, returning entries newest-first.
protocol VersionHistoryServicing: Sendable {
    func fetchHistory(trackId: Int64) async throws -> [AppVersion]
}

final class VersionHistoryService: VersionHistoryServicing {
    private let log = Logger(subsystem: "org.evil0ctal.appretro", category: "History")
    private let session: URLSession
    private let decoder = JSONDecoder()
    private let baseURL: URL

    init(session: URLSession = .shared,
         baseURL: URL = URL(string: "https://apis.bilin.eu.org/history")!) {
        self.session = session
        self.baseURL = baseURL
    }

    func fetchHistory(trackId: Int64) async throws -> [AppVersion] {
        let url = baseURL.appendingPathComponent("\(trackId)")
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue("AppRetro/2.0 (iOS)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.fetchData(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AppRetroError.versionHistoryFailed(underlying: nil)
        }

        do {
            let parsed = try decoder.decode(VersionHistoryResponse.self, from: data)
            // Newest first
            let sorted = parsed.data.sorted { lhs, rhs in
                lhs.externalIdentifier > rhs.externalIdentifier
            }
            log.info("Found \(sorted.count, privacy: .public) history versions for \(trackId, privacy: .public)")
            return sorted
        } catch {
            // Upstream sometimes returns a bare array
            if let bare = try? decoder.decode([AppVersion].self, from: data) {
                return bare.sorted { $0.externalIdentifier > $1.externalIdentifier }
            }
            throw AppRetroError.versionHistoryFailed(underlying: error)
        }
    }
}
