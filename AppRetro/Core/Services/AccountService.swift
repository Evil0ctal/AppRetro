import Foundation
import os.log

/// Reads and (optionally) switches the active Apple ID on this device
/// via the private `SSAccountStore`. The system still displays the
/// 2FA prompt — we don't sidestep it, we just trigger
/// `saveAccount:verifyCredentials:error:` which drives StoreKit's
/// native credential sheet.
protocol AccountServicing: Sendable {
    func activeAccountDescription() -> String?
    func activeAccountDSID() -> NSNumber?
}

final class AccountService: AccountServicing {
    private let log = Logger(subsystem: "org.evil0ctal.appretro", category: "Account")

    func activeAccountDescription() -> String? {
        guard let account = currentAccount() else { return nil }
        let name = account
            .perform(NSSelectorFromString("accountName"))?
            .takeUnretainedValue() as? String
        let sf = account
            .perform(NSSelectorFromString("storeFrontIdentifier"))?
            .takeUnretainedValue() as? String
        if let name, let sf { return "\(name) · \(sf)" }
        return name
    }

    func activeAccountDSID() -> NSNumber? {
        guard let account = currentAccount() else { return nil }
        return account
            .perform(NSSelectorFromString("uniqueIdentifier"))?
            .takeUnretainedValue() as? NSNumber
    }

    // MARK: - Private

    private func currentAccount() -> NSObject? {
        guard let storeClass = NSClassFromString("SSAccountStore") as? NSObject.Type,
              let store = storeClass
                .perform(NSSelectorFromString("defaultStore"))?
                .takeUnretainedValue() as? NSObject
        else {
            log.error("SSAccountStore not available")
            return nil
        }
        return store
            .perform(NSSelectorFromString("activeAccount"))?
            .takeUnretainedValue() as? NSObject
    }
}
