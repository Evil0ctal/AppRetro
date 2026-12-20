import Foundation

/// Checks GitHub Releases for a newer AppRetro build. Uses the unauthenticated
/// GitHub API (60 req/hr) — plenty for a manually-triggered button.
enum UpdateCheckResult {
    case upToDate(current: String)
    case updateAvailable(latestTag: String, releaseURL: URL, notes: String?)
}

enum UpdateCheckError: LocalizedError {
    case noResponse
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .noResponse: return "No response from GitHub."
        case .http(let code): return "GitHub returned HTTP \(code)."
        }
    }
}

final class UpdateChecker: @unchecked Sendable {
    static let shared = UpdateChecker()

    // The public repo AppRetro ships from.
    private let owner = "Evil0ctal"
    private let repo = "AppRetro"

    private struct GHRelease: Decodable {
        let tag_name: String
        let html_url: String
        let body: String?
    }

    func checkForUpdate(currentVersion: String) async throws -> UpdateCheckResult {
        let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/releases/latest")!
        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // Generic client name — never leak anything identifying.
        req.setValue("AppRetro", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 15
        req.cachePolicy = .reloadIgnoringLocalCacheData

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw UpdateCheckError.noResponse
        }
        // 404 = no releases published yet → nothing newer to offer.
        if http.statusCode == 404 {
            return .upToDate(current: currentVersion)
        }
        guard http.statusCode == 200 else {
            throw UpdateCheckError.http(http.statusCode)
        }

        let release = try JSONDecoder().decode(GHRelease.self, from: data)
        if Self.isVersion(release.tag_name, newerThan: currentVersion),
           let releaseURL = URL(string: release.html_url) {
            return .updateAvailable(latestTag: release.tag_name,
                                    releaseURL: releaseURL,
                                    notes: release.body)
        }
        return .upToDate(current: currentVersion)
    }

    /// Compares dot-separated integer components, ignoring a leading v/V.
    /// "v2.0.1" > "2.0.0" → true; "2.0" vs "2.0.0" → equal.
    static func isVersion(_ a: String, newerThan b: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            s.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
                .split(separator: ".")
                .map { Int($0.prefix(while: { $0.isNumber })) ?? 0 }
        }
        let pa = parts(a), pb = parts(b)
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
