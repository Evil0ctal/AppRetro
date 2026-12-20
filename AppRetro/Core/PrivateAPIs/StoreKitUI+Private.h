// StoreKitUI+Private.h
// SKUIItem / SKUIItemOffer / SKUIItemStateCenter / SKUIClientContext —
// the chain that turns a trackId + buyParams blob into a submitted purchase.

#import <Foundation/Foundation.h>
#import "AppStoreDaemon+Private.h"

NS_ASSUME_NONNULL_BEGIN

@interface SKUIItemOffer : NSObject
- (instancetype)initWithLookupDictionary:(NSDictionary *)lookup;
@end

@interface SKUIItem : NSObject
- (instancetype)initWithLookupDictionary:(NSDictionary *)lookup;
// Set via KVC: _itemOffer (SKUIItemOffer*), _itemKindString (NSString*),
// _versionIdentifier (NSNumber*). We avoid declaring them as properties
// because the actual KVC-only backing storage can go through setValue:forKey:.
@end

@interface SKUIClientContext : NSObject
+ (instancetype)defaultContext;
@end

@interface SKUIItemStateCenter : NSObject
+ (instancetype)defaultCenter;
- (NSArray *)_newPurchasesWithItems:(NSArray *)items;
- (void)_performPurchases:(NSArray *)purchases
         hasBundlePurchase:(BOOL)hasBundle
         withClientContext:(SKUIClientContext *)context
           completionBlock:(void (^)(id result))completion;
@end

NS_ASSUME_NONNULL_END
