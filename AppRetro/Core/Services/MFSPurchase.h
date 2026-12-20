// MFSPurchase.h
// App Store (re)download via ASDPurchaseManager (AppStoreDaemon). Kept in
// Objective-C so the private calls are natural; exposed to Swift via the
// bridging header.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFSPurchase : NSObject

/// (Re)download `adamId` (iTunes trackId) of `bundleID`. `versionId` == 0 →
/// current version (no appExtVrsId); otherwise that specific appExtVrsId.
/// Uses the ASDPurchase field set that makes appstored download **silently** —
/// `isRedownload`/`createsJobs` → no password, no confirmation (owned free app),
/// signed-in account used automatically. `completion`: nil on success-dispatch,
/// else an error string.
+ (void)downloadAppWithAdamId:(long long)adamId
                     bundleID:(NSString *_Nullable)bundleID
                    versionId:(long long)versionId
                   completion:(void (^_Nullable)(NSString *_Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
