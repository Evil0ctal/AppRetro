import SwiftUI

struct AccountView: View {
    @EnvironmentObject private var env: AppRetroEnvironment

    var body: some View {
        List {
            Section(header: Text("Active Apple ID")) {
                if let desc = env.account.activeAccountDescription() {
                    Text(desc).font(.callout)
                } else {
                    Text("No account signed in").foregroundColor(.secondary)
                }
                if let dsid = env.account.activeAccountDSID() {
                    HStack {
                        Text("DSID")
                        Spacer()
                        Text(dsid.stringValue)
                            .font(.system(.body, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                }
            }

            Section(header: Text("Switching accounts")) {
                Text("""
                AppRetro uses whichever Apple ID is signed in on this device. To use a different account, sign out in the system Settings → App Store, sign in with the other Apple ID (2FA is handled natively), then return here and pull to refresh.
                """)
                .font(.footnote)
                .foregroundColor(.secondary)
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationBarTitle("Account", displayMode: .inline)
    }
}
