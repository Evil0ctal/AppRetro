// MFSPurchase.m — ASDPurchaseManager (re)download. ASDPurchase fields (set via KVC):
//   itemID, bundleID, buyParameters, isUpdate=1, isBackgroundUpdate=0,
//   isRedownload=1, createsJobs=1  →  [[ASDPurchaseManager sharedManager]
//   startPurchase:withResultHandler:]
// isRedownload=1 makes it silent (owned app → no password/confirm); createsJobs=1
// is what actually enqueues the download (a prior revision omitted it → "dispatched"
// but nothing downloaded). No accountIdentifier — ASD uses the signed-in account.
#import "MFSPurchase.h"
#import "../PrivateAPIs/AppStoreDaemon+Private.h"
#import <os/log.h>
#import <dlfcn.h>

// Ensure AppStoreDaemon (ASDPurchase/ASDPurchaseManager) is loaded early.
__attribute__((constructor))
static void mfs_preload_store_frameworks(void) {
    dlopen("/System/Library/PrivateFrameworks/StoreServices.framework/StoreServices", RTLD_NOW);
    dlopen("/System/Library/PrivateFrameworks/AppStoreDaemon.framework/AppStoreDaemon", RTLD_NOW);
    dlopen("/System/Library/PrivateFrameworks/MobileCoreServices.framework/MobileCoreServices", RTLD_NOW);
}

@implementation MFSPurchase

+ (void)downloadAppWithAdamId:(long long)appId
                     bundleID:(NSString *_Nullable)bundleID
                    versionId:(long long)versionId
                   completion:(void (^_Nullable)(NSString *_Nullable))completion {
    os_log_t logg = os_log_create("org.evil0ctal.appretro", "MFSPurchase");

    NSString *adamId = [NSString stringWithFormat:@"%lld", appId];
    NSString *buyParams;
    if (versionId == 0) {
        buyParams = [NSString stringWithFormat:
            @"productType=C&price=0&salableAdamId=%@&pricingParameters=pricingParameter&clientBuyId=1&installed=0&trolled=1",
            adamId];
    } else {
        buyParams = [NSString stringWithFormat:
            @"productType=C&price=0&salableAdamId=%@&pricingParameters=pricingParameter&appExtVrsId=%lld&clientBuyId=1&installed=0&trolled=1",
            adamId, versionId];
    }

    Class purchaseCls = NSClassFromString(@"ASDPurchase");
    Class managerCls  = NSClassFromString(@"ASDPurchaseManager");
    if (!purchaseCls || !managerCls) {
        if (completion) completion(@"AppStoreDaemon (ASDPurchaseManager) unavailable");
        return;
    }

    id purchase = [[purchaseCls alloc] init];
    // Set via KVC so undeclared fields work.
    [purchase setValue:@(appId)             forKey:@"itemID"];
    if (bundleID.length) [purchase setValue:bundleID forKey:@"bundleID"];
    [purchase setValue:buyParams            forKey:@"buyParameters"];
    [purchase setValue:@YES                 forKey:@"isUpdate"];
    [purchase setValue:@NO                  forKey:@"isBackgroundUpdate"];
    [purchase setValue:@YES                 forKey:@"isRedownload"];
    [purchase setValue:@YES                 forKey:@"createsJobs"];

    id manager = [managerCls sharedManager];
    if (!manager) { if (completion) completion(@"ASDPurchaseManager.sharedManager nil"); return; }

    os_log(logg, "ASD startPurchase itemID=%lld bundle=%{public}@ extId=%lld",
           appId, bundleID ?: @"", versionId);

    [manager startPurchase:purchase withResultHandler:^(ASDPurchaseResponse *response) {
        // Fires asynchronously (possibly after the OS has backgrounded us when the
        // install UI appears); log only — do not drive completion from here.
        NSError *err = nil;
        @try { err = response.error; } @catch (__unused NSException *e) {}
        if (err) os_log_error(logg, "ASD purchase handler error=%{public}@", err);
        else os_log(logg, "ASD purchase handler OK downloads=%{public}@", response ? response.downloads : nil);
    }];
    os_log(logg, "ASD startPurchase dispatched");
    // Report success synchronously: the download proceeds in the background via
    // appstored, and awaiting the handler risks the OS backgrounding us before the
    // result file is written.
    if (completion) completion(nil);
}

@end
