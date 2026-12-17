import Foundation

/// Something the calendar agent noticed about a focus block.
nonisolated struct AgentIssue: Equatable, Sendable, Identifiable {
    enum Kind: Equatable, Sendable {
        /// The block's time passed with no session (the Mac was asleep or off).
        case missed
        /// A calendar event now overlaps an upcoming block.
        case conflict(event: String?)
    }

    var kind: Kind
    var schedule: Schedule
    var window: DateInterval

    /// Stable across checks, so a skipped issue isn't raised again.
    var id: String {
        let tag = if case .missed = kind { "missed" } else { "conflict" }
        return "\(tag)|\(schedule.id.uuidString)|\(Int(window.start.timeIntervalSince1970))"
    }

    var minutes: Int { Int(window.duration / 60) }
}

/// The agent's proposal for one issue: a new time, or none if nothing fits.
nonisolated struct AgentSuggestion: Equatable, Sendable, Identifiable {
    var issue: AgentIssue
    var newWindow: DateInterval?
    var reason: String
    var id: String { issue.id }
}

/// Calendar agent (M22): watches the user's calendar and focus blocks, notices blocks that were
/// missed or that a new event now overlaps, and suggests a better time.
///
/// Finding issues and free slots is done in code, so every suggested time is valid by
/// construction; the AI (when it's on) only chooses among those slots and explains why.
nonisolated enum CalendarAgent {
    /// A missed block is worth rescheduling if it ended within this long.
    static let missedLookback: TimeInterval = 24 * 3600
    /// Upcoming blocks are checked for conflicts this far ahead.
    static let lookaheadDays = 7
    /// Free time kept around calendar events.
    static let buffer: TimeInterval = 15 * 60

    // MARK: Finding issues

    /// Missed blocks (one-time or weekly) and upcoming one-time blocks that now clash with an event.
    /// `events` should exclude MacLock's own; `records` are completed sessions; `session` is the
    /// one running now, if any.
    static func issues(schedules: [Schedule], events: [CalendarEvent], records: [FocusRecord], session: Session?,
                       now: Date, calendar: Calendar = .current) -> [AgentIssue] {
        var found: [AgentIssue] = []
        let covered = records.map { DateInterval(start: $0.start, end: max($0.start, $0.end)) }
            + (session.map { [DateInterval(start: $0.start, end: max($0.start, now))] } ?? [])

        for schedule in schedules where schedule.enabled {
            // Missed: windows that ended in the last day with (almost) no focus time in them.
            for window in windows(of: schedule, from: now.addingTimeInterval(-missedLookback - 86400), to: now, calendar: calendar)
            where window.end <= now && now.timeIntervalSince(window.end) <= missedLookback {
                let focused = covered.reduce(0) { $0 + (window.intersection(with: $1)?.duration ?? 0) }
                if focused < window.duration / 2 { found.append(AgentIssue(kind: .missed, schedule: schedule, window: window)) }
            }
            // Conflicts: only one-time blocks can be moved without touching the other weeks.
            guard schedule.date != nil else { continue }
            let horizon = now.addingTimeInterval(TimeInterval(lookaheadDays) * 86400)
            for window in windows(of: schedule, from: now, to: horizon, calendar: calendar)
            where window.start > now.addingTimeInterval(Schedule.lockLead) {
                if let clash = events.first(where: { !$0.isAllDay && !$0.isMacLock && $0.start < window.end && window.start < $0.end }) {
                    found.append(AgentIssue(kind: .conflict(event: clash.title), schedule: schedule, window: window))
                }
            }
        }
        return found.sorted { $0.window.start < $1.window.start }
    }

    /// The schedule's windows that start between `from` and `to`.
    static func windows(of schedule: Schedule, from: Date, to: Date, calendar: Calendar = .current) -> [DateInterval] {
        var result: [DateInterval] = []
        var cursor = from
        while let next = schedule.nextWindow(after: cursor, calendar: calendar), next.start < to {
            result.append(next)
            cursor = next.start
        }
        return result
    }

    // MARK: Free slots

    /// Start times (on a 15-minute grid) for a block of `minutes`, from `after` over the next
    /// `days` days, between `dayStart` and `dayEnd` o'clock, clear of events (with a buffer) and of
    /// other blocks. At most `perDay` a day, spread out, `limit` in all.
    static func freeSlots(minutes: Int, events: [CalendarEvent], schedules: [Schedule], excluding: UUID? = nil,
                          after: Date, days: Int = 3, dayStart: Int = 8, dayEnd: Int = 22,
                          perDay: Int = 2, limit: Int = 6, calendar: Calendar = .current) -> [DateInterval] {
        let duration = TimeInterval(minutes * 60)
        let earliest = after.addingTimeInterval(Schedule.lockLead + 5 * 60)
        let horizon = calendar.date(byAdding: .day, value: days + 1, to: calendar.startOfDay(for: after))!
        let busy = events.filter { !$0.isMacLock }.map { e -> DateInterval in
            e.isAllDay ? DateInterval(start: e.start, end: e.start)   // all-day events don't block time
                       : DateInterval(start: e.start.addingTimeInterval(-buffer), end: max(e.start, e.end).addingTimeInterval(buffer))
        } + schedules.filter { $0.id != excluding }.flatMap { windows(of: $0, from: after.addingTimeInterval(-86400), to: horizon, calendar: calendar) }

        var slots: [DateInterval] = []
        for offset in 0...days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: after)) else { continue }
            var today: [DateInterval] = []
            var minute = dayStart * 60
            while minute + minutes <= dayEnd * 60, today.count < perDay {
                let start = calendar.date(byAdding: .minute, value: minute, to: day)!
                let slot = DateInterval(start: start, duration: duration)
                if start >= earliest, !busy.contains(where: { $0.duration > 0 && $0.intersects(slot) && $0.end != slot.start && $0.start != slot.end }) {
                    today.append(slot)
                    minute += minutes + 120   // spread the day's options out
                } else {
                    minute += 15
                }
            }
            slots += today
            if slots.count >= limit { break }
        }
        return Array(slots.prefix(limit))
    }

    // MARK: Choosing a slot

    /// Picks a new time for `issue` from `slots`. With `send` (AI on), the checker-tier model chooses
    /// using the user's focus habits and explains; otherwise, or if that fails, the first slot.
    static func suggest(for issue: AgentIssue, slots: [DateInterval], focus: String,
                        send: IntentAgent.Send?, calendar: Calendar = .current) async -> AgentSuggestion {
        guard !slots.isEmpty else {
            return AgentSuggestion(issue: issue, newWindow: nil, reason: "No free \(issue.minutes)-minute slot in the next few days.")
        }
        let fallback = AgentSuggestion(issue: issue, newWindow: slots[0], reason: "The next free \(issue.minutes)-minute slot.")
        guard let send else { return fallback }

        let what = switch issue.kind {
        case .missed: "was missed (no focus session ran during it)"
        case .conflict(let event): "now overlaps a calendar event\(event.map { " (\($0))" } ?? "")"
        }
        let text = """
        Focus block "\(issue.schedule.name)", \(PlannerAgent.stamp(issue.window.start, calendar))-\(PlannerAgent.time(issue.window.end, calendar)), \(what).
        The user's focus habits: \(focus)
        Free slots it could move to:
        \(slots.enumerated().map { "\($0.offset): \(PlannerAgent.stamp($0.element.start, calendar))-\(PlannerAgent.time($0.element.end, calendar))" }.joined(separator: "\n"))
        """
        do {
            let reply = try await send(.checker, prompt, [.user(text)], nil, schema)
            let json = try JSONDecoder().decode(JSONValue.self, from: Data(reply.text.utf8))
            let choice = Int(json["choice"]?.number ?? -2)
            let reason = String((json["reason"]?.string ?? "").prefix(200))
            if choice == -1 { return AgentSuggestion(issue: issue, newWindow: nil, reason: reason.isEmpty ? "Better to skip this one." : reason) }
            guard slots.indices.contains(choice) else { return fallback }
            return AgentSuggestion(issue: issue, newWindow: slots[choice], reason: reason.isEmpty ? fallback.reason : reason)
        } catch {
            return fallback
        }
    }

    static let prompt = """
    You help reschedule a focus block in MacLock, a macOS app that hard-locks distractions during scheduled \
    blocks. A block was missed or now clashes with a calendar event. Pick the best of the numbered free slots: \
    prefer the times of day the user usually focuses, soon enough to still be useful (a missed block is best \
    made up the same day or the next), and not late at night unless their habits show it. Answer with the \
    slot's number, or -1 if none is sensible (say why). The reason is one short, friendly sentence for the user.
    """

    static let schema: JSONValue = [
        "type": "object",
        "properties": [
            "choice": ["type": "integer"],
            "reason": ["type": "string"],
        ],
        "required": ["choice", "reason"],
        "additionalProperties": false,
    ]
}
