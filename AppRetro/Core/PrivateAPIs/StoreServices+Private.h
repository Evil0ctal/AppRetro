// StoreServices+Private.h
// SSAccountStore / SSAccount — read / add / switch Apple IDs on the device.
// Loaded via `dlopen("/System/Library/PrivateFrameworks/StoreServices.framework/StoreServices", RTLD_NOW)`
// then resolved by NSClassFromString.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SSAccount : NSObject
@property (nonatomic, copy) NSString *altDSID;
@property (nonatomic, copy) NSNumber *uniqueIdentifier;   // DSID
@property (nonatomic, copy) NSString *accountName;        // Apple ID email
@property (nonatomic, copy) NSString *firstName;
@property (nonatomic, copy) NSString *lastName;
@property (nonatomic, assign) BOOL isLocalAccount;
@property (nonatomic, assign) BOOL active;
@property (nonatomic, copy) NSString *storeFrontIdentifier;  // e.g. "143441-1,29" (us)
@end

@interface SSAccountStore : NSObject
+ (instancetype)defaultStore;
- (nullable SSAccount *)activeAccount;
- (NSArray<SSAccount *> *)accounts;
- (void)saveAccount:(SSAccount *)account
    verifyCredentials:(BOOL)verify
                error:(NSError *_Nullable *_Nullable)outError;
- (void)reloadStoreFrontIdentifier;
@end

NS_ASSUME_NONNULL_END
