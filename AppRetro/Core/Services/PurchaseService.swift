import Foundation
import os.log

/// Drives the (re)install / downgrade via **ASDPurchaseManager** (AppStoreDaemon),
/// setting the `ASDPurchase` fields that make appstored download silently.
/// The private calls live in the Objective-C helper
/// `MFSPurchase`; this wraps it in the async `PurchaseServicing` contract.
///
/// History: SKUIItemStateCenter (StoreKitUI) left `defaultContext` nil → password
/// prompt / Install sheet. ASDPurchaseManager with `isRedownload`+`createsJobs`
/// downloads silently.
///
/// `externalIdentifier == 0` installs the current version (no appExtVrsId). No DSID
/// is needed — ASD uses the device's signed-in Apple account.
protocol PurchaseServicing: Sendable {
    func downgrade(trackId: Int64, bundleID: String, externalIdentifier: Int64) async throws
}

final class PurchaseService: PurchaseServicing {
    private let log = Logger(subsystem: "org.evil0ctal.appretro", category: "Purchase")

    func downgrade(trackId: Int64, bundleID: String, externalIdentifier: Int64) async throws {
        log.info("ASD download adamId=\(trackId, privacy: .public) bundle=\(bundleID, privacy: .public) versionId=\(externalIdentifier, privacy: .public)")
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            MFSPurchase.downloadApp(withAdamId: trackId, bundleID: bundleID, versionId: externalIdentifier) { error in
                if let error, !error.isEmpty {
                    cont.resume(throwing: AppRetroError.purchaseFailed(message: error))
                } else {
                    cont.resume(returning: ())
                }
            }
        }
        log.info("ASD download dispatched")
    }
}
