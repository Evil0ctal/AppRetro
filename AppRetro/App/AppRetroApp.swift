import SwiftUI

@main
struct AppRetroApp: App {
    @StateObject private var env = AppRetroEnvironment()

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
        }
    }
}
