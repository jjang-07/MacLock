import Foundation

/// One completed session, as the daemon logs it to `sessions.jsonl`.
nonisolated struct FocusRecord: Codable, Equatable, Sendable {
    let id: UUID
    let start: Date
    let end: Date
    let source: Session.Source

    init(_ session: Session) {
        id = session.id
        start = session.start
        end = session.end
        source = session.source
    }

    init(id: UUID = UUID(), start: Date, end: Date, source: Session.Source = .manual) {
        self.id = id
        self.start = start
        self.end = end
        self.source = source
    }

    var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }

    /// One JSON object per line. Unreadable lines are skipped, so one bad line can't hide the rest.
    static func parseLog(_ data: Data) -> [FocusRecord] {
        let decoder = JSONDecoder()
        return data.split(separator: UInt8(ascii: "\n")).compactMap { try? decoder.decode(FocusRecord.self, from: Data($0)) }
    }

    func logLine() -> Data? {
        guard var data = try? JSONEncoder().encode(self) else { return nil }
        data.append(UInt8(ascii: "\n"))
        return data
    }
}

/// Totals and streaks from the session log. A session that crosses midnight counts toward
/// both days, split at midnight.
nonisolated struct FocusStats: Equatable, Sendable {
    struct Day: Equatable, Sendable, Identifiable {
        let date: Date          // start of the day
        let seconds: TimeInterval
        var id: Date { date }
    }

    let today: TimeInterval
    let thisWeek: TimeInterval
    let allTime: TimeInterval
    let sessionCount: Int
    /// Consecutive days with focus time, ending today (or yesterday, if today has none yet).
    let currentStreak: Int
    let longestStreak: Int
    /// Oldest first, ending today.
    let lastDays: [Day]

    static let empty = FocusStats(records: [], now: Date())

    init(records: [FocusRecord], now: Date, calendar: Calendar = .current, chartDays: Int = 14) {
        // Ignore duplicates (same session logged twice) and anything that hasn't finished yet.
        var seen = Set<UUID>()
        let records = records.filter { $0.end <= now && $0.duration > 0 && seen.insert($0.id).inserted }

        var perDay: [Date: TimeInterval] = [:]
        for record in records {
            var cursor = record.start
            while cursor < record.end {
                let day = calendar.startOfDay(for: cursor)
                let nextDay = calendar.date(byAdding: .day, value: 1, to: day)!
                let pieceEnd = min(record.end, nextDay)
                perDay[day, default: 0] += pieceEnd.timeIntervalSince(cursor)
                cursor = pieceEnd
            }
        }

        let todayStart = calendar.startOfDay(for: now)
        today = perDay[todayStart] ?? 0
        allTime = records.reduce(0) { $0 + $1.duration }
        sessionCount = records.count

        let week = calendar.dateInterval(of: .weekOfYear, for: now)
        thisWeek = perDay.filter { day, _ in week?.contains(day) ?? false }.values.reduce(0, +)

        lastDays = (0..<chartDays).reversed().map { back in
            let day = calendar.date(byAdding: .day, value: -back, to: todayStart)!
            return Day(date: day, seconds: perDay[day] ?? 0)
        }

        // Streaks: walk the days that have focus time, in order.
        let days = perDay.keys.sorted()
        var longest = 0, run = 0
        var previous: Date?
        for day in days {
            if let previous, calendar.date(byAdding: .day, value: 1, to: previous) == day {
                run += 1
            } else {
                run = 1
            }
            longest = max(longest, run)
            previous = day
        }
        longestStreak = longest

        var current = 0
        var cursor = perDay[todayStart] != nil ? todayStart : calendar.date(byAdding: .day, value: -1, to: todayStart)!
        while perDay[cursor] != nil {
            current += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor)!
        }
        currentStreak = current
    }

    /// "2h 15m", "45m", "0m".
    static func format(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        let h = minutes / 60, m = minutes % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }
}
