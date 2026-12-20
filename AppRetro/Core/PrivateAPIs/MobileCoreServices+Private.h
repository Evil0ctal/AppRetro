// MobileCoreServices+Private.h
// LSApplicationWorkspace / LSApplicationProxy — listing installed apps.
// Resolved at runtime via NSClassFromString; declared here only for type hints.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LSApplicationProxy : NSObject
@property (nonatomic, readonly) NSString *applicationIdentifier;    // bundleId
@property (nonatomic, readonly) NSString *bundleIdentifier;
@property (nonatomic, readonly) NSString *localizedName;
@property (nonatomic, readonly) NSString *localizedShortName;
@property (nonatomic, readonly) NSString *shortVersionString;
@property (nonatomic, readonly) NSString *bundleVersion;
@property (nonatomic, readonly) NSURL    *bundleURL;
@property (nonatomic, readonly) NSURL    *dataContainerURL;
@property (nonatomic, readonly) NSString *applicationType;
@property (nonatomic, readonly) NSNumber *itemID;                   // adamId (trackId) if present
@property (nonatomic, readonly) NSString *itemName;
@end

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (NSArray<LSApplicationProxy *> *)allInstalledApplications;
- (nullable UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bundleID
                                                        format:(NSInteger)format
                                                         scale:(CGFloat)scale;
@end

NS_ASSUME_NONNULL_END
