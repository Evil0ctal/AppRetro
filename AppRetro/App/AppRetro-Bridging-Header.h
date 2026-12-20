// AppRetro-Bridging-Header.h
// Exposes private Apple framework interfaces to Swift.
// None of these frameworks are linked at build time — we use runtime lookup
// (`NSClassFromString` + `NSSelectorFromString`) and declare interfaces here
// only to shut up the compiler and get type hints.

#import "../Core/PrivateAPIs/MobileCoreServices+Private.h"
#import "../Core/PrivateAPIs/StoreServices+Private.h"
#import "../Core/PrivateAPIs/AppStoreDaemon+Private.h"
#import "../Core/PrivateAPIs/StoreKitUI+Private.h"

// ObjC App Store (re)download helper (ASDPurchaseManager).
#import "../Core/Services/MFSPurchase.h"
