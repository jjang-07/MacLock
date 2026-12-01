import EventKit
import Foundation

/// Reads events for the deep work planner. Access is asked for only when the user plans a week.
final class CalendarAccess {
    static let shared = CalendarAccess()
    private let store = EKEventStore()

    var isAuthorized: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    /// Shows the system prompt the first time. Returns whether MacLock can read events.
    func requestAccess() async -> Bool {
        if isAuthorized { return true }
        return (try? await store.requestFullAccessToEvents()) ?? false
    }

    /// Events from every calendar. Titles only if the user allowed sharing them with the AI.
    func events(from: Date, to: Date, includeTitles: Bool) -> [CalendarEvent] {
        guard isAuthorized, from < to else { return [] }
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: nil)
        return store.events(matching: predicate)
            .filter { $0.availability != .free }
            .map { CalendarEvent(title: includeTitles ? $0.title : nil, start: $0.startDate, end: $0.endDate, isAllDay: $0.isAllDay) }
            .sorted { $0.start < $1.start }
    }
}
