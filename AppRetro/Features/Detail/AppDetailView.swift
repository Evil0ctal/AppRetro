import SwiftUI

struct AppDetailView: View {
    let app: InstalledApp
    @EnvironmentObject private var env: AppRetroEnvironment
    @StateObject private var vm = AppDetailViewModel()
    @State private var hasAppeared = false

    var body: some View {
        List {
            headerSection
            statusSection
            if case .ready = vm.loadState {
                actionSection
            }
        }
        .listStyle(InsetGroupedListStyle())
        .refreshable { await vm.load(for: app, env: env, forceRefresh: true) }
        .navigationBarTitle(app.localizedName, displayMode: .inline)
        .onAppear {
            guard !hasAppeared else { return }
            hasAppeared = true
            Task { await vm.load(for: app, env: env) }
        }
        // Modal version picker
        .sheet(isPresented: $vm.showingPicker) {
            VersionPickerView(
                versions: vm.versions,
                currentExternalIdentifier: app.currentExternalIdentifier,
                onPick: { extId in
                    Task { await vm.downgrade(for: app, to: extId, env: env) }
                }
            )
            .environmentObject(env)
        }
        // Progress alert while the purchase request is in-flight
        .alert(isPresented: isProgressBinding) {
            Alert(
                title: Text("Dispatching purchase"),
                message: Text("Please wait…"),
                dismissButton: nil
            )
        }
        // Result alert on completion or failure
        .alert(isPresented: isResultBinding) {
            Alert(
                title: Text(vm.purchaseState == .done ? "Download started" : "Purchase failed"),
                message: Text(purchaseResultText),
                dismissButton: .default(Text("OK")) { vm.purchaseState = .idle }
            )
        }
    }

    // MARK: - Sections

    @ViewBuilder private var headerSection: some View {
        Section {
            HStack(spacing: 12) {
                if let icon = app.icon {
                    Image(uiImage: icon).resizable()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.localizedName).font(.headline)
                    Text(app.bundleIdentifier).font(.caption).foregroundColor(.secondary)
                    if let v = app.shortVersionString {
                        Text("Current version: \(v)").font(.caption2).foregroundColor(.secondary)
                    }
                }
                Spacer()
            }
        }
    }

    @ViewBuilder private var statusSection: some View {
        switch vm.loadState {
        case .idle, .lookingUp:
            Section { label("Looking up on the App Store…", systemImage: "magnifyingglass") }
        case .fetchingHistory:
            Section { label("Fetching version history…", systemImage: "clock.arrow.circlepath") }
        case .failed(let msg):
            Section {
                label(msg, systemImage: "exclamationmark.triangle", tint: .red)
                Button("Retry") { Task { await vm.load(for: app, env: env) } }
            }
        case .ready:
            if let itunes = vm.iTunesApp {
                Section(header: Text("App Store")) {
                    row("Track ID", value: String(itunes.trackId), mono: true)
                    if let sf = vm.storefront {
                        row("Storefront", value: sf.uppercased())
                    }
                    row("Latest on Store", value: itunes.version)
                    if let size = itunes.fileSizeBytes, let s = Int(size) {
                        row("Size", value: ByteCountFormatter.string(fromByteCount: Int64(s), countStyle: .file))
                    }
                }
            }
        }
    }

    @ViewBuilder private var actionSection: some View {
        Section(header: Text("Actions")) {
            Button(action: { Task { await vm.reinstallCurrent(for: app, env: env) } }) {
                Label("Reinstall current version", systemImage: "arrow.down.circle")
            }

            Button(action: { vm.showingPicker = true }) {
                Label("Pick version to install… (\(vm.versions.count) available)",
                      systemImage: "square.stack.3d.down.right")
            }
            .disabled(vm.versions.isEmpty)

            if vm.versions.isEmpty {
                Text("No historical versions found. The upstream service may not have records for this app.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Helpers

    private func label(_ text: String, systemImage: String, tint: Color = .secondary) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).foregroundColor(tint)
            Text(text).font(.callout)
        }
    }

    private func row(_ title: String, value: String, mono: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            if mono {
                Text(value).font(.system(.caption, design: .monospaced)).foregroundColor(.secondary)
            } else {
                Text(value).foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Alert bindings

    private var isProgressBinding: Binding<Bool> {
        Binding(
            get: { vm.purchaseState == .running },
            set: { _ in }
        )
    }

    private var isResultBinding: Binding<Bool> {
        Binding(
            get: {
                switch vm.purchaseState {
                case .done, .failed: return true
                default: return false
                }
            },
            set: { _ in }
        )
    }

    private var purchaseResultText: String {
        switch vm.purchaseState {
        case .done:
            return "The App Store should begin downloading the selected version shortly. Watch the Home Screen for the icon to flip to a progress indicator."
        case .failed(let m):
            return m
        default:
            return ""
        }
    }
}

// Convenience for equality on the enum
extension AppDetailViewModel.PurchaseState: Equatable {
    static func == (lhs: AppDetailViewModel.PurchaseState, rhs: AppDetailViewModel.PurchaseState) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle), (.running, .running), (.done, .done): return true
        case (.failed(let a), .failed(let b)): return a == b
        default: return false
        }
    }
}
