import SwiftUI

struct AppListView: View {
    @EnvironmentObject private var env: AppRetroEnvironment
    @StateObject private var vm = AppListViewModel()
    @State private var hasAppeared = false
    @State private var activeSheet: ListSheet?

    enum ListSheet: Int, Identifiable {
        case link, backups, account, settings
        var id: Int { rawValue }
    }

    var body: some View {
        NavigationView {
            content
                .navigationBarTitle("AppRetro")
                .navigationBarItems(
                    leading: Button(action: { reload() }) {
                        Image(systemName: "arrow.clockwise")
                    },
                    trailing: trailingMenu
                )
                .onAppear {
                    guard !hasAppeared else { return }
                    hasAppeared = true
                    reload()
                }
                // NavigationLink inside a Menu does not navigate on iOS 15, so each
                // menu item opens its destination as a sheet instead.
                .sheet(item: $activeSheet) { sheet in
                    NavigationView {
                        sheetContent(sheet)
                            .navigationBarItems(leading: Button("Done") { activeSheet = nil })
                    }
                    .navigationViewStyle(StackNavigationViewStyle())
                    .environmentObject(env)
                }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    @ViewBuilder private func sheetContent(_ sheet: ListSheet) -> some View {
        switch sheet {
        case .link:     DownloadByLinkView()
        case .backups:  BackupListView()
        case .account:  AccountView()
        case .settings: SettingsView()
        }
    }

    private func reload() {
        Task { await vm.load(env: env) }
    }

    private var trailingMenu: some View {
        Menu {
            Button { activeSheet = .link } label: { Label("Install from Link…", systemImage: "link") }
            Button { activeSheet = .backups } label: { Label("Backups", systemImage: "clock.arrow.circlepath") }
            Button { activeSheet = .account } label: { Label("Account", systemImage: "person.crop.circle") }
            Button { activeSheet = .settings } label: { Label("Settings", systemImage: "gear") }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    @ViewBuilder private var content: some View {
        switch vm.state {
        case .idle, .loading:
            ProgressView("Loading installed apps…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let msg):
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 48))
                Text(msg).multilineTextAlignment(.center).padding(.horizontal, 32)
                Button("Retry") { reload() }
                    .buttonStyle(BorderedProminentButtonStyleCompat())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded:
            list
        }
    }

    private var list: some View {
        List {
            // Manual search bar — `.searchable` is iOS 15+
            Section {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    TextField("Search installed apps", text: $vm.searchText)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    if !vm.searchText.isEmpty {
                        Button(action: { vm.searchText = "" }) {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                        }
                    }
                }
            }

            if let desc = vm.accountDescription {
                Section(header: Text("Signed in as")) {
                    Label(desc, systemImage: "person.crop.circle")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }

            Section(header: Text("\(vm.filteredApps.count) apps")) {
                ForEach(vm.filteredApps) { app in
                    NavigationLink(destination: AppDetailView(app: app)) {
                        AppRow(app: app)
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
    }
}

struct AppRow: View {
    let app: InstalledApp

    var body: some View {
        HStack(spacing: 12) {
            iconView
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(app.localizedName).font(.body).lineLimit(1)
                Text(app.bundleIdentifier)
                    .font(.caption2).foregroundColor(.secondary).lineLimit(1)
                if let v = app.shortVersionString {
                    Text("Installed: \(v)")
                        .font(.caption2).foregroundColor(.secondary)
                }
            }
            Spacer()
            if !app.isAppStoreApp {
                Image(systemName: "questionmark.circle")
                    .foregroundColor(.orange)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private var iconView: some View {
        if let icon = app.icon {
            Image(uiImage: icon).resizable()
        } else {
            Image(systemName: "app")
                .resizable()
                .foregroundColor(.secondary)
                .padding(8)
                .background(Color.gray.opacity(0.1))
        }
    }
}

/// `.borderedProminent` button style is iOS 15+; fall back to a plain blue button.
struct BorderedProminentButtonStyleCompat: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(Color.accentColor.opacity(configuration.isPressed ? 0.6 : 1))
            .foregroundColor(.white)
            .clipShape(Capsule())
    }
}
