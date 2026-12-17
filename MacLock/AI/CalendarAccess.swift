import EventKit
import Foundation

/// MacLock's one connection to the Mac's calendars (EventKit): any account added in System
/// Settings → Internet Accounts, including Google, iCloud and Exchange. Access is asked for only
/// when the user plans a week or turns on a calendar feature.
final class CalendarAccess {
    static let shared = CalendarAccess()
    let store = EKEventStore()

    /// Written into the notes of every event MacLock adds, so it can find (and only ever change) its own.
    static let marker = "Added by MacLock"

    var isAuthorized: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    /// Shows the system prompt the first time. Returns whether MacLock can read and write events.
    func requestAccess() async -> Bool {
        if isAuthorized { return true }
        return (try? await store.requestFullAccessToEvents()) ?? false
    }

    /// Calendars the planner, the agent and the Schedules week view leave out. Empty by default:
    /// every calendar in every account counts (a class calendar, a work calendar, a shared one…).
    var excludedCalendarIDs: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "calendar.excluded") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "calendar.excluded") }
    }

    /// Every event calendar on the Mac, grouped and sorted by account.
    var allCalendars: [EKCalendar] {
        guard isAuthorized else { return [] }
        return store.calendars(for: .event).sorted { ($0.source.title, $0.title) < ($1.source.title, $1.title) }
    }

    /// Events from every included calendar. Titles only if asked for (the AI gets them only if the user allowed it).
    func events(from: Date, to: Date, includeTitles: Bool) -> [CalendarEvent] {
        guard isAuthorized, from < to else { return [] }
        let excluded = excludedCalendarIDs
        let calendars = store.calendars(for: .event).filter { !excluded.contains($0.calendarIdentifier) }
        guard !calendars.isEmpty else { return [] }
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: calendars)
        return store.events(matching: predicate)
            .filter { $0.availability != .free }
            .map { CalendarEvent(title: includeTitles ? $0.title : nil, start: $0.startDate, end: $0.endDate,
                                 isAllDay: $0.isAllDay, isMacLock: Self.isMacLock($0)) }
            .sorted { $0.start < $1.start }
    }

    static func isMacLock(_ event: EKEvent) -> Bool { event.notes?.contains(marker) == true }

    /// An event to draw in the Schedules week view: with its calendar's color, titles always (it stays on this Mac).
    struct Shown: Identifiable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let isMacLock: Bool
        let color: CGColor
        let calendar: String
    }

    func shownEvents(from: Date, to: Date) -> [Shown] {
        guard isAuthorized, from < to else { return [] }
        let excluded = excludedCalendarIDs
        let calendars = store.calendars(for: .event).filter { !excluded.contains($0.calendarIdentifier) }
        guard !calendars.isEmpty else { return [] }
        return store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: calendars))
            .map { Shown(id: "\($0.eventIdentifier ?? UUID().uuidString)|\($0.startDate.timeIntervalSince1970)", title: $0.title ?? "Busy",
                         start: $0.startDate, end: $0.endDate, isAllDay: $0.isAllDay, isMacLock: Self.isMacLock($0),
                         color: $0.calendar.cgColor, calendar: $0.calendar.title) }
            .sorted { $0.start < $1.start }
    }

    /// Calendars MacLock can add events to, e.g. "Work (Google)".
    var writableCalendars: [EKCalendar] {
        guard isAuthorized else { return [] }
        return store.calendars(for: .event).filter(\.allowsContentModifications)
            .sorted { ($0.source.title, $0.title) < ($1.source.title, $1.title) }
    }

    func calendar(id: String) -> EKCalendar? {
        guard isAuthorized, !id.isEmpty else { return nil }
        return store.calendar(withIdentifier: id)
    }

    /// Adds an event marked as MacLock's. Returns its identifier.
    func add(title: String, start: Date, end: Date, weekly: Bool = false, note: String, to calendar: EKCalendar) -> String? {
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = title
        event.startDate = start
        event.endDate = end
        event.availability = .busy
        event.notes = "\(note)\n\n\(Self.marker)"
        if weekly { event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil)) }
        do {
            try store.save(event, span: .futureEvents, commit: true)
            return event.eventIdentifier
        } catch {
            return nil
        }
    }

    /// One of MacLock's own events, by identifier. Never returns the user's events.
    func ownEvent(_ id: String) -> EKEvent? {
        guard isAuthorized, let event = store.event(withIdentifier: id), Self.isMacLock(event) else { return nil }
        return event
    }

    /// Moves or retitles one of MacLock's events. `span` .thisEvent changes one occurrence of a weekly block.
    @discardableResult
    func update(_ id: String, start: Date? = nil, end: Date? = nil, title: String? = nil, span: EKSpan = .thisEvent) -> Bool {
        guard let event = ownEvent(id) else { return false }
        if let start { event.startDate = start }
        if let end { event.endDate = end }
        if let title { event.title = title }
        return (try? store.save(event, span: span, commit: true)) != nil
    }

    @discardableResult
    func remove(_ id: String, span: EKSpan = .thisEvent) -> Bool {
        guard let event = ownEvent(id) else { return false }
        return (try? store.remove(event, span: span, commit: true)) != nil
    }
}
