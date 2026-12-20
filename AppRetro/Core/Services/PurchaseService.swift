import Foundation
import os.log

/// Drives the downgrade. Builds a `buyParameters` form-encoded blob,
/// wraps it in an `SKUIItemOffer` and `SKUIItem`, hands the pair to
/// `SKUIItemStateCenter`, then dispatches the purchase via
/// `_performPurchases:hasBundlePurchase:withClientContext:completionBlock:`.
/// Apple's `appstored` then downloads and installs the specified version.
///
///     productType=C&price=0&salableAdamId=<trackId>
///     &pricingParameters=pricingParameter&appExtVrsId=<externalId>
///     &clientBuyId=1&installed=0&trolled=1
///
/// `trolled=1` signals to Apple that this call originates in a TrollStore
/// context — without it, the server rejects the arbitrary-version request.
///
/// Passing `externalIdentifier == 0` fetches the current App Store version
/// (the server ignores the missing `appExtVrsId` field).
protocol PurchaseServicing: Sendable {
    func downgrade(trackId: Int64,
                   externalIdentifier: Int64,
                   accountDSID: NSNumber?) async throws
}

final class PurchaseService: PurchaseServicing {
    private let log = Logger(subsystem: "org.evil0ctal.appretro", category: "Purchase")

    func downgrade(trackId: Int64,
                   externalIdentifier: Int64,
                   accountDSID _: NSNumber?) async throws {
        // Resolve private classes
        guard let offerClass = NSClassFromString("SKUIItemOffer") as? NSObject.Type else {
            throw AppRetroError.privateClassMissing(name: "SKUIItemOffer")
        }
        guard let itemClass = NSClassFromString("SKUIItem") as? NSObject.Type else {
            throw AppRetroError.privateClassMissing(name: "SKUIItem")
        }
        guard let centerClass = NSClassFromString("SKUIItemStateCenter") as? NSObject.Type else {
            throw AppRetroError.privateClassMissing(name: "SKUIItemStateCenter")
        }
        guard let contextClass = NSClassFromString("SKUIClientContext") as? NSObject.Type else {
            throw AppRetroError.privateClassMissing(name: "SKUIClientContext")
        }

        // Build buyParameters. If we have a target external_identifier, include
        // appExtVrsId; otherwise omit it to fetch the latest App Store version.
        let adamId = String(trackId)
        var buyParams = [
            "productType=C",
            "price=0",
            "salableAdamId=\(adamId)",
            "pricingParameters=pricingParameter",
        ]
        if externalIdentifier != 0 {
            buyParams.append("appExtVrsId=\(externalIdentifier)")
        }
        buyParams.append(contentsOf: [
            "clientBuyId=1",
            "installed=0",
            "trolled=1",
        ])
        let buyParamsString = buyParams.joined(separator: "&")

        // SKUIItemOffer wraps the buyParams blob in a lookup dictionary.
        guard let offer = Self.allocInit(class: offerClass,
                                         selector: "initWithLookupDictionary:",
                                         arg: ["buyParams": buyParamsString])
        else {
            throw AppRetroError.privateClassMissing(name: "SKUIItemOffer.init")
        }

        // SKUIItem carries the adamId and gets the offer attached via KVC.
        guard let item = Self.allocInit(class: itemClass,
                                        selector: "initWithLookupDictionary:",
                                        arg: ["_itemOffer": adamId])
        else {
            throw AppRetroError.privateClassMissing(name: "SKUIItem.init")
        }

        item.setValue(offer, forKey: "_itemOffer")
        item.setValue("iosSoftware", forKey: "_itemKindString")
        if externalIdentifier != 0 {
            item.setValue(NSNumber(value: externalIdentifier), forKey: "_versionIdentifier")
        }

        // Fetch the state center and client context singletons.
        guard let center = centerClass
                .perform(NSSelectorFromString("defaultCenter"))?
                .takeUnretainedValue() as? NSObject
        else {
            throw AppRetroError.privateClassMissing(name: "SKUIItemStateCenter.defaultCenter")
        }
        guard let clientContext = contextClass
                .perform(NSSelectorFromString("defaultContext"))?
                .takeUnretainedValue() as? NSObject
        else {
            throw AppRetroError.privateClassMissing(name: "SKUIClientContext.defaultContext")
        }

        // Ask the state center to build purchase objects from our items.
        guard let purchases = center
                .perform(NSSelectorFromString("_newPurchasesWithItems:"), with: [item])?
                .takeUnretainedValue() as? [NSObject],
              !purchases.isEmpty
        else {
            throw AppRetroError.purchaseFailed(message: "Could not build purchase object")
        }

        log.info("startPurchase: trackId=\(trackId, privacy: .public) extId=\(externalIdentifier, privacy: .public)")

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            typealias CompletionBlock = @convention(block) (AnyObject?) -> Void
            let handler: CompletionBlock = { result in
                // The result shape is Apple-private; the mere fact that the
                // completion fired (with no NSError in the typical response
                // shape) is all we can safely infer here.
                if let err = (result as? NSObject)?
                    .perform(NSSelectorFromString("error"))?
                    .takeUnretainedValue() as? NSError {
                    cont.resume(throwing: AppRetroError.purchaseFailed(
                        message: err.localizedDescription))
                } else {
                    cont.resume(returning: ())
                }
            }

            let sel = NSSelectorFromString(
                "_performPurchases:hasBundlePurchase:withClientContext:completionBlock:")
            typealias Fn = @convention(c)
                (NSObject, Selector, NSArray, Bool, NSObject, AnyObject) -> Void
            let imp = center.method(for: sel)
            let fn = unsafeBitCast(imp, to: Fn.self)
            fn(center, sel, purchases as NSArray, false, clientContext, handler as AnyObject)
        }

        log.info("Downgrade dispatched successfully")
    }

    // MARK: - Private

    /// `[class alloc] initWithLookupDictionary:dict]` via the ObjC runtime,
    /// because Swift makes NSObject.alloc() unavailable.
    private static func allocInit(class cls: NSObject.Type,
                                  selector: String,
                                  arg: Any) -> NSObject? {
        guard let allocated = cls
                .perform(NSSelectorFromString("alloc"))?
                .takeUnretainedValue() as? NSObject,
              let initialized = allocated
                .perform(NSSelectorFromString(selector), with: arg)?
                .takeUnretainedValue() as? NSObject
        else { return nil }
        return initialized
    }
}
