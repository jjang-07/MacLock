import AppKit
import EventKit
import Foundation
import Observation
import UserNotifications

/// Runs the calendar agent (`CalendarAgent`) in the app: checks when the calendar changes, when
/// the Mac wakes, and every 10 minutes; turns what it finds into suggestions the user accepts or
/// skips, from a notification or the menu bar. Nothing moves without the user's OK.
@Observable
final class CalendarAgentModel {
    static let shared = CalendarAgentModel()

    private let defaults = UserDefaults.standard
    var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: "calendar.agent")
            if enabled { Task { await requestNotifications(); await check() } } else { suggestions = [] }
        }
    }
    private(set) var suggestions: [AgentSuggestion] = []
    private(set) var lastChecked: Date?
    private(set) var isChecking = false

    /// Issues the user already moved or skipped, so they're never raised again.
    private var handled: Set<String> { didSet { defaults.set(Array(handled.suffix(200)), forKey: "calendar.agentHandled") } }
    private var observers: [NSObjectProtocol] = []
    private var timer: Task<Void, Never>?
    private var pendingCheck: Task<Void, Never>?
    private let notifications = AgentNotificationHandler()

    private init() {
        enabled = defaults.bool(forKey: "calendar.agent")
        handled = Set(defaults.stringArray(forKey: "calendar.agentHandled") ?? [])
    }

    /// Call once at launch.
    func start() {
        UNUserNotificationCenter.current().delegate = notifications
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: AgentNotificationHandler.category, actions: [
                UNNotificationAction(identifier: AgentNotificationHandler.move, title: "Move It"),
                UNNotificationAction(identifier: AgentNotificationHandler.skip, title: "Skip"),
            ], intentIdentifiers: []),
        ])
        observers.append(NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: CalendarAccess.shared.store,
                                                                queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleCheck(after: 5) }   // edits often arrive in bursts
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil,
                                                                           queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleCheck(after: 30) }   // give calendars a moment to sync
        })
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            while !Task.isCancelled {
                await self?.check()
                try? await Task.sleep(for: .seconds(600))
            }
        }
    }

    private func scheduleCheck(after seconds: Double) {
        pendingCheck?.cancel()
        pendingCheck = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            await self?.check()
        }
    }

    /// Looks for missed and clashing blocks and suggests new times for any that are new.
    func check() async {
        guard enabled, CalendarAccess.shared.isAuthorized, !isChecking else { return }
        isChecking = true
        defer { isChecking = false; lastChecked = Date() }

        let now = Date()
        let store = SessionStore.shared
        let schedules = store.config.schedules
        let access = CalendarAccess.shared
        let events = access.events(from: now.addingTimeInterval(-2 * 86400), to: now.addingTimeInterval(9 * 86400), includeTitles: true)
        let records = (try? Data(contentsOf: DaemonPaths.statsFile)).map(FocusRecord.parseLog) ?? []
        let issues = CalendarAgent.issues(schedules: schedules, events: events, records: records, session: store.session, now: now)
            .filter { !handled.contains($0.id) }

        // Drop suggestions whose problem went away (the event was moved, the block deleted…).
        suggestions.removeAll { s in !issues.contains { $0.id == s.id } || (s.newWindow.map { $0.start < now.addingTimeInterval(Schedule.lockLead) } ?? false) }

        let ai = AIService.shared
        var send: IntentAgent.Send?
        if ai.isReady {
            let model = ai.checkerModel
            send = { _, system, messages, tools, schema in
                try await ai.send(system: system, messages, maxTokens: 1000, schema: schema, tools: tools, model: model)
            }
        }
        let focus = FocusPatterns.summary(records: records, now: now)
        for issue in issues where !suggestions.contains(where: { $0.id == issue.id }) {
            let slots = CalendarAgent.freeSlots(minutes: issue.minutes, events: events, schedules: schedules,
                                                excluding: issue.schedule.date != nil ? issue.schedule.id : nil, after: now)
            // Titles go to the AI only if the user allowed it; the user's own notification can show them.
            var forAI = issue
            if !ai.shareEventTitles, case .conflict = issue.kind { forAI.kind = .conflict(event: nil) }
            var suggestion = await CalendarAgent.suggest(for: forAI, slots: slots, focus: focus, send: send)
            suggestion.issue = issue
            suggestions.append(suggestion)
            notify(suggestion)
        }
    }

    // MARK: Acting on a suggestion

    /// Moves the block to the suggested time. Returns an error message if MacLock's helper refused.
    @discardableResult
    func accept(_ id: String) async -> String? {
        guard let suggestion = suggestions.first(where: { $0.id == id }), let window = suggestion.newWindow else { return nil }
        let old = suggestion.issue.schedule
        let calendar = Calendar.current
        let startMinute = calendar.component(.hour, from: window.start) * 60 + calendar.component(.minute, from: window.start)
        let weeklyMakeUp = old.date == nil
        let new = Schedule(name: weeklyMakeUp ? "\(old.name) (make-up)" : old.name, weekdays: [],
                           start: startMinute, end: (startMinute + Int(window.duration / 60)) % (24 * 60),
                           date: Schedule.dayString(window.start, calendar: calendar))
        var config = SessionStore.shared.config
        // A one-time block moves; a missed weekly block keeps its other weeks and gets a one-time make-up.
        if !weeklyMakeUp { config.schedules.removeAll { $0.id == old.id } }
        config.schedules.append(new)
        if let refusal = await SessionStore.shared.updateConfig(config) { return refusal }
        CalendarSync.shared.blockMoved(from: old, to: new, window: window)
        resolve(id)
        return nil
    }

    func skip(_ id: String) { resolve(id) }

    private func resolve(_ id: String) {
        handled.insert(id)
        suggestions.removeAll { $0.id == id }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
    }

    // MARK: Notifications

    private func requestNotifications() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    private func notify(_ s: AgentSuggestion) {
        let content = UNMutableNotificationContent()
        content.title = Self.headline(s.issue)
        if let window = s.newWindow {
            content.body = "Move it to \(Self.describe(window))? \(s.reason)"
            content.categoryIdentifier = AgentNotificationHandler.category
        } else {
            content.body = s.reason
        }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: s.id, content: content, trigger: nil))
    }

    static func headline(_ issue: AgentIssue) -> String {
        let when = describe(issue.window)
        return switch issue.kind {
        case .missed: "Missed: \(issue.schedule.name), \(when)"
        case .conflict(let event): "\(event ?? "An event") now overlaps \(issue.schedule.name), \(when)"
        }
    }

    static func describe(_ window: DateInterval) -> String {
        let day = Calendar.current.isDateInToday(window.start) ? "today"
            : Calendar.current.isDateInTomorrow(window.start) ? "tomorrow"
            : window.start.formatted(.dateTime.weekday(.wide))
        return "\(day) \(window.start.formatted(date: .omitted, time: .shortened))–\(window.end.formatted(date: .omitted, time: .shortened))"
    }
}

/// Handles the Move It / Skip buttons on the agent's notifications.
final class AgentNotificationHandler: NSObject, UNUserNotificationCenterDelegate {
    nonisolated static let category = "maclock.agent"
    nonisolated static let move = "maclock.agent.move"
    nonisolated static let skip = "maclock.agent.skip"

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let id = response.notification.request.identifier
        let action = response.actionIdentifier
        await MainActor.run {
            switch action {
            case Self.move: Task { await CalendarAgentModel.shared.accept(id) }
            case Self.skip: CalendarAgentModel.shared.skip(id)
            default: break   // clicking the notification itself: the suggestion waits in the menu bar
            }
        }
    }

    /// Show the banner even though MacLock is a menu bar app that's always "running".
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions { [.banner, .sound] }
}
