import ApplicationServices
import ServiceManagement
import SwiftUI

/// Startup behavior, plus what MacLock needs from the Mac and whether it has it.
struct GeneralSettingsView: View {
    var body: some View {
        Form {
            StartupSection()
            RequirementSections()
        }
        .formStyle(.grouped)
        .contentMargins(.leading, 12, for: .scrollContent)
        .frame(maxWidth: 760, alignment: .leading)
    }
}

/// Opens MacLock at login. macOS owns this setting (it's also in System Settings → Login Items),
/// so read its status instead of saving a copy that could go stale.
private struct StartupSection: View {
    @State private var status = SMAppService.mainApp.status
    @State private var errorMessage: String?

    var body: some View {
        Section("Startup") {
            Toggle(isOn: Binding(get: { status == .enabled }, set: { setEnabled($0) })) {
                Text("Launch MacLock at startup")
                Text("Opens in the menu bar when you log in to your Mac.")
            }
            if status == .requiresApproval {
                HStack {
                    Text("Turned off in System Settings. Allow MacLock under Login Items to use this.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                }
            } else if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red)
            }
        }
        .task {
            // It can be changed in System Settings while this tab is open.
            while !Task.isCancelled {
                status = SMAppService.mainApp.status
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            errorMessage = "Couldn't change this: \(error.localizedDescription)"
        }
        status = SMAppService.mainApp.status
    }
}

/// The permission checks, kept live. Shared by Settings → General and the setup guide.
struct RequirementSections: View {
    @Environment(SessionStore.self) private var store
    @State private var accessibility = AXIsProcessTrusted()
    @State private var shortcutsReady: Bool?

    var body: some View {
        Group {
            Section("Needed for a hard lock") {
                StatusRow(
                    title: "Background helper",
                    detail: "Owns the session, so quitting MacLock can't end it, and blocks websites.",
                    ok: store.helperStatus == .ready,
                    actionTitle: "Open Login Items"
                ) { store.openHelperSettings() }
                StatusRow(
                    title: "Accessibility",
                    detail: "Blocks the 🌐/fn + N shortcut and closes Notification Center instantly.",
                    ok: accessibility,
                    actionTitle: "Open Settings"
                ) { openAccessibility() }
            }
            Section("Optional") {
                StatusRow(
                    title: "Do Not Disturb shortcuts",
                    detail: "Shortcuts named \"\(FocusController.onShortcut)\" and \"\(FocusController.offShortcut)\" turn on Do Not Disturb during sessions.",
                    ok: shortcutsReady,
                    actionTitle: "Open Shortcuts"
                ) { openShortcuts() }
            }
        }
        .task {
            // Permissions can change while this tab is open.
            while !Task.isCancelled {
                accessibility = AXIsProcessTrusted()
                if store.helperStatus != .ready { store.checkHelper() }
                shortcutsReady = await FocusController.shortcutsInstalled()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func openAccessibility() {
        // Adds MacLock to the Accessibility list (and shows the system prompt) so it can be switched on.
        let prompt = "AXTrustedCheckOptionPrompt"   // kAXTrustedCheckOptionPrompt, which Swift 6 flags as mutable global state
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    private func openShortcuts() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Shortcuts.app"))
    }
}

private struct StatusRow: View {
    let title: String
    let detail: String
    /// nil = still checking.
    let ok: Bool?
    /// Shown only while something is missing.
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Group {
                switch ok {
                case true?: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case false?: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                case nil: ProgressView().controlSize(.small)
                }
            }
            .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if ok == false {
                Button(actionTitle, action: action)
            }
        }
    }
}
