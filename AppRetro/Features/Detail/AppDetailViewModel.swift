import Foundation
import SwiftUI
import UIKit
import os.log

@MainActor
final class AppDetailViewModel: ObservableObject {
    enum LoadState {
        case idle
        case lookingUp
        case fetchingHistory
        case ready
        case failed(String)
    }

    enum PurchaseState {
        case idle
        case running
        case done
        case failed(String)
    }

    @Published var loadState: LoadState = .idle
    @Published var purchaseState: PurchaseState = .idle
    @Published var iTunesApp: ITunesApp?
    @Published var storefront: String?
    @Published var versions: [AppVersion] = []
    @Published var showingPicker = false

    private let log = Logger(subsystem: "org.evil0ctal.appretro", category: "AppDetailVM")

    func load(for app: InstalledApp, env: AppRetroEnvironment, forceRefresh: Bool = false) async {
        // Serve from the 24h cache unless the user pulled to refresh — avoids a
        // lookup + history round-trip on every tap.
        if !forceRefresh,
           let cached = VersionCache.shared.get(app.bundleIdentifier),
           cached.isFresh(ttl: VersionCache.ttl) {
            iTunesApp = cached.itunes
            storefront = cached.country
            versions = cached.versions
            loadState = .ready
            return
        }
        loadState = .lookingUp
        do {
            let (itunes, country) = try await env.lookup.lookup(
                bundleId: app.bundleIdentifier,
                preferredCountry: app.storefrontCountry
            )
            iTunesApp = itunes
            storefront = country

            loadState = .fetchingHistory
            versions = try await env.history.fetchHistory(trackId: itunes.trackId)
            VersionCache.shared.set(app.bundleIdentifier,
                CachedVersions(itunes: itunes, country: country, versions: versions, fetchedAt: Date()))
            loadState = .ready
        } catch {
            log.error("Detail load failed: \(error.localizedDescription, privacy: .public)")
            loadState = .failed(error.localizedDescription)
        }
    }

    func downgrade(for app: InstalledApp, to externalIdentifier: Int64,
                   env: AppRetroEnvironment) async {
        guard let itunes = iTunesApp else { return }
        purchaseState = .running
        do {
            // Stash a one-step undo record before kicking off the purchase.
            if env.backups.useLocalBackup, let currentExt = app.currentExternalIdentifier {
                let backup = DowngradeBackup(
                    bundleIdentifier: app.bundleIdentifier,
                    trackId: itunes.trackId,
                    originalExternalIdentifier: currentExt,
                    originalBundleVersion: app.shortVersionString ?? "unknown",
                    createdAt: Date()
                )
                env.backups.saveBackup(backup)
            }

            try await env.purchase.downgrade(
                trackId: itunes.trackId,
                bundleID: itunes.bundleId,
                externalIdentifier: externalIdentifier
            )
            purchaseState = .done
            // Return to the Home screen after kicking off the download; the
            // download continues in the background.
            _ = UIApplication.shared.perform(NSSelectorFromString("suspend"))
        } catch {
            log.error("Downgrade failed: \(error.localizedDescription, privacy: .public)")
            purchaseState = .failed(error.localizedDescription)
        }
    }

    /// Reinstall the exact installed version (fallback: latest known external id).
    func reinstallCurrent(for app: InstalledApp, env: AppRetroEnvironment) async {
        let extId = app.currentExternalIdentifier ?? versions.first?.externalIdentifier ?? 0
        await downgrade(for: app, to: extId, env: env)
    }
}
