import SwiftUI

/// First-launch guide: what to allow, and what to expect. Opens once on its own; Settings →
/// General has the same checks afterwards.
struct SetupView: View {
    @Environment(\.dismissWindow) private var dismissWindow
    @AppStorage(SetupView.doneKey) private var setupDone = false
    @State private var store = SessionStore.shared

    static let doneKey = "setupDone"

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Label("Set up MacLock", systemImage: "lock.fill")
                    .font(.title2.weight(.semibold))
                Text("Sessions can't be stopped early, so it's worth checking these once before your first one.")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding([.horizontal, .top], 24)

            Form {
                RequirementSections()
                Section("Good to know") {
                    Tip(symbol: "globe",
                        text: "Websites you add in the middle of a session may keep loading in a tab that's already open. Quit and reopen the browser, or add sites before you start.")
                    Tip(symbol: "iphone",
                        text: "There's no way out of a session on this Mac. Keep your phone nearby for anything urgent.")
                    Tip(symbol: "menubar.rectangle",
                        text: "Using a menu bar manager like Ice or Bartender? Keep MacLock visible so you can see the countdown.")
                }
            }
            .formStyle(.grouped)

            HStack {
                Text(store.helperStatus == .ready ? "You're ready." : "The background helper is required to start a session.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done") {
                    setupDone = true
                    dismissWindow(id: WindowID.setup)
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding([.horizontal, .bottom], 24)
            .padding(.top, 8)
        }
        .frame(width: 560, height: 600)
        .environment(store)
    }
}

private struct Tip: View {
    let symbol: String
    let text: String

    var body: some View {
        Label {
            Text(text).font(.callout)
        } icon: {
            Image(systemName: symbol).foregroundStyle(.secondary)
        }
    }
}
