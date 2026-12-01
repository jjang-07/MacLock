import Foundation

/// A plain-text summary of when and how long the user focuses, for the AI agents.
/// Only aggregates: no individual session times.
nonisolated enum FocusPatterns {
    static func summary(records: [FocusRecord], now: Date, days: Int = 30, calendar: Calendar = .current) -> String {
        let since = now.addingTimeInterval(-Double(days) * 86400)
        let recent = records.filter { $0.end > since && $0.end <= now }
        guard !recent.isEmpty else { return "No completed sessions in the last \(days) days." }

        let lengths = recent.map { Int(($0.duration / 60).rounded()) }.sorted()
        let median = lengths[lengths.count / 2]
        let total = recent.reduce(0) { $0 + $1.duration }

        let parts: [(String, ClosedRange<Int>)] = [("morning (5-12)", 5...11), ("afternoon (12-17)", 12...16),
                                                     ("evening (17-22)", 17...21), ("night (22-5)", 22...28)]
        let hourCounts = Dictionary(grouping: recent) { r -> String in
            var h = calendar.component(.hour, from: r.start)
            if h < 5 { h += 24 }
            return parts.first { $0.1.contains(h) }?.0 ?? "night (22-5)"
        }.mapValues(\.count)
        let byPart = parts.map(\.0).compactMap { p in hourCounts[p].map { "\(p): \($0)" } }.joined(separator: ", ")

        let names = calendar.shortWeekdaySymbols
        let dayCounts = Dictionary(grouping: recent) { calendar.component(.weekday, from: $0.start) }.mapValues(\.count)
        let byDay = (1...7).compactMap { d in dayCounts[d].map { "\(names[d - 1]) \($0)" } }.joined(separator: ", ")

        return """
        Last \(days) days: \(recent.count) sessions, \(FocusStats.format(total)) total.
        Session length: median \(median) min, shortest \(lengths.first!) min, longest \(lengths.last!) min.
        Sessions by time of day: \(byPart).
        Sessions by weekday: \(byDay).
        """
    }
}
