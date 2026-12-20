import SwiftUI

struct BackupListView: View {
    @EnvironmentObject private var env: AppRetroEnvironment
    @State private var backups: [DowngradeBackup] = []
    @State private var restoring: String?
    @State private var errorMessage: String?

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        return df
    }()

    var body: some View {
        List {
            if backups.isEmpty {
                Section {
                    Text("No backups yet. Backups are created automatically before each downgrade when enabled in Settings.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            } else {
                ForEach(backups, id: \.bundleIdentifier) { backup in
                    Section {
                        row("App", value: backup.bundleIdentifier)
                        row("Original version", value: backup.originalBundleVersion)
                        row("Captured", value: Self.dateFormatter.string(from: backup.createdAt))
                        Button(action: { Task { await restore(backup) } }) {
                            if restoring == backup.bundleIdentifier {
                                ProgressView()
                            } else {
                                Text("Revert to this version")
                            }
                        }
                        .disabled(restoring != nil)
                        Button(action: {
                            env.backups.removeBackup(for: backup.bundleIdentifier)
                            reload()
                        }) {
                            Text("Remove entry").foregroundColor(.red)
                        }
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationBarTitle("Backups", displayMode: .inline)
        .onAppear { reload() }
        .alert(isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Alert(title: Text("Restore failed"),
                  message: Text(errorMessage ?? ""),
                  dismissButton: .default(Text("OK")))
        }
    }

    private func row(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle)
        }
    }

    private func reload() {
        backups = env.backups.allBackups()
    }

    private func restore(_ backup: DowngradeBackup) async {
        restoring = backup.bundleIdentifier
        defer { restoring = nil }
        do {
            try await env.purchase.downgrade(
                trackId: backup.trackId,
                externalIdentifier: backup.originalExternalIdentifier,
                accountDSID: env.account.activeAccountDSID()
            )
            env.backups.removeBackup(for: backup.bundleIdentifier)
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
