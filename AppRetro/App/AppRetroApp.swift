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
                    // Manual entry: appretro://reinstall?bundle=&version= (shows iOS confirm modal)
                    Task { await HeadlessReinstall.handle(url: url, env: env) }
                }
                .task {
                    // Automation entry (modal-free): run a pending command file on launch.
                    await HeadlessReinstall.checkPendingCommand(env: env)
                }
        }
    }
}
