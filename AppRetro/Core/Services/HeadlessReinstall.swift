import Foundation
import UIKit
import os.log

/// Headless automation entry.
///
/// Two triggers, both land in `runQueue`:
///  1. **File command (automation, modal-free — preferred):** a daemon/script writes
///     `/var/tmp/appretro_command.json` = `{"bundle":"com.example.app","version":"latest"}`
///     then launches the app with no URL (`launch_app` / `openApplicationWithBundleID`,
///     which shows NO "Open in AppRetro?" confirmation). On launch or foreground the
///     app reads + consumes the command file and runs it.
///  2. **URL scheme (manual):** `appretro://reinstall?bundle=&version=` (triggers the
///     iOS "Open in AppRetro?" confirmation, so not suitable for unattended automation).
///
/// Only one reinstall runs at a time. A command file written while one is running
/// stays on disk and runs right after it; a deeplink that arrives while one is
/// running gets a `busy` result instead.
///
/// After the last request the app returns to the Home Screen, but only if it stayed
/// in the foreground the whole time. A request keeps running in the background if
/// the app is moved there, so it never finishes late and sends a later foreground
/// back to the Home Screen.
///
/// Outcome is written to `/var/tmp/appretro_last_result.json` for the caller to poll.
/// `version=latest` (or `0`) reinstalls the currently installed version — a plain
/// reinstall, giving a new install UUID while keeping the App Store source.
@MainActor
enum HeadlessReinstall {
    private static let log = Logger(subsystem: "org.evil0ctal.appretro", category: "Headless")

    static let resultPath  = "/var/tmp/appretro_last_result.json"
    static let commandPath = "/var/tmp/appretro_command.json"
    static let markerPath  = "/var/tmp/appretro_task_marker.txt"   // proves the check fired + /var/tmp is writable

    /// One reinstall request, from either entry point.
    private struct Request {
        let bundle: String?
        let version: String
        let source: String
    }

    /// True while `runQueue` is working through requests.
    private static var isRunning = false
    /// Incremented each time the app enters the background. Comparing it before and
    /// after a request tells whether the app left the foreground while it ran.
    private static var backgroundEntries = 0
    private static var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    /// Called by the app when its scene phase becomes `.background`.
    static func noteDidEnterBackground() {
        backgroundEntries += 1
    }

    /// Called on launch (`.task`) and on every foreground. No-op unless a command
    /// file is present.
    static func checkPendingCommand(env: AppRetroEnvironment) async {
        // Marker — lets us confirm the hook fires and the path is writable.
        try? "checkPendingCommand fired \(timestamp())"
            .write(toFile: markerPath, atomically: true, encoding: .utf8)

        // A running queue picks the file up as soon as its current request is done.
        guard !isRunning else {
            log.info("command check skipped: a reinstall is running")
            return
        }
        guard let request = takeCommand() else { return }  // normal launch, nothing pending
        isRunning = true   // set before the first await so no other trigger can start a run
        await runQueue(startingWith: request, env: env)
    }

    /// URL-scheme entry: `appretro://reinstall?bundle=<id>&version=<latest|number>`.
    /// iOS shows its own "Open in AppRetro?" confirmation first — that prompt is the
    /// user-consent gate, so this is for manual / internal automation, not for
    /// unattended triggering from untrusted contexts.
    static func handle(url: URL, env: AppRetroEnvironment) async {
        guard url.scheme == "appretro", url.host == "reinstall" else { return }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let request = Request(bundle: items.first { $0.name == "bundle" }?.value,
                              version: items.first { $0.name == "version" }?.value ?? "latest",
                              source: "url")
        guard !isRunning else {
            saveResult(for: request, startedAt: timestamp(), ok: false,
                       message: "busy: another reinstall is running")
            return
        }
        isRunning = true   // set before the first await so no other trigger can start a run
        await runQueue(startingWith: request, env: env)
    }

