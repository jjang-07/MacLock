import SwiftUI

struct MenuContent: View {
    @Environment(SessionStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if store.isActive {
                ActiveSessionView()
            } else if store.pending != nil {
                PendingStartView()
            } else {
                if store.helperStatus != .ready { HelperStatusView() }
                StartSessionView()
                    .disabled(store.helperStatus != .ready || store.isStarting)
            }

            StatsFooter()

            Divider()

            HStack {
                Button("Settings…") { openSettings() }
                Spacer()
                // No quitting your way out of a session.
                if !store.isActive {
                    Button("Quit") { NSApplication.shared.terminate(nil) }
                }
            }
        }
        .padding()
        .frame(width: 280)
        .onAppear { store.reloadStats() }
    }

    private func openSettings() {
        dismiss()   // close the popover
        openWindow(id: WindowID.settings)
        // Menu bar apps aren't active by default, so the window would open behind others.
        NSApp.activate()
    }
}

private struct StartSessionView: View {
    @Environment(SessionStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @AppStorage("customMinutes") private var customMinutes = 45
    /// A length picked but not yet confirmed.
    @State private var pendingMinutes: Int?

    private static var presets: [Int] {
        #if DEBUG
        [1, 25, 50, 90]   // 1-minute preset for testing
        #else
        [25, 50, 90]
        #endif
    }

    var body: some View {
        if let minutes = pendingMinutes {
            ConfirmStartView(minutes: minutes) {
                store.startAfterClosingApps(.duration(minutes * 60))
                pendingMinutes = nil
            } onCancel: {
                pendingMinutes = nil
            }
        } else {
            picker
        }
    }

    private var picker: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Start a focus session")
                .font(.headline)

            HStack {
                ForEach(Self.presets, id: \.self) { minutes in
                    Button("\(minutes)m") { pendingMinutes = minutes }
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)

            HStack {
                Stepper(value: $customMinutes, in: 5...480, step: 5) {
                    Text(Self.label(minutes: customMinutes))
                        .monospacedDigit()
                }
                Spacer()
                Button("Start") { pendingMinutes = customMinutes }
                    .buttonStyle(.borderedProminent)
            }

            if AIService.shared.isReady {
                Button {
                    openWindow(id: WindowID.plan)
                    NSApp.activate()
                } label: {
                    Label("Plan with AI…", systemImage: "sparkles")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Text("Once started, a session can't be stopped early.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    static func label(minutes: Int) -> String {
        minutes < 60 ? "\(minutes) min" : "\(minutes / 60)h \(minutes % 60)m"
    }
}

/// One last check before a session that can't be stopped.
private struct ConfirmStartView: View {
    @Environment(SessionStore.self) private var store
    let minutes: Int
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        let config = store.config
        let ends = Date().addingTimeInterval(TimeInterval(minutes * 60))
        VStack(alignment: .leading, spacing: 12) {
            Text("Lock in for \(StartSessionView.label(minutes: minutes))?")
                .font(.headline)
            VStack(alignment: .leading, spacing: 4) {
                Label("Notification Center", systemImage: "bell.slash")
                Label("\(config.apps.count) apps, \(config.websites.count) websites", systemImage: "nosign")
                Label("Until \(ends.formatted(date: .omitted, time: .shortened))", systemImage: "clock")
            }
            .font(.callout)
            let closing = store.appsToClose(for: .duration(minutes * 60)).compactMap(\.localizedName)
            if !closing.isEmpty {
                Label("Closes now: \(closing.joined(separator: ", ")). Each app will ask you to save first.", systemImage: "xmark.app")
                    .font(.callout)
            }
            Text("You can't end it early. If this is a misclick, you'll have \(Int(Session.undoWindow)) seconds to undo it.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(closing.isEmpty ? "Lock In" : "Close Apps & Lock In", action: onConfirm)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

/// Shown until the root helper is approved; sessions can't start without it.
private struct HelperStatusView: View {
    @Environment(SessionStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch store.helperStatus {
            case .needsApproval:
                Label("Allow MacLock's helper to start sessions", systemImage: "exclamationmark.shield")
                    .font(.callout.weight(.medium))
                Text("System Settings → General → Login Items & Extensions → turn on MacLock.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Open Login Items") { store.openHelperSettings() }
            case .unavailable(let reason):
                Label("MacLock's helper isn't available", systemImage: "exclamationmark.triangle")
                    .font(.callout.weight(.medium))
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Try Again") { store.checkHelper() }
            case .ready:
                EmptyView()
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.12), in: .rect(cornerRadius: 8))
    }
}

private struct ActiveSessionView: View {
    @Environment(SessionStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Locked in")
                .font(.headline)

            Text(Countdown.format(store.remaining))
                .font(.system(size: 40, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .animation(.default, value: Int(store.remaining))

            ProgressView(value: store.progress)

            HStack {
                if let session = store.session {
                    Text(session.source == .schedule
                         ? "Scheduled · ends at \(session.end.formatted(date: .omitted, time: .shortened))"
                         : "Ends at \(session.end.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                // Sessions can only get longer.
                Button("+15 min") { store.extend(by: .seconds(15 * 60)) }
                    .controlSize(.small)
            }

            if store.undoSecondsLeft > 0 {
                Button("Started by mistake? Undo (\(store.undoSecondsLeft)s)") { store.undo() }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
                    .monospacedDigit()
            }

            #if DEBUG
            Button("End session (debug only)", role: .destructive) { store.debugEnd() }
                .font(.caption)
            #endif
        }
    }
}

/// "Today: 2h 15m · 🔥 4-day streak"
private struct StatsFooter: View {
    @Environment(SessionStore.self) private var store

    var body: some View {
        let stats = store.stats
        HStack(spacing: 4) {
            Text("Today: \(FocusStats.format(stats.today))")
            if stats.currentStreak > 0 {
                Text("· 🔥 \(stats.currentStreak)-day streak")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .monospacedDigit()
    }
}

/// Waiting for apps to quit before the session starts (they may be asking to save).
struct PendingStartView: View {
    @Environment(SessionStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Closing apps before you lock in…").font(.headline)
            }
            if let pending = store.pending {
                Text("Waiting for \(pending.waitingFor.joined(separator: ", ")). If an app asks, save your work; the session starts as soon as they've all closed.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Cancel", role: .cancel) { store.cancelPending() }
                Spacer()
                Button("Lock In Anyway") { store.startPendingNow() }
                    .help("Start now. Apps still open are closed by force after 15 seconds.")
            }
        }
    }
}
