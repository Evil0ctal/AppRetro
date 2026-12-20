import SwiftUI
import os.log

/// "Install anything" entry point. Takes an App Store URL (or a bare
/// numeric id), resolves the trackId, fetches the version history, and
/// presents the version picker. Lets users install apps that aren't on
/// their device yet.
struct DownloadByLinkView: View {
    @EnvironmentObject private var env: AppRetroEnvironment
    @Environment(\.presentationMode) private var presentationMode

    @State private var input: String = ""
    @State private var state: ViewState = .idle
    @State private var versions: [AppVersion] = []
    @State private var trackId: Int64?
    @State private var showingPicker = false
    @State private var purchaseState: PurchaseState = .idle

    enum ViewState {
        case idle
        case resolving
        case fetchingHistory
        case failed(String)
    }

    enum PurchaseState: Equatable {
        case idle
        case running
        case done
        case failed(String)
    }

    private let log = Logger(subsystem: "org.evil0ctal.appretro", category: "DownloadByLink")

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("App Store URL or ID"), footer: urlFooter) {
                    TextField("https://apps.apple.com/.../id1234567890", text: $input)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .keyboardType(.URL)
                }

                Section {
                    Button(action: resolve) {
                        HStack {
                            if case .resolving = state {
                                ProgressView()
                            } else if case .fetchingHistory = state {
                                ProgressView()
                            }
                            Text(buttonTitle).frame(maxWidth: .infinity)
                        }
                    }
                    .disabled(disableButton)
                }

                if case .failed(let message) = state {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .foregroundColor(.red)
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationBarTitle("Install from Link", displayMode: .inline)
            .navigationBarItems(trailing: Button("Cancel") {
                presentationMode.wrappedValue.dismiss()
            })
            .sheet(isPresented: $showingPicker) {
                VersionPickerView(
                    versions: versions,
                    currentExternalIdentifier: nil,
                    onPick: { extId in
                        guard let track = trackId else { return }
                        Task { await runPurchase(trackId: track, extId: extId) }
                    }
                )
                .environmentObject(env)
            }
            .alert(isPresented: isPurchaseAlertBinding) {
                Alert(
                    title: Text("Purchase result"),
                    message: Text(purchaseAlertText),
                    dismissButton: .default(Text("OK")) { purchaseState = .idle }
                )
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var urlFooter: some View {
        Text("Paste any apps.apple.com link, or just the numeric id after \"id\".")
            .font(.caption)
    }

    private var buttonTitle: String {
        switch state {
        case .idle, .failed:         return "Find versions"
        case .resolving:             return "Resolving…"
        case .fetchingHistory:       return "Fetching history…"
        }
    }

    private var disableButton: Bool {
        if extractedId == nil { return true }
        switch state {
        case .resolving, .fetchingHistory: return true
        default: return false
        }
    }

    /// Accepts:
    ///   - `https://apps.apple.com/<region>/app/<slug>/id1234567890`
    ///   - `https://apps.apple.com/app/id1234567890?...`
    ///   - `1234567890`  (bare id)
    private var extractedId: Int64? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let direct = Int64(trimmed) { return direct }
        // Find the `id` segment followed by digits
        guard let range = trimmed.range(of: #"id(\d+)"#, options: .regularExpression) else {
            return nil
        }
        let segment = trimmed[range].dropFirst(2)
        return Int64(segment)
    }

    private func resolve() {
        guard let id = extractedId else { return }
        trackId = id
        state = .fetchingHistory
        Task {
            do {
                versions = try await env.history.fetchHistory(trackId: id)
                state = .idle
                showingPicker = true
            } catch {
                log.error("History fetch failed: \(error.localizedDescription, privacy: .public)")
                state = .failed(error.localizedDescription)
            }
        }
    }

    private func runPurchase(trackId: Int64, extId: Int64) async {
        purchaseState = .running
        do {
            try await env.purchase.downgrade(
                trackId: trackId,
                externalIdentifier: extId,
                accountDSID: env.account.activeAccountDSID()
            )
            purchaseState = .done
        } catch {
            purchaseState = .failed(error.localizedDescription)
        }
    }

    // MARK: - Alert binding

    private var isPurchaseAlertBinding: Binding<Bool> {
        Binding(
            get: {
                switch purchaseState {
                case .done, .failed: return true
                default: return false
                }
            },
            set: { _ in }
        )
    }

    private var purchaseAlertText: String {
        switch purchaseState {
        case .done:  return "Purchase dispatched. The App Store should begin downloading shortly."
        case .failed(let m): return m
        default: return ""
        }
    }
}
