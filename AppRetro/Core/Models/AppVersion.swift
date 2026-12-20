import Foundation

/// A single historical version row returned by the version-history service.
/// Upstream shape:
///   { "data": [ { "external_identifier": 123456789,
///                 "bundle_version": "1.2.3",
///                 "created_at": "2020-01-15" }, ... ] }
struct AppVersion: Identifiable, Hashable, Decodable {
    var id: Int64 { externalIdentifier }

    let externalIdentifier: Int64   // appExtVrsId — the key we plug into buyParameters
    let bundleVersion: String       // user-facing version string
    let createdAt: String?          // "YYYY-MM-DD" or ISO8601; kept as string, parsed for display

    enum CodingKeys: String, CodingKey {
        case externalIdentifier = "external_identifier"
        case bundleVersion = "bundle_version"
        case createdAt = "created_at"
    }
}

struct VersionHistoryResponse: Decodable {
    let data: [AppVersion]
}
