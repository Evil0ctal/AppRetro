import Foundation

/// NSUserDefaults entry remembering what version a user downgraded _from_,
/// so a one-tap "undo" can re-purchase the original version id.
struct DowngradeBackup: Codable, Hashable {
    let bundleIdentifier: String
    let trackId: Int64
    let originalExternalIdentifier: Int64
    let originalBundleVersion: String
    let createdAt: Date
}
