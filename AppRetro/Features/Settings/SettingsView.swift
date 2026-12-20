import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var env: AppRetroEnvironment
    @State private var useBackup: Bool = true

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
                settingRow("Version", value: "2.0")
                settingRow("Source", value: "github.com/Evil0ctal/AppRetro")
            }

            Section(header: Text("How it works")) {
                Text("""
                AppRetro resolves each installed App Store app to its track id, queries a version-history service for the list of past external identifiers, and uses Apple's private purchase pipeline (ASDPurchaseManager / SKUIItemStateCenter) to re-"purchase" a specific past version. The server delivers a signed IPA, and iOS installs it in place. Requires TrollStore for the required entitlements.
                """)
                .font(.footnote)
                .foregroundColor(.secondary)
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationBarTitle("Settings", displayMode: .inline)
        .onAppear { useBackup = env.backups.useLocalBackup }
    }

    private func settingRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundColor(.secondary)
        }
    }
}
