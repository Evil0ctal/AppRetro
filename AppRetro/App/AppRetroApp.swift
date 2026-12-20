import SwiftUI

@main
struct AppRetroApp: App {
    @StateObject private var env = AppRetroEnvironment()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Must happen before any NSClassFromString resolution.
        PrivateFrameworkLoader.loadAll()
    }

    var body: some Scene {
        WindowGroup {
            AppListView()
                .environmentObject(env)
                .onOpenURL { url in
                    // Manual / internal automation entry: appretro://reinstall?bundle=&version=
                    // iOS shows its own "Open in AppRetro?" confirmation first (the consent gate).
                    Task { await HeadlessReinstall.handle(url: url, env: env) }
                }
                .task {
                    // Automation entry (modal-free): run a pending command file on launch.
                    await HeadlessReinstall.checkPendingCommand(env: env)
                }
                .onChange(of: scenePhase) { phase in
                    switch phase {
                    case .active:
                        // Re-check on every foreground, not just cold launch — a daemon
                        // `uiopen -b` warm-foregrounds an already-running AppRetro without
                        // re-firing `.task`, so the command file would otherwise be missed.
                        Task { await HeadlessReinstall.checkPendingCommand(env: env) }
                    case .background:
                        // Lets a running reinstall know it should not return to Home.
                        HeadlessReinstall.noteDidEnterBackground()
                    default:
                        break
                    }
                }
        }
    }
}
