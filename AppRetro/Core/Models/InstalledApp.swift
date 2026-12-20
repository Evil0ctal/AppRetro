import Foundation
import UIKit

/// A snapshot of an app installed on this device, enriched with the
/// Apple-side identifiers we'll need for history lookup and downgrade.
struct InstalledApp: Identifiable, Hashable {
    var id: String { bundleIdentifier }

    let bundleIdentifier: String
    let localizedName: String
    let shortVersionString: String?
    let bundleVersion: String?

    /// `external_identifier` from the app's embedded `iTunesMetadata.plist`.
    /// Represents the specific version id (appExtVrsId) currently installed.
    /// Used both for downgrade-backup and for displaying the version pin.
    let currentExternalIdentifier: Int64?

    /// Adam id (iTunes trackId). May be nil for sideloaded apps, filled in
    /// later by `ITunesLookupService`.
    var trackId: Int64?

    /// Country code where the iTunes lookup resolved the app. Needed because
    /// an app can only be re-purchased from its original storefront.
    var storefrontCountry: String?

    /// Icon resolved via `LSApplicationWorkspace _applicationIconImageForBundleIdentifier:`.
    var icon: UIImage?

    /// True if this app looks like an App Store install (has iTunesMetadata).
    var isAppStoreApp: Bool { currentExternalIdentifier != nil }
}
