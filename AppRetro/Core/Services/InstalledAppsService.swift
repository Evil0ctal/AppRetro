import Foundation
import UIKit
import ObjectiveC
import os.log

/// Enumerates every app installed on this device via the private
/// `LSApplicationWorkspace` API, reads each one's `iTunesMetadata.plist`
/// to pull the current `external_identifier` (appExtVrsId), and fetches
/// its icon.
protocol InstalledAppsServicing: Sendable {
    func fetchInstalledApps() async throws -> [InstalledApp]

    /// Reads just one installed app's current `external_identifier` (appExtVrsId)
    /// from its iTunesMetadata, without enumerating or rendering icons.
    /// nil if the app isn't installed or isn't an App Store app.
    func currentExternalIdentifier(forBundle bundleId: String) async -> Int64?
}

final class InstalledAppsService: InstalledAppsServicing, @unchecked Sendable {
    private let log = Logger(subsystem: "org.evil0ctal.appretro", category: "InstalledApps")

    func fetchInstalledApps() async throws -> [InstalledApp] {
        try await Task.detached(priority: .userInitiated) { [log] in
            guard let workspaceClass = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type,
                  let workspace = workspaceClass
                    .perform(NSSelectorFromString("defaultWorkspace"))?
                    .takeUnretainedValue() as? NSObject
            else {
                throw AppRetroError.workspaceUnavailable
            }

            guard let proxies = workspace
                .perform(NSSelectorFromString("allInstalledApplications"))?
                .takeUnretainedValue() as? [NSObject]
            else {
                throw AppRetroError.workspaceUnavailable
            }

            var out: [InstalledApp] = []
            out.reserveCapacity(proxies.count)

            for proxy in proxies {
                let bundleId = Self.stringProperty(of: proxy, name: "bundleIdentifier") ?? ""
                guard !bundleId.isEmpty else { continue }

                // System apps are uninteresting — skip anything without an iTunes identifier.
                let appType = Self.stringProperty(of: proxy, name: "applicationType")
                if appType == "System" { continue }

                let name = Self.stringProperty(of: proxy, name: "localizedName")
                    ?? Self.stringProperty(of: proxy, name: "localizedShortName")
                    ?? bundleId
                let shortVersion = Self.stringProperty(of: proxy, name: "shortVersionString")
                let bundleVersion = Self.stringProperty(of: proxy, name: "bundleVersion")

                let (externalId, trackId) = Self.readMetadata(for: proxy)
                let icon = Self.loadIcon(bundleId: bundleId)

                out.append(InstalledApp(
                    bundleIdentifier: bundleId,
                    localizedName: name,
                    shortVersionString: shortVersion,
                    bundleVersion: bundleVersion,
                    currentExternalIdentifier: externalId,
                    trackId: trackId,
                    storefrontCountry: nil,
                    icon: icon
                ))
            }

            // Sort by display name, case-insensitive
            out.sort { $0.localizedName.localizedCaseInsensitiveCompare($1.localizedName) == .orderedAscending }
            log.info("Enumerated \(out.count, privacy: .public) user apps")
            return out
        }.value
    }

    func currentExternalIdentifier(forBundle bundleId: String) async -> Int64? {
        await Task.detached(priority: .userInitiated) {
            guard let workspaceClass = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type,
                  let workspace = workspaceClass
                    .perform(NSSelectorFromString("defaultWorkspace"))?
                    .takeUnretainedValue() as? NSObject,
                  let proxies = workspace
                    .perform(NSSelectorFromString("allInstalledApplications"))?
                    .takeUnretainedValue() as? [NSObject]
            else { return nil }

            for proxy in proxies where Self.stringProperty(of: proxy, name: "bundleIdentifier") == bundleId {
                return Self.readMetadata(for: proxy).externalId
            }
            return nil
        }.value
    }

    // MARK: - Private helpers

    private static func stringProperty(of obj: NSObject, name: String) -> String? {
        let sel = NSSelectorFromString(name)
        guard obj.responds(to: sel),
              let any = obj.perform(sel)?.takeUnretainedValue() else { return nil }
        return any as? String
    }

    /// Reads `iTunesMetadata.plist` (preferred) or `BundleMetadata.plist`
    /// from the app's bundle URL to extract the two identifiers we need.
    private static func readMetadata(for proxy: NSObject) -> (externalId: Int64?, trackId: Int64?) {
        let bundleUrlSel = NSSelectorFromString("bundleURL")
        guard proxy.responds(to: bundleUrlSel),
              let bundleUrl = proxy.perform(bundleUrlSel)?.takeUnretainedValue() as? URL
        else { return (nil, nil) }

        // iTunesMetadata.plist sits one level above the .app bundle in the sandbox.
        let candidates = [
            bundleUrl.deletingLastPathComponent().appendingPathComponent("iTunesMetadata.plist"),
            bundleUrl.appendingPathComponent("iTunesMetadata.plist"),
            bundleUrl.deletingLastPathComponent().appendingPathComponent("BundleMetadata.plist"),
        ]

        for url in candidates {
            guard let data = try? Data(contentsOf: url),
                  let plist = try? PropertyListSerialization.propertyList(
                      from: data, options: [], format: nil) as? [String: Any]
            else { continue }

            let externalId = (plist["external_identifier"] as? NSNumber)?.int64Value
            let trackId = (plist["itemId"] as? NSNumber)?.int64Value
                ?? (plist["item-id"] as? NSNumber)?.int64Value
            return (externalId, trackId)
        }
        return (nil, nil)
    }

    private static func loadIcon(bundleId: String) -> UIImage? {
        // The icon-image API lives on UIImage as a CLASS method, not on
        // LSApplicationWorkspace (calling it on the workspace returned nil → blank
        // icons). +[UIImage _applicationIconImageForBundleIdentifier:format:scale:]
        // reads the icon cache, so it works for asset-catalog icons too.
        // format 2 = Home-screen icon; scale 2 (hardcoded — runs off the main thread).
        guard let uiImageClass: AnyClass = NSClassFromString("UIImage") else { return nil }
        let sel = NSSelectorFromString("_applicationIconImageForBundleIdentifier:format:scale:")
        guard let method = class_getClassMethod(uiImageClass, sel) else { return nil }
        typealias IconFn = @convention(c) (AnyObject, Selector, NSString, Int, CGFloat) -> Unmanaged<UIImage>?
        let fn = unsafeBitCast(method_getImplementation(method), to: IconFn.self)
        let img = fn(uiImageClass, sel, bundleId as NSString, 2, 2.0)
        return img?.takeUnretainedValue()
    }
}
