import Foundation
import os.log

/// Loads Apple's private frameworks via `dlopen` so `NSClassFromString`
/// can resolve the symbols we need. Must be invoked once at launch;
/// subsequent calls are no-ops.
enum PrivateFrameworkLoader {
    private static let log = Logger(subsystem: "org.evil0ctal.appretro", category: "PrivateFw")

    static let frameworks: [String] = [
        "/System/Library/PrivateFrameworks/StoreServices.framework/StoreServices",
        "/System/Library/PrivateFrameworks/StoreKitUI.framework/StoreKitUI",
        "/System/Library/PrivateFrameworks/AppStoreDaemon.framework/AppStoreDaemon",
        "/System/Library/PrivateFrameworks/MobileCoreServices.framework/MobileCoreServices",
    ]

    private static var loaded = false

    static func loadAll() {
        guard !loaded else { return }
        loaded = true

        for path in frameworks {
            let handle = dlopen(path, RTLD_NOW)
            if handle == nil {
                let msg: String
                if let errPtr = dlerror() {
                    msg = String(cString: UnsafePointer(errPtr))
                } else {
                    msg = "unknown"
                }
                log.error("Failed to load \(path, privacy: .public): \(msg, privacy: .public)")
            } else {
                log.info("Loaded \(path, privacy: .public)")
            }
        }
    }
}
