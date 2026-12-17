import EventKit
import Foundation
import Observation

/// Puts MacLock's focus time on the user's calendar: each session as it runs (stretched when
/// extended, removed if undone) and each block the week planner adds. Settings → Calendar.
/// Runs in the app, not the helper: calendars belong to the user's account, which root can't see.
@Observable
final class CalendarSync {
    static let shared = CalendarSync()

    private let defaults = UserDefaults.standard
    private let access = CalendarAccess.shared

    /// Off by default.
    var logSessions: Bool { didSet { defaults.set(logSessions, forKey: "calendar.logSessions") } }
    var addBlocks: Bool { didSet { defaults.set(addBlocks, forKey: "calendar.addBlocks") } }
    /// The calendar MacLock writes to (an EKCalendar identifier).
    var calendarID: String { didSet { defaults.set(calendarID, forKey: "calendar.id") } }
    /// Event titles name the task ("Focus: Essay intro") or just say "Focus session".
    var showTask: Bool { didSet { defaults.set(showTask, forKey: "calendar.showTask") } }

    /// Session ID → event identifier, and schedule ID → event identifier, so relaunching never duplicates.
    private var sessionEvents: [String: String] { didSet { defaults.set(sessionEvents, forKey: "calendar.sessionEvents") } }
    private(set) var blockEvents: [String: String] { didSet { defaults.set(blockEvents, forKey: "calendar.blockEvents") } }

    /// The task of the session about to start, from Plan a Session (sessions themselves don't carry it).
    var nextTask: String?
    private var logged: Session?

    private init() {
        logSessions = defaults.bool(forKey: "calendar.logSessions")
        addBlocks = defaults.bool(forKey: "calendar.addBlocks")
        calendarID = defaults.string(forKey: "calendar.id") ?? ""
        showTask = defaults.object(forKey: "calendar.showTask") as? Bool ?? true
        sessionEvents = defaults.dictionary(forKey: "calendar.sessionEvents") as? [String: String] ?? [:]
        blockEvents = defaults.dictionary(forKey: "calendar.blockEvents") as? [String: String] ?? [:]
    }

    var target: EventKitCalendar? { access.calendar(id: calendarID).map(EventKitCalendar.init) }

    func title(for name: String?) -> String {
        guard showTask, let name, !name.isEmpty else { return "🔒 Focus session" }
        return "🔒 Focus: \(name)"
    }

    // MARK: Sessions

    /// Called whenever the app's view of the session changes (nil = none running).
    func sessionChanged(_ session: Session?, config: BlockConfig, now: Date = Date()) {
        defer { logged = session }
        guard logSessions, let calendar = access.calendar(id: calendarID) else { return }

        if let session {
            let key = session.id.uuidString
            if let id = sessionEvents[key] {
                if logged?.end != session.end || logged?.start != session.start { access.update(id, start: session.start, end: session.end) }
                return
            }
            // A schedule's session whose block is already on the calendar: that event is the record.
            if session.source == .schedule, let schedule = config.schedules.first(where: { $0.activeWindow(at: now) != nil }),
               blockEvents[schedule.id.uuidString] != nil {
                return
            }
            let name = session.source == .schedule
                ? config.schedules.first(where: { $0.activeWindow(at: now) != nil })?.name
                : nextTask
            nextTask = nil
            if let id = access.add(title: title(for: name), start: session.start, end: session.end,
                                   note: "A MacLock focus session.", to: calendar) {
                sessionEvents[key] = id
            }
        } else if let ended = logged, let id = sessionEvents[ended.id.uuidString] {
            // Undone within its first seconds: it never really happened. Ended early otherwise (debug): trim it.
            if now.timeIntervalSince(ended.start) < Session.undoWindow + 3 {
                access.remove(id)
            } else if now < ended.end {
                access.update(id, end: now)
            }
            sessionEvents[ended.id.uuidString] = nil
        }
        // Entries for sessions that ended while the app wasn't running: nothing left to update.
        if sessionEvents.count > 50 { sessionEvents = session.flatMap { s in sessionEvents[s.id.uuidString].map { [s.id.uuidString: $0] } } ?? [:] }
    }

    // MARK: Focus blocks

    /// Puts newly added planner blocks on the calendar.
    func blocksAdded(_ blocks: [(schedule: Schedule, start: Date, end: Date, weekly: Bool)]) {
        guard addBlocks, let calendar = access.calendar(id: calendarID) else { return }
        for block in blocks {
            if let id = access.add(title: title(for: block.schedule.name), start: block.start, end: block.end, weekly: block.weekly,
                                   note: "A MacLock focus block: a session starts automatically.", to: calendar) {
                blockEvents[block.schedule.id.uuidString] = id
            }
        }
    }

    /// The calendar agent moved a block: `old` was replaced by `new` at `window`.
    func blockMoved(from old: Schedule, to new: Schedule, window: DateInterval) {
        guard let calendar = access.calendar(id: calendarID) else { return }
        if old.date != nil, let id = blockEvents[old.id.uuidString], access.update(id, start: window.start, end: window.end) {
            blockEvents[old.id.uuidString] = nil
            blockEvents[new.id.uuidString] = id
        } else if addBlocks,
                  let id = access.add(title: title(for: new.name), start: window.start, end: window.end,
                                      note: "A MacLock focus block, rescheduled: a session starts automatically.", to: calendar) {
            blockEvents[new.id.uuidString] = id
        }
    }
}

/// A calendar MacLock can write to, for the settings picker.
struct EventKitCalendar: Identifiable, Hashable {
    let id: String
    let title: String
    let account: String
    let color: CGColor

    init(_ calendar: EKCalendar) {
        id = calendar.calendarIdentifier
        title = calendar.title
        account = calendar.source.title
        color = calendar.cgColor
    }
}
