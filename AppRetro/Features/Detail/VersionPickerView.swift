import SwiftUI

/// Modal version picker. Presented from `AppDetailView` and
/// `DownloadByLinkView`. Lets the user search the history list, or
/// bypass the service entirely by typing a version id manually.
struct VersionPickerView: View {
    let versions: [AppVersion]
    let currentExternalIdentifier: Int64?
    let onPick: (Int64) -> Void

    @Environment(\.presentationMode) private var presentationMode
    @State private var query: String = ""
    @State private var showingManual = false
    @State private var manualInput = ""

    private var filtered: [AppVersion] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return versions }
        return versions.filter {
            $0.bundleVersion.lowercased().contains(q)
                || String($0.externalIdentifier).contains(q)
        }
    }

    var body: some View {
        NavigationView {
            List {
                Section {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                        TextField("Search versions", text: $query)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                        if !query.isEmpty {
                            Button(action: { query = "" }) {
                                Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                            }
                        }
                    }
                }

                Section {
                    Button(action: { showingManual = true }) {
                        Label("Enter version id manually", systemImage: "square.and.pencil")
                    }
                }

                Section(header: pickerHeader) {
                    ForEach(filtered) { v in
                        Button(action: { pick(v.externalIdentifier) }) {
                            VersionRow(
                                version: v,
                                isCurrent: v.externalIdentifier == currentExternalIdentifier
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationBarTitle("Select Version", displayMode: .inline)
            .navigationBarItems(trailing: Button("Cancel") {
                presentationMode.wrappedValue.dismiss()
            })
            // Manual entry as a sheet — SwiftUI on iOS 14/15 lacks `.alert`
            // with a TextField, so the sheet works everywhere.
            .sheet(isPresented: $showingManual) {
                ManualVersionEntrySheet(input: $manualInput, onSubmit: { id in
                    if let parsed = Int64(id) { pick(parsed) }
                })
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    @ViewBuilder private var pickerHeader: some View {
        if query.isEmpty {
            Text("\(versions.count) version\(versions.count == 1 ? "" : "s") available")
        } else {
            Text("\(filtered.count) of \(versions.count) matching")
        }
    }

    private func pick(_ externalIdentifier: Int64) {
        presentationMode.wrappedValue.dismiss()
        // Small delay so the sheet finishes animating out before we start
        // the purchase flow on the presenter.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            onPick(externalIdentifier)
        }
    }
}

struct ManualVersionEntrySheet: View {
    @Binding var input: String
    let onSubmit: (String) -> Void

    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("appExtVrsId"), footer: footer) {
                    TextField("e.g. 843318072", text: $input)
                        .keyboardType(.numberPad)
                }
            }
            .navigationBarTitle("Enter Version", displayMode: .inline)
            .navigationBarItems(
                leading: Button("Cancel") { presentationMode.wrappedValue.dismiss() },
                trailing: Button("Install") {
                    presentationMode.wrappedValue.dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        onSubmit(input)
                    }
                }.disabled(Int64(input) == nil)
            )
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var footer: some View {
        Text("appExtVrsId is a numeric identifier that uniquely names a version Apple's servers have signed. Use this when the version history service doesn't list what you want.")
            .font(.caption)
    }
}

struct VersionRow: View {
    let version: AppVersion
    let isCurrent: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(version.bundleVersion).font(.body)
                    if isCurrent {
                        Text("Current")
                            .font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.15))
                            .foregroundColor(.accentColor)
                            .clipShape(Capsule())
                    }
                }
                if let date = version.createdAt {
                    Text(date).font(.caption2).foregroundColor(.secondary)
                }
                Text("ext id: \(version.externalIdentifier)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(Color.secondary.opacity(0.7))
            }
            Spacer()
            Image(systemName: isCurrent ? "checkmark.circle.fill" : "arrow.down.circle")
                .foregroundColor(isCurrent ? .secondary : .accentColor)
        }
    }
}
