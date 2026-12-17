import SwiftUI

/// Settings → AI: off by default, key in the Keychain, and a plain list of what would be sent.
struct AISettingsView: View {
    @State private var ai = AIService.shared
    @State private var keyField = ""
    @State private var testResult: String?
    @State private var testing = false

    var body: some View {
        @Bindable var ai = ai
        Form {
            Section {
                Toggle("Use AI features", isOn: $ai.enabled)
                Text("Off by default. When on, MacLock sends only what's listed below to the AI service, and only when you ask for a review or suggestions. The AI can suggest things; it can never end a session or loosen your rules.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Connection") {
                HStack {
                    if ai.hasKey {
                        Label("API key saved in your Keychain", systemImage: "key.fill")
                        Spacer()
                        Button("Remove", role: .destructive) { ai.removeKey(); testResult = nil }
                    } else {
                        SecureField("API key", text: $keyField)
                        Button("Save") {
                            if ai.saveKey(keyField) { keyField = "" }
                        }
                        .disabled(keyField.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                TextField("API address", text: $ai.settings.baseURL)
                TextField("Model", text: $ai.settings.model)
                TextField("Checker model", text: $ai.checkerModel)
                HStack {
                    Button(testing ? "Testing…" : "Test Connection") {
                        testing = true
                        Task {
                            testResult = await ai.testConnection()
                            testing = false
                        }
                    }
                    .disabled(!ai.hasKey || testing)
                    Button("Reset to Defaults") {
                        ai.settings = .defaults
                        ai.checkerModel = AIService.defaultCheckerModel
                    }
                    .disabled(ai.settings == .defaults && ai.checkerModel == AIService.defaultCheckerModel)
                }
                if let testResult {
                    Text(testResult)
                        .font(.caption)
                        .foregroundStyle(testResult.hasPrefix("✓") ? .green : .orange)
                        .textSelection(.enabled)
                }
            }

            Section("What gets sent") {
                SentRow(feature: "Weekly focus review", detail: "Your completed sessions (start and end times, length, whether a schedule started them) and counts of what the lock blocked: clock clicks, fn + N, and which blocked apps you tried to open.")
                SentRow(feature: "Plan a session", detail: "What you say you're working on, the names of your installed apps, your blocklist, a summary of recent session lengths, and your answers to its questions.")
                SentRow(feature: "Plan my week", detail: "Your calendar events for the next one to two weeks (times only, unless you allow titles below), a summary of when and how long you usually focus, and your schedules.")
                SentRow(feature: "Calendar agent", detail: "When a focus block was missed or now clashes with an event: the block's name and time, a few free time slots, a summary of when you usually focus, and the clashing event's title only if you allow titles below.")
                Toggle("Share calendar event titles with the planner and calendar agent", isOn: $ai.shareEventTitles)
                    .font(.callout)
                SentRow(feature: "Blocklist suggestions", detail: "Coming later: names of apps you use and for how long.")
                Text("Requests go to \(host). If that isn't Anthropic, that service also sees what's sent.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .contentMargins(.leading, 12, for: .scrollContent)
        .frame(maxWidth: 760, alignment: .leading)
    }

    private var host: String { URL(string: ai.settings.baseURL)?.host ?? ai.settings.baseURL }
}

private struct SentRow: View {
    let feature: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(feature)
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
    }
}
