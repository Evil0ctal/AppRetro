import Foundation
import UIKit
import os.log

/// Headless automation entry.
///
/// Two triggers, both land in `runReinstall`:
///  1. **File command (automation, modal-free — preferred):** a daemon/script writes
///     `/var/tmp/appretro_command.json` = `{"bundle":"com.example.app","version":"latest"}`
///     then launches the app with no URL (`launch_app` / `openApplicationWithBundleID`,
///     which shows NO "Open in AppRetro?" confirmation). On launch the app reads +
///     consumes the command file and runs it.
///  2. **URL scheme (manual):** `appretro://reinstall?bundle=&version=` (triggers the
///     iOS "Open in AppRetro?" confirmation, so not suitable for unattended automation).
///
/// Outcome is written to `/var/tmp/appretro_last_result.json` for the caller to poll.
/// `version=latest` (or `0`) installs the current App Store version — a plain reinstall,
/// giving a new install UUID while keeping the App Store source.
enum HeadlessReinstall {
    private static let log = Logger(subsystem: "org.evil0ctal.appretro", category: "Headless")

    static let resultPath  = "/var/tmp/appretro_last_result.json"
    static let commandPath = "/var/tmp/appretro_command.json"
    static let markerPath  = "/var/tmp/appretro_task_marker.txt"   // proves .task fired + /var/tmp is writable

    /// Called on every launch (SwiftUI `.task`). No-op unless a command file is present.
    static func checkPendingCommand(env: AppRetroEnvironment) async {
        // Launch marker — lets us confirm the hook fires and the path is writable.
        try? "checkPendingCommand fired \(ISO8601DateFormatter().string(from: Date()))"
            .write(toFile: markerPath, atomically: true, encoding: .utf8)

        guard let data = try? Data(contentsOf: URL(fileURLWithPath: commandPath))
        else { return }  // normal launch, nothing pending
        // Delete first as a lock: if removeItem throws (already gone), a concurrent
        // .task / scenePhase invocation is handling it — bail to avoid double-dispatch.
        do { try FileManager.default.removeItem(atPath: commandPath) }
        catch { return }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return }

        await runReinstall(bundle: obj["bundle"] as? String,
                           version: (obj["version"] as? String) ?? "latest",
                           source: "file", env: env)
    }

    /// URL-scheme entry: `appretro://reinstall?bundle=<id>&version=<latest|number>`.
    /// iOS shows its own "Open in AppRetro?" confirmation first — that prompt is the
    /// user-consent gate, so this is for manual / internal automation, not for
    /// unattended triggering from untrusted contexts.
    static func handle(url: URL, env: AppRetroEnvironment) async {
        guard url.scheme == "appretro", url.host == "reinstall" else { return }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        await runReinstall(bundle: items.first { $0.name == "bundle" }?.value,
                           version: items.first { $0.name == "version" }?.value ?? "latest",
                           source: "url", env: env)
    }

    /// Core: resolve trackId → ASD purchase → write result.
    private static func runReinstall(bundle: String?, version: String, source: String,
                                     env: AppRetroEnvironment) async {
        let startedAt = ISO8601DateFormatter().string(from: Date())
        func writeResult(_ ok: Bool, _ message: String, trackId: Int64 = 0, extId: Int64 = 0) {
            let dict: [String: Any] = [
                "ok": ok, "message": message, "source": source,
                "bundle": bundle ?? "", "version": version,
                "trackId": trackId, "externalIdentifier": extId,
                "startedAt": startedAt, "finishedAt": ISO8601DateFormatter().string(from: Date()),
            ]
            if let d = try? JSONSerialization.data(withJSONObject: dict,
                                                   options: [.prettyPrinted, .sortedKeys]) {
                try? d.write(to: URL(fileURLWithPath: resultPath))
            }
            log.info("reinstall[\(source, privacy: .public)] ok=\(ok, privacy: .public) bundle=\(bundle ?? "nil", privacy: .public) msg=\(message, privacy: .public)")
        }

        guard let bundle, !bundle.isEmpty else { writeResult(false, "missing bundle"); return }
        do {
            let (itunes, _) = try await env.lookup.lookup(bundleId: bundle, preferredCountry: nil)

            // Resolve the external version id (appExtVrsId) to (re)install:
            //   • a specific positive number → that historical version (pin).
            //   • "latest"/"current"/"0"/absent → reinstall the CURRENTLY INSTALLED
            //     version. Its REAL external id must be passed explicitly — extId=0
            //     (omit appExtVrsId) makes appstored no-op when that version is
            //     already installed, so no download happens. Prefer the installed
            //     app's own external id (exact same version, no accidental
            //     up/downgrade); fall back to the newest history entry.
            let extId: Int64
            let vlow = version.lowercased()
            if let explicit = Int64(version), explicit > 0 {
                extId = explicit                       // explicit external_identifier
            } else if vlow == "latest" || vlow == "current" || vlow == "0" || vlow.isEmpty {
                // Reinstall the currently-installed version.
                if let installed = await env.installedApps.currentExternalIdentifier(forBundle: bundle) {
                    extId = installed
                } else {
                    let history = try await env.history.fetchHistory(trackId: itunes.trackId)
                    guard let current = history.first else {
                        writeResult(false, "no installed metadata or version history for \(bundle)",
                                    trackId: itunes.trackId)
                        return
                    }
                    extId = current.externalIdentifier
                }
            } else {
                // A version STRING like "9.58" → resolve to its external_identifier
                // via the version-history service (sub-decision A).
                let history = try await env.history.fetchHistory(trackId: itunes.trackId)
                guard let match = history.first(where: { $0.bundleVersion == version }) else {
                    writeResult(false, "version \(version) not found in history for \(bundle)",
                                trackId: itunes.trackId)
                    return
                }
                extId = match.externalIdentifier
            }

            try await env.purchase.downgrade(trackId: itunes.trackId,
                                             bundleID: bundle,
                                             externalIdentifier: extId)
            writeResult(true, "purchase dispatched", trackId: itunes.trackId, extId: extId)
        } catch {
            writeResult(false, error.localizedDescription)
        }
        // Return to Home after the result is recorded (the download
        // continues in the background via appstored).
        await MainActor.run { _ = UIApplication.shared.perform(NSSelectorFromString("suspend")) }
    }
}
