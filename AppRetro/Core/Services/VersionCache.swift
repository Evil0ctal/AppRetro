import Foundation

/// On-disk cache of a bundle's iTunes lookup + version history so opening an app
/// doesn't re-fetch every time. Default TTL 24h; pull-to-refresh forces a re-fetch.
/// Stored in /var/tmp (the app keeps a "/" file exception), so it survives app
/// restarts regardless of container state.
struct CachedVersions: Codable {
    let itunes: ITunesApp
    let country: String?
    let versions: [AppVersion]
    let fetchedAt: Date

    func isFresh(ttl: TimeInterval) -> Bool {
        Date().timeIntervalSince(fetchedAt) < ttl
    }
}

final class VersionCache: @unchecked Sendable {
    static let shared = VersionCache()
    static let ttl: TimeInterval = 24 * 60 * 60

    private let path = "/var/tmp/appretro_version_cache.json"
    private let queue = DispatchQueue(label: "org.evil0ctal.appretro.versioncache")
    private var map: [String: CachedVersions]

    private init() {
        if let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
           let decoded = try? JSONDecoder().decode([String: CachedVersions].self, from: data) {
            map = decoded
        } else {
            map = [:]
        }
    }

    func get(_ bundleId: String) -> CachedVersions? {
        queue.sync { map[bundleId] }
    }

    func set(_ bundleId: String, _ entry: CachedVersions) {
        queue.sync {
            map[bundleId] = entry
            persistLocked()
        }
    }

    func remove(_ bundleId: String) {
        queue.sync {
            map.removeValue(forKey: bundleId)
            persistLocked()
        }
    }

    func clearAll() {
        queue.sync {
            map = [:]
            persistLocked()
        }
    }

    var all: [String: CachedVersions] {
        queue.sync { map }
    }

    private func persistLocked() {
        if let data = try? JSONEncoder().encode(map) {
            try? data.write(to: URL(fileURLWithPath: path))
        }
    }
}
