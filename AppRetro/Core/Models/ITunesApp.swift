import Foundation

/// Response shape from `https://itunes.apple.com/lookup?...`
/// We only keep fields we actually consume. Extra JSON is ignored.
struct ITunesLookupResponse: Decodable {
    let resultCount: Int
    let results: [ITunesApp]
}

struct ITunesApp: Decodable, Hashable {
    let trackId: Int64
    let bundleId: String
    let trackName: String
    let version: String
    let sellerName: String?
    let artworkUrl100: String?
    let artworkUrl512: String?
    let fileSizeBytes: String?
    let minimumOsVersion: String?
    let description: String?

    enum CodingKeys: String, CodingKey {
        case trackId, bundleId, trackName, version, sellerName
        case artworkUrl100, artworkUrl512, fileSizeBytes, minimumOsVersion, description
    }
}
