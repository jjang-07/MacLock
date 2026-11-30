import Foundation

/// The weekly focus review: what's sent to the AI, and what comes back.
nonisolated struct FocusReview: Codable, Equatable, Sendable {
    let headline: String
    let observations: [String]
    let suggestion: String
    var periodStart: Date
    var periodEnd: Date
    var createdAt: Date

    /// The part the model writes, as a JSON schema for structured output.
    static let schema: JSONValue = .object([
        "type": "object",
        "properties": .object([
            "headline": .object(["type": "string", "description": "One sentence summing up the week, under 15 words."]),
            "observations": .object(["type": "array", "items": .object(["type": "string"]),
                                     "description": "Two or three specific patterns from the data, one sentence each."]),
            "suggestion": .object(["type": "string", "description": "One concrete thing to try next week."]),
        ]),
        "required": .array(["headline", "observations", "suggestion"]),
        "additionalProperties": false,
    ])

    static let systemPrompt = """
    You write a short weekly review for someone using MacLock, a macOS app that hard-locks distractions \
    (Notification Center, chosen apps and websites) for focus sessions that can't be ended early. \
    You get a log of the sessions they completed in the last 7 days and the 7 days before.

    Be specific and grounded: mention days, times and numbers from the log, never invent sessions. \
    Be encouraging but honest, and never preachy, guilt-tripping or medical. If there were no sessions, \
    say so plainly and suggest one small start. The suggestion must be something MacLock can do: a session \
    length, a time of day, or a recurring schedule (for example "weekdays 9:00-11:00"). Never suggest \
    shortening or ending sessions, or removing blocks.
    """

    private struct Written: Decodable {
        let headline: String
        let observations: [String]
        let suggestion: String
    }

    /// Reads the model's JSON reply.
    static func parse(_ text: String, periodStart: Date, periodEnd: Date, createdAt: Date) -> FocusReview? {
        guard let written = try? JSONDecoder().decode(Written.self, from: Data(text.utf8)),
              !written.headline.isEmpty
        else { return nil }
        return FocusReview(headline: written.headline, observations: Array(written.observations.prefix(4)),
                           suggestion: written.suggestion, periodStart: periodStart, periodEnd: periodEnd, createdAt: createdAt)
    }

    /// The user message: the last 7 days of sessions in detail, plus totals for the week before.
    /// Only session times are included: no app names, websites or anything else.
    static func prompt(records: [FocusRecord], now: Date, calendar: Calendar = .current) -> (text: String, start: Date, end: Date) {
        let todayStart = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -6, to: todayStart)!
        let previousStart = calendar.date(byAdding: .day, value: -7, to: start)!

        let day = DateFormatter()
        day.calendar = calendar; day.timeZone = calendar.timeZone; day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "EEE MMM d"
        let time = DateFormatter()
        time.calendar = calendar; time.timeZone = calendar.timeZone; time.locale = Locale(identifier: "en_US_POSIX")
        time.dateFormat = "HH:mm"

        let finished = records.filter { $0.end <= now }.sorted { $0.start < $1.start }
        let thisWeek = finished.filter { $0.end > start }
        let lastWeek = finished.filter { $0.end > previousStart && $0.end <= start }
        let total = { (r: [FocusRecord]) in r.reduce(0) { $0 + $1.duration } }

        var lines = ["Today is \(day.string(from: now)).", "",
                     "Last 7 days (\(day.string(from: start)) to \(day.string(from: now))): \(thisWeek.count) sessions, \(FocusStats.format(total(thisWeek))) total."]
        for r in thisWeek {
            let minutes = Int((r.duration / 60).rounded())
            lines.append("- \(day.string(from: r.start)), \(time.string(from: r.start))-\(time.string(from: r.end)), \(minutes) min, \(r.source == .schedule ? "started by a schedule" : "started by hand")")
        }
        lines.append("")
        lines.append("The 7 days before: \(lastWeek.count) sessions, \(FocusStats.format(total(lastWeek))) total.")
        let stats = FocusStats(records: records, now: now, calendar: calendar)
        lines.append("Current streak: \(stats.currentStreak) days. Longest streak: \(stats.longestStreak) days.")
        return (lines.joined(separator: "\n"), start, now)
    }
}

/// Minimal JSON value for request fields whose shape isn't fixed (JSON schemas).
nonisolated enum JSONValue: Encodable, Equatable, Sendable, ExpressibleByStringLiteral, ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral {
    case string(String)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])

    init(stringLiteral value: String) { self = .string(value) }
    init(booleanLiteral value: Bool) { self = .bool(value) }
    init(arrayLiteral elements: JSONValue...) { self = .array(elements) }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .bool(let b): try c.encode(b)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }
}
