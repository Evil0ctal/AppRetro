import Foundation
import SwiftUI
import os.log

@MainActor
final class AppListViewModel: ObservableObject {
    enum State {
        case idle
        case loading
        case loaded([InstalledApp])
        case failed(String)
    }

    @Published var state: State = .idle
    @Published var searchText: String = ""
    @Published var accountDescription: String?

    private let log = Logger(subsystem: "org.evil0ctal.appretro", category: "AppListVM")

    func load(env: AppRetroEnvironment) async {
        state = .loading
        do {
            let apps = try await env.installedApps.fetchInstalledApps()
            state = .loaded(apps)
        } catch {
            log.error("Load failed: \(error.localizedDescription, privacy: .public)")
            state = .failed(error.localizedDescription)
        }
        accountDescription = env.account.activeAccountDescription()
    }

    var filteredApps: [InstalledApp] {
        guard case .loaded(let all) = state else { return [] }
        let q = searchText.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.localizedName.localizedCaseInsensitiveContains(q)
                || $0.bundleIdentifier.localizedCaseInsensitiveContains(q)
        }
    }
}
