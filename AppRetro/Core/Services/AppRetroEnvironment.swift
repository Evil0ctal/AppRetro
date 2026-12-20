import Foundation
import SwiftUI

/// Lightweight DI container. Injected via `.environmentObject` at the root.
/// Swap any instance for a mock in previews or tests.
@MainActor
final class AppRetroEnvironment: ObservableObject {
    let installedApps: InstalledAppsServicing
    let lookup: ITunesLookupServicing
    let history: VersionHistoryServicing
    let purchase: PurchaseServicing
    let account: AccountServicing
    let backups: BackupManaging
    let reachability: NetworkReachability

    init(
        installedApps: InstalledAppsServicing = InstalledAppsService(),
        lookup: ITunesLookupServicing = ITunesLookupService(),
        history: VersionHistoryServicing = VersionHistoryService(),
        purchase: PurchaseServicing = PurchaseService(),
        account: AccountServicing = AccountService(),
        backups: BackupManaging = BackupManager(),
        reachability: NetworkReachability? = nil
    ) {
        self.installedApps = installedApps
        self.lookup = lookup
        self.history = history
        self.purchase = purchase
        self.account = account
        self.backups = backups
        // NetworkReachability is @MainActor, so a default parameter would
        // cross isolation. Construct on-demand here (we're already on main).
        self.reachability = reachability ?? NetworkReachability()
    }
}
