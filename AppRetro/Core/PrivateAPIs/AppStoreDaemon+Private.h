// AppStoreDaemon+Private.h
// ASDPurchaseManager / ASDPurchase — the core "buy with appExtVrsId=<old>" primitive
// that drives the downgrade. Loaded via dlopen at runtime.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface ASDPurchase : NSObject
@property (nonatomic, copy)   NSString *buyParameters;   // the form-encoded blob
@property (nonatomic, assign) BOOL isBackgroundUpdate;
@property (nonatomic, assign) BOOL displaysOnLockScreen;
@property (nonatomic, copy)   NSNumber *accountIdentifier;  // DSID of the Apple ID performing the purchase
+ (instancetype)new;
@end

@interface ASDPurchaseResponse : NSObject
@property (nonatomic, readonly) NSArray *downloads;
@property (nonatomic, readonly) NSError *error;
@end

@interface ASDPurchaseManager : NSObject
+ (instancetype)sharedManager;
- (void)startPurchase:(ASDPurchase *)purchase
   withResultHandler:(void (^)(ASDPurchaseResponse *response))handler;
@end

NS_ASSUME_NONNULL_END
