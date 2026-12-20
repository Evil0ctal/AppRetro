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
        }
    }
}
