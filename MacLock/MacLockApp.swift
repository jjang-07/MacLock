import os
import SwiftUI

@main
struct MacLockApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    /// The menu bar label only refreshes reliably for state SwiftUI owns, so hand it the store
    /// through @State. `App.init` can run more than once, but `.shared` is always the same instance.
    @State private var store = SessionStore.shared

    var body: some Scene {
        MenuBarExtra {
            MenuContent()
                .environment(store)
        } label: {
            MenuBarLabel(store: store)
        }
        .menuBarExtraStyle(.window)

        // A plain Window instead of a Settings scene: SettingsLink is unreliable in LSUIElement apps.
        Window("MacLock Settings", id: WindowID.settings) {
            SettingsView()
        }
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)

        Window("Plan a Session", id: WindowID.plan) {
            PlanSessionView()
        }
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)

        Window("Plan My Week", id: WindowID.weekPlan) {
            WeekPlanView()
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)

        Window("Set Up MacLock", id: WindowID.setup) {
            SetupView()
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
    }
}

/// Starts app-lifetime work. SwiftUI may call `App.init` more than once, so nothing with side
/// effects (like connecting to the daemon or showing overlays) may happen there.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: SessionStore { .shared }

    func applicationDidFinishLaunching(_ notification: Notification) {
        store.connect()
        ReviewStore.shared.startScheduler()
        CalendarAgentModel.shared.start()
        #if DEBUG
        // `open MacLock.app --args -start-seconds 60` starts a session at launch, for testing.
        let seconds = UserDefaults.standard.integer(forKey: "start-seconds")
        if seconds > 0 { store.start(duration: .seconds(seconds)) }
        // `--args -start-seconds 120 -undo-after 3`: tries to undo the session N seconds after start.
        let undoAfter = UserDefaults.standard.integer(forKey: "undo-after")
        if undoAfter > 0 {
            Task {
                try? await Task.sleep(for: .seconds(undoAfter))
                let before = store.undoSecondsLeft
                let undone = await store.debugRequestUndo()
                Logger(subsystem: MacLockID.app, category: "Debug").notice("Undo at \(undoAfter)s (app saw \(before)s left): \(undone ? "undone" : "refused", privacy: .public)")
            }
        }
        // `--args -close-then-plan-file /path/plan.json`: like "Close Apps & Lock In" in the plan window.
        if let path = UserDefaults.standard.string(forKey: "close-then-plan-file"),
           let data = FileManager.default.contents(atPath: path),
           let plan = try? JSONDecoder().decode(SessionPlan.self, from: data) {
            Task {
                try? await Task.sleep(for: .seconds(2))   // let the first config sync land
                store.startAfterClosingApps(.plan(plan))
            }
        }
        // `--args -plan-file /path/plan.json`: starts a session from a SessionPlan, as "Plan with AI" would.
        if let path = UserDefaults.standard.string(forKey: "plan-file"),
           let data = FileManager.default.contents(atPath: path),
           let plan = try? JSONDecoder().decode(SessionPlan.self, from: data) {
            store.start(plan: plan)
        }
        // `--args -debug-end-after 40`: ends the session after N seconds (debug builds only).
        let endAfter = UserDefaults.standard.integer(forKey: "debug-end-after")
        if endAfter > 0 {
            Task {
                try? await Task.sleep(for: .seconds(endAfter))
                store.debugEnd()
            }
        }
        // `--args -calendar-test YES`: asks for calendar access and logs how many events are in the next week.
        if UserDefaults.standard.bool(forKey: "calendar-test") {
            Task {
                let ok = await CalendarAccess.shared.requestAccess()
                let events = CalendarAccess.shared.events(from: .now, to: .now.addingTimeInterval(7 * 86400), includeTitles: false)
                Logger(subsystem: MacLockID.app, category: "Debug").notice("Calendar access: \(ok), events next 7 days: \(events.count), all-day: \(events.filter(\.isAllDay).count)")
            }
        }
        // `--args -ai-intent "write my essay"` / `-ai-weekplan "exam Thursday"`: run an agent and log its proposal.
        if let task = UserDefaults.standard.string(forKey: "ai-intent") {
            // `-ai-allowlist YES` plans in website allowlist mode.
            let mode: SessionPlan.WebsiteMode = UserDefaults.standard.bool(forKey: "ai-allowlist") ? .allowlist : .blocklist
            Task { await DebugAgentRuns.intent(task: task, websiteMode: mode) }
        }
        if let goal = UserDefaults.standard.string(forKey: "ai-weekplan") {
            Task { await DebugAgentRuns.weekPlan(goal: goal) }
        }
        // `--args -extend-seconds 900`: extends the running session (the "+15 min" button).
        let extendBy = UserDefaults.standard.integer(forKey: "extend-seconds")
        if extendBy > 0 {
            Task {
                try? await Task.sleep(for: .seconds(3))
                store.extend(by: .seconds(extendBy))
            }
        }
        // `--args -ai-test YES`: runs Settings → AI → Test Connection and logs the result.
        if UserDefaults.standard.bool(forKey: "ai-test") {
            Task {
                let result = await AIService.shared.testConnection()
                Logger(subsystem: MacLockID.app, category: "Debug").notice("AI test: \(result, privacy: .public)")
            }
        }
        // `--args -ai-review YES`: writes a weekly review now and logs the outcome.
        if UserDefaults.standard.bool(forKey: "ai-review") {
            Task {
                await ReviewStore.shared.write()
                let r = ReviewStore.shared
                Logger(subsystem: MacLockID.app, category: "Debug")
                    .notice("AI review: \(r.latest?.headline ?? "none", privacy: .public) / error: \(r.lastError ?? "none", privacy: .public)")
            }
        }
        // `--args -test-schedule-in 2 -test-schedule-length 3`: adds a schedule for today starting
        // in 2 minutes and lasting 3. `--args -remove-schedules YES`: tries to delete all schedules.
        let defaults = UserDefaults.standard
        let startIn = defaults.integer(forKey: "test-schedule-in")
        let removeAll = defaults.bool(forKey: "remove-schedules")
        if startIn > 0 || removeAll {
            Task {
                // Wait for the first sync so we edit the daemon's real config.
                try? await Task.sleep(for: .seconds(2))
                var config = store.config
                if removeAll {
                    config.schedules = []
                } else {
                    let now = Calendar.current.dateComponents([.hour, .minute, .weekday], from: .now)
                    let start = ((now.hour ?? 0) * 60 + (now.minute ?? 0) + startIn) % (24 * 60)
                    let length = max(1, defaults.integer(forKey: "test-schedule-length"))
                    config.schedules.append(Schedule(name: "Test", weekdays: [now.weekday ?? 1],
                                                     start: start, end: (start + length) % (24 * 60)))
                }
                let refusal = await store.updateConfig(config)
                Logger(subsystem: MacLockID.app, category: "Debug")
                    .notice("Test config change: \(refusal ?? "accepted", privacy: .public)")
            }
        }
        #endif
    }
}

enum WindowID {
    static let settings = "settings"
    static let setup = "setup"
    static let plan = "plan"
    static let weekPlan = "weekPlan"
}

/// Lock icon when idle; filled lock plus countdown during a session.
private struct MenuBarLabel: View {
    let store: SessionStore
    @Environment(\.openWindow) private var openWindow
    @AppStorage(SetupView.doneKey) private var setupDone = false

    var body: some View {
        Group {
            if store.isActive {
                Image(systemName: "lock.fill")
                Text(Countdown.format(store.remaining))
                    .monospacedDigit()
            } else if store.helperStatus == .ready {
                Image(systemName: "lock.open")
            } else {
                // Sessions can't start until the helper is allowed.
                Image(systemName: "lock.trianglebadge.exclamationmark")
            }
        }
        // The label exists from launch, so it's the place to open the first-launch guide.
        .task {
            guard !setupDone, !store.isActive else { return }
            openWindow(id: WindowID.setup)
            NSApp.activate()
        }
    }
}
