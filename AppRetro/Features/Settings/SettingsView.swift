import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var env: AppRetroEnvironment
    @State private var useBackup: Bool = true
    @State private var updateState: UpdateState = .idle

    enum UpdateState {
        case idle
        case checking
        case upToDate(String)
        case available(tag: String, url: URL)
        case failed(String)
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
    }

    var body: some View {
        List {
            Section(header: Text("Downgrade backups")) {
                Toggle("Keep local backup before downgrade", isOn: $useBackup)
                    .onChange(of: useBackup) { newValue in
                        var b = env.backups
                        b.useLocalBackup = newValue
                    }
                Text("When enabled, AppRetro records the external identifier of the currently-installed version before a downgrade, so you can revert with one tap from the Backups screen.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            Section(header: Text("About")) {
                settingRow("Version", value: appVersion)
                settingRow("Source", value: "github.com/Evil0ctal/AppRetro")

                Button(action: checkForUpdates) {
                    HStack {
                        Label("Check for Updates", systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        if case .checking = updateState { ProgressView() }
                    }
                }
                .disabled(isChecking)

                updateResultView
            }

            Section(header: Text("How it works")) {
                Text("""
                AppRetro resolves each installed App Store app to its track id, queries a version-history service for the list of past external identifiers, and uses Apple's private App Store purchase pipeline (ASDPurchaseManager) to re-download a specific version. iOS installs it in place, keeping the original App Store copy (no decryption). Requires TrollStore for the required entitlements.
                """)
                .font(.footnote)
                .foregroundColor(.secondary)
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationBarTitle("Settings", displayMode: .inline)
        .onAppear { useBackup = env.backups.useLocalBackup }
    }

    private var isChecking: Bool {
        if case .checking = updateState { return true }
        return false
    }

    @ViewBuilder private var updateResultView: some View {
        switch updateState {
        case .idle, .checking:
            EmptyView()
        case .upToDate(let v):
            Label("You're on the latest version (\(v)).", systemImage: "checkmark.circle")
                .font(.footnote).foregroundColor(.secondary)
        case .available(let tag, let url):
            VStack(alignment: .leading, spacing: 6) {
                Label("Update available: \(tag)", systemImage: "arrow.down.circle")
                    .font(.footnote).foregroundColor(.blue)
                Link("View release on GitHub", destination: url)
                    .font(.footnote)
            }
        case .failed(let msg):
            Label(msg, systemImage: "exclamationmark.triangle")
                .font(.footnote).foregroundColor(.red)
        }
    }

    private func checkForUpdates() {
        updateState = .checking
        let current = appVersion
        Task {
            do {
                let result = try await UpdateChecker.shared.checkForUpdate(currentVersion: current)
                await MainActor.run {
                    switch result {
                    case .upToDate(let c):
                        updateState = .upToDate(c)
                    case .updateAvailable(let tag, let releaseURL, _):
                        updateState = .available(tag: tag, url: releaseURL)
                    }
                }
            } catch {
                await MainActor.run {
                    updateState = .failed(error.localizedDescription)
                }
            }
        }
    }

    private func settingRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundColor(.secondary)
        }
    }
}
