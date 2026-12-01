import Foundation

/// A lock window, e.g. weekdays 9:00–12:00, or once on a given day (planned by the AI, M19). The
/// daemon starts (or extends) a session to cover it. Windows may cross midnight (22:00–01:00
/// belongs to the day it starts).
nonisolated struct Schedule: Codable, Equatable, Hashable, Sendable, Identifiable {
    var id = UUID()
    var name: String
    /// Calendar weekdays: 1 = Sunday … 7 = Saturday.
    var weekdays: Set<Int>
    /// Minutes after midnight.
    var start: Int
    var end: Int
    var enabled = true
    /// One-time schedule: the local date ("2026-12-02") it runs on; `weekdays` is ignored.
    /// nil = repeats every week on `weekdays`.
    var date: String?

    /// Can't be edited, disabled or deleted this long before it starts.
    static let lockLead: TimeInterval = 10 * 60

    var durationMinutes: Int { end > start ? end - start : end + 24 * 60 - start }

    private var hasDays: Bool { date != nil || !weekdays.isEmpty }

    /// A one-time schedule whose day is over.
    func isPast(at now: Date, calendar: Calendar = .current) -> Bool {
        guard let date, let day = Self.day(from: date, calendar: calendar),
              let end = calendar.date(byAdding: .minute, value: start + durationMinutes, to: day) else { return false }
        return end <= now
    }

    static func dayString(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func day(from string: String, calendar: Calendar = .current) -> Date? {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// The window covering `date`, if any.
    func activeWindow(at date: Date, calendar: Calendar = .current) -> DateInterval? {
        guard enabled, start != end, hasDays else { return nil }
        // A window that started yesterday may still be running (crosses midnight).
        for dayOffset in [0, -1] {
            guard let window = window(onDayOf: date, offsetDays: dayOffset, calendar: calendar) else { continue }
            if window.start <= date && date < window.end { return window }
        }
        return nil
    }

    /// The next window that starts after `date`, looking a week ahead.
    func nextWindow(after date: Date, calendar: Calendar = .current) -> DateInterval? {
        guard enabled, start != end, hasDays else { return nil }
        return (0...7).lazy
            .compactMap { window(onDayOf: date, offsetDays: $0, calendar: calendar) }
            .first { $0.start > date }
    }

    /// True while the window runs or is about to start: then it can't be changed or removed.
    func isLocked(at date: Date, calendar: Calendar = .current) -> Bool {
        if activeWindow(at: date, calendar: calendar) != nil { return true }
        guard let next = nextWindow(after: date, calendar: calendar) else { return false }
        return next.start.timeIntervalSince(date) <= Self.lockLead
    }

    private func window(onDayOf date: Date, offsetDays: Int, calendar: Calendar) -> DateInterval? {
        guard let day = calendar.date(byAdding: .day, value: offsetDays, to: calendar.startOfDay(for: date)),
              self.date.map({ $0 == Self.dayString(day, calendar: calendar) })
                ?? weekdays.contains(calendar.component(.weekday, from: day)),
              let startDate = calendar.date(byAdding: .minute, value: start, to: day),
              let endDate = calendar.date(byAdding: .minute, value: start + durationMinutes, to: day)
        else { return nil }
        return DateInterval(start: startDate, end: endDate)
    }
}

extension Array where Element == Schedule {
    /// The window to cover now: if several overlap, until the latest end among them.
    nonisolated func activeWindow(at date: Date, calendar: Calendar = .current) -> DateInterval? {
        let windows = compactMap { $0.activeWindow(at: date, calendar: calendar) }
        guard let first = windows.first else { return nil }
        return windows.dropFirst().reduce(first) { DateInterval(start: Swift.min($0.start, $1.start), end: Swift.max($0.end, $1.end)) }
    }
}