    /// Runs `first`, then every command file that arrived meanwhile, then returns to
    /// the Home Screen if the app stayed in the foreground since the last request
    /// started. The caller sets `isRunning` before calling.
    private static func runQueue(startingWith first: Request, env: AppRetroEnvironment) async {
        beginBackgroundTime()
        var next: Request? = first
        var entriesAtStart = backgroundEntries
        while let request = next {
            entriesAtStart = backgroundEntries
            await reinstall(request, env: env)
            next = takeCommand()
        }
        isRunning = false

        if UIApplication.shared.applicationState != .background,
           backgroundEntries == entriesAtStart {
            // Return to Home after the result is recorded (the download
            // continues in the background via appstored).
            _ = UIApplication.shared.perform(NSSelectorFromString("suspend"))
        } else {
            // The app left the foreground during the run. Returning to Home now
            // would hit whatever foreground comes next, so leave the UI alone.
            log.info("not returning to Home: the app left the foreground during the reinstall")
        }
        endBackgroundTime()
    }

    /// Core: resolve trackId → ASD purchase → write result.
    private static func reinstall(_ request: Request, env: AppRetroEnvironment) async {
        let startedAt = timestamp()
        func writeResult(_ ok: Bool, _ message: String, trackId: Int64 = 0, extId: Int64 = 0) {
            saveResult(for: request, startedAt: startedAt, ok: ok, message: message,
                       trackId: trackId, extId: extId)
        }
        let version = request.version
        log.info("reinstall[\(request.source, privacy: .public)] start bundle=\(request.bundle ?? "nil", privacy: .public) version=\(version, privacy: .public)")

        guard let bundle = request.bundle, !bundle.isEmpty else { writeResult(false, "missing bundle"); return }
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
                // via the version-history service.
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
    }

    // MARK: - Command file

    /// Reads and deletes the command file. Returns nil when there is none, or when
    /// it is not a JSON object (that case gets a failure result, so the caller is
    /// not left polling until it times out).
    private static func takeCommand() -> Request? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: commandPath))
        else { return nil }
        // Delete before running, so the same command can never run twice.
        do { try FileManager.default.removeItem(atPath: commandPath) }
        catch { return nil }

        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            saveResult(for: Request(bundle: nil, version: "", source: "file"),
                       startedAt: timestamp(), ok: false,
                       message: "invalid command file: expected a JSON object")
            return nil
        }
        // Accept the version as a JSON string or a JSON number.
        let version: String
        switch obj["version"] {
        case let text as String:   version = text
        case let number as NSNumber: version = number.stringValue
        default:                   version = "latest"
        }
        return Request(bundle: obj["bundle"] as? String, version: version, source: "file")
    }

    // MARK: - Background time

    /// Keeps the app running if it leaves the foreground mid-request, so the request
    /// finishes now instead of being frozen and finishing on a later foreground.
    private static func beginBackgroundTime() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "AppRetro.reinstall") {
            // Out of background time: let iOS suspend the app. If the request then
            // finishes on a later foreground, runQueue sees the background entry and
            // does not return to Home.
            endBackgroundTime()
        }
    }

    private static func endBackgroundTime() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    // MARK: - Result file

    private static func saveResult(for request: Request, startedAt: String, ok: Bool,
                                   message: String, trackId: Int64 = 0, extId: Int64 = 0) {
        let dict: [String: Any] = [
            "ok": ok, "message": message, "source": request.source,
            "bundle": request.bundle ?? "", "version": request.version,
            "trackId": trackId, "externalIdentifier": extId,
            "startedAt": startedAt, "finishedAt": timestamp(),
        ]
        if let d = try? JSONSerialization.data(withJSONObject: dict,
                                               options: [.prettyPrinted, .sortedKeys]) {
            try? d.write(to: URL(fileURLWithPath: resultPath))
        }
        log.info("reinstall[\(request.source, privacy: .public)] ok=\(ok, privacy: .public) bundle=\(request.bundle ?? "nil", privacy: .public) msg=\(message, privacy: .public)")
    }

    private static func timestamp() -> String {
        ISO8601DateFormatter().string(from: Date())
    }
}
