import Foundation
import os.log

/// Resolves a bundle ID to its iTunes `trackId` by racing lookup requests
/// against every known storefront country. Returns the first hit.
protocol ITunesLookupServicing: Sendable {
    func lookup(bundleId: String, preferredCountry: String?) async throws -> (app: ITunesApp, country: String)
    func rawLookup(bundleId: String, country: String) async throws -> [String: Any]?
}

final class ITunesLookupService: ITunesLookupServicing {
    private let log = Logger(subsystem: "org.evil0ctal.appretro", category: "ITunesLookup")
    private let session: URLSession
    private let decoder = JSONDecoder()

    /// Storefronts to fan out against. Ordered: the most common ones first,
    /// then the long tail. An app only lives on the storefronts it was
    /// published to, so hitting a single region is not enough.
    static let storefronts: [String] = [
        "us","cn","gb","jp","hk","tw","sg","au","ca","de","fr","es","it","nl","br","mx","in","kr","ru","tr",
        "ae","ag","ai","al","am","ao","ar","at","az","bb","be","bf","bg","bh","bj","bm","bn","bo","bs","bt",
        "bw","by","bz","cg","ch","ci","cl","cm","co","cr","cv","cy","cz","dk","dm","do","dz","ec","ee","eg",
        "fi","fj","fm","gd","gh","gm","gr","gt","gw","gy","hn","hr","hu","id","ie","il","is","jm","jo","ke",
        "kg","kh","kn","kw","ky","kz","la","lb","lc","lk","lr","lt","lu","lv","md","mg","mk","ml","mn","mo",
        "mr","ms","mt","mu","mw","my","na","ne","ng","ni","no","np","nz","om","pa","pe","pg","ph","pk","pl",
        "pt","pw","py","qa","ro","rw","sa","sb","sc","se","si","sk","sl","sn","sr","st","sv","sz","tc","td",
        "th","tj","tm","tn","tt","tz","ua","ug","uy","uz","vc","ve","vg","vn","ye","za","zm","zw",
    ]

    init(session: URLSession = .shared) {
        self.session = session
    }

    func lookup(bundleId: String, preferredCountry: String?) async throws -> (app: ITunesApp, country: String) {
        // Try the preferred country first, then race the rest.
        let ordered: [String] = {
            guard let pref = preferredCountry?.lowercased(),
                  Self.storefronts.contains(pref) else { return Self.storefronts }
            var list = Self.storefronts
            list.removeAll { $0 == pref }
            return [pref] + list
        }()

        // First pass: single request for preferred country for speed.
        if let pref = ordered.first, let first = try? await fetch(bundleId: bundleId, country: pref) {
            return (first, pref)
        }

        // Fan out the rest in batches of 20 for back-pressure.
        let batchSize = 20
        for batchStart in stride(from: 1, to: ordered.count, by: batchSize) {
            let batchEnd = min(batchStart + batchSize, ordered.count)
            let batch = Array(ordered[batchStart..<batchEnd])

            let hit = try await withTaskGroup(
                of: (ITunesApp, String)?.self,
                returning: (ITunesApp, String)?.self
            ) { group in
                for country in batch {
                    group.addTask { [weak self] in
                        guard let self else { return nil }
                        guard let app = try? await self.fetch(bundleId: bundleId, country: country)
                        else { return nil }
                        return (app, country)
                    }
                }
                for await result in group {
                    if let pair = result {
                        group.cancelAll()
                        return pair
                    }
                }
                return nil
            }
            if let hit { return hit }
        }
        throw AppRetroError.appNotFoundInAnyStorefront(bundleId: bundleId)
    }

    func rawLookup(bundleId: String, country: String) async throws -> [String: Any]? {
        let data = try await rawLookupData(bundleId: bundleId, country: country)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = obj["results"] as? [[String: Any]],
              let first = results.first
        else { return nil }
        return first
    }

    // MARK: - Private

    private func fetch(bundleId: String, country: String) async throws -> ITunesApp {
        let data = try await rawLookupData(bundleId: bundleId, country: country)
        let resp = try decoder.decode(ITunesLookupResponse.self, from: data)
        guard let app = resp.results.first else {
            throw AppRetroError.appNotFoundInAnyStorefront(bundleId: bundleId)
        }
        return app
    }

    private func rawLookupData(bundleId: String, country: String) async throws -> Data {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        components.queryItems = [
            .init(name: "bundleId", value: bundleId),
            .init(name: "limit", value: "1"),
            .init(name: "media", value: "software"),
            .init(name: "country", value: country),
        ]
        guard let url = components.url else {
            throw AppRetroError.lookupFailed(underlying: nil)
        }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("AppRetro/2.0 (iOS)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.fetchData(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AppRetroError.lookupFailed(underlying: nil)
        }
        return data
    }
}

