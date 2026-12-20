import Foundation

enum AppRetroError: LocalizedError {
    case privateFrameworkUnavailable(framework: String)
    case privateClassMissing(name: String)
    case workspaceUnavailable
    case lookupFailed(underlying: Error?)
    case appNotFoundInAnyStorefront(bundleId: String)
    case versionHistoryFailed(underlying: Error?)
    case noActiveAppleIDAccount
    case purchaseFailed(message: String)
    case metadataPlistMissing
    case entitlementsMissing

    var errorDescription: String? {
        switch self {
        case .privateFrameworkUnavailable(let f):
            return "Private framework not available: \(f). Is the binary signed via TrollStore?"
        case .privateClassMissing(let n):
            return "Private class missing at runtime: \(n). iOS version mismatch?"
        case .workspaceUnavailable:
            return "LSApplicationWorkspace is unavailable — unable to list installed apps."
        case .lookupFailed(let err):
            return "iTunes lookup failed: \(err?.localizedDescription ?? "unknown")"
        case .appNotFoundInAnyStorefront(let bid):
            return "Could not locate \(bid) in any storefront. The app may be pulled or region-locked."
        case .versionHistoryFailed(let err):
            return "Version history query failed: \(err?.localizedDescription ?? "unknown")"
        case .noActiveAppleIDAccount:
            return "No Apple ID is signed in on this device."
        case .purchaseFailed(let message):
            return "Purchase failed: \(message)"
        case .metadataPlistMissing:
            return "iTunesMetadata.plist was not found for this app."
        case .entitlementsMissing:
            return "Required entitlements missing. The binary must be TrollStore-signed."
        }
    }
}
