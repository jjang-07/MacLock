import Foundation

/// A calendar event as the planner sees it. `title` is nil unless the user allows sharing titles.
nonisolated struct CalendarEvent: Equatable, Sendable {
    var title: String?
    var start: Date
    var end: Date
    var isAllDay: Bool
    /// An event MacLock itself added (a logged session or a focus block), not one of the user's.
    var isMacLock = false
}

/// A deep-work block the planner proposes: becomes a one-time (or weekly) schedule once approved.
nonisolated struct FocusBlock: Equatable, Sendable, Identifiable {
    var id = UUID()
    var title: String
    var start: Date
    var end: Date
    var repeatWeekly: Bool

    var minutes: Int { Int(end.timeIntervalSince(start) / 60) }

    func schedule(calendar: Calendar = .current) -> Schedule {
        let startMin = calendar.component(.hour, from: start) * 60 + calendar.component(.minute, from: start)
        let endMin = (startMin + minutes) % (24 * 60)
        return Schedule(name: title, weekdays: repeatWeekly ? [calendar.component(.weekday, from: start)] : [],
                        start: startMin, end: endMin, date: repeatWeekly ? nil : Schedule.dayString(start, calendar: calendar))
    }

    static let minutes = 15...240
    static let maxBlocks = 12

    /// Rules enforced in code, whatever the AI proposed. Returns one problem per broken rule.
    static func problems(_ blocks: [FocusBlock], events: [CalendarEvent], now: Date, horizonDays: Int = 14) -> [String] {
        let fmt = DateFormatter()
        fmt.dateFormat = "EEE MMM d HH:mm"
        fmt.locale = Locale(identifier: "en_US_POSIX")
        var problems: [String] = []
        if blocks.isEmpty { problems.append("The plan has no blocks.") }
        if blocks.count > maxBlocks { problems.append("At most \(maxBlocks) blocks.") }
        let horizon = now.addingTimeInterval(TimeInterval(horizonDays) * 86400)
        for b in blocks {
            let label = "\"\(b.title)\" at \(fmt.string(from: b.start))"
            if !minutes.contains(b.minutes) { problems.append("\(label) is \(b.minutes) min; blocks must be 15-240 min.") }
            if b.start < now.addingTimeInterval(Schedule.lockLead) { problems.append("\(label) starts too soon or in the past.") }
            if b.start > horizon { problems.append("\(label) is more than \(horizonDays) days away.") }
            for e in events where !e.isAllDay && e.start < b.end && b.start < e.end {
                problems.append("\(label) overlaps \(e.title ?? "a busy event") (\(fmt.string(from: e.start))).")
            }
        }
        let sorted = blocks.sorted { $0.start < $1.start }
        for (a, b) in zip(sorted, sorted.dropFirst()) where b.start < a.end {
            problems.append("\"\(a.title)\" and \"\(b.title)\" overlap each other.")
        }
        return problems
    }
}

/// What the planner can look at. The app implements it with EventKit and the stats log.
nonisolated protocol PlannerEnvironment: Sendable {
    func events(from: Date, to: Date) async -> [CalendarEvent]
    func focusSummary() async -> String
    func schedules() async -> [Schedule]
    func progress(_ text: String) async
}

/// Deep work planner (M19): reads the calendar, focus history and existing schedules with tools,
/// proposes focus blocks around the user's week, has them checked (in code, then by the checker
/// model), and returns them for the user to approve one by one.
nonisolated struct PlannerAgent: Sendable {
    struct Result: Equatable, Sendable {
        var blocks: [FocusBlock]
        var summary: String
        var notes: [String]
        var rejections: Int
        var approvedByChecker: Bool
    }

    enum AgentError: Error, LocalizedError, Equatable {
        case noPlan
        var errorDescription: String? { "The AI couldn't put together a plan. Try again, or describe your week differently." }
    }

    let send: IntentAgent.Send
    var calendar: Calendar = .current
    var maxRejections = 2

    func run(goal: String, now: Date, environment env: PlannerEnvironment) async throws -> Result {
        var rejections = 0
        var lastEvents: [CalendarEvent] = []
        var lastProposal: Result?
        var readCalendar = false
        var earlyProposals = 0
        let loop = ToolLoop<Result>(send: { try await send(.planner, Self.plannerPrompt, $0, Self.tools, nil) },
                                    nudge: "Please call propose_focus_blocks with your plan.")
        let first = """
        Now: \(Self.stamp(now, calendar)) (\(calendar.timeZone.identifier)).
        Goal for the week: \(goal.isEmpty ? "(none given: plan steady deep work)" : goal)
        """
        do {
            return try await loop.run(first: first) { name, input in
                switch name {
                case "get_calendar_events":
                    await env.progress("Reading your calendar…")
                    let from = Schedule.day(from: input["start_date"]?.string ?? "", calendar: calendar) ?? calendar.startOfDay(for: now)
                    var to = Schedule.day(from: input["end_date"]?.string ?? "", calendar: calendar)
                        ?? calendar.date(byAdding: .day, value: 7, to: from)!
                    to = min(calendar.date(byAdding: .day, value: 1, to: to)!, calendar.date(byAdding: .day, value: 15, to: from)!)
                    let events = await env.events(from: from, to: to)
                    lastEvents = events
                    readCalendar = true
                    return .init(output: events.isEmpty ? "No events." : events.map { Self.describe($0, calendar) }.joined(separator: "\n"))
                case "get_focus_stats":
                    await env.progress("Checking when you focus best…")
                    return .init(output: await env.focusSummary())
                case "get_schedules":
                    let list = await env.schedules().filter { !$0.isPast(at: now, calendar: calendar) }
                    return .init(output: list.isEmpty ? "No schedules." : list.map(Self.describe).joined(separator: "\n"))
                case "propose_focus_blocks":
                    let blocks = Self.blocks(from: input, calendar: calendar)
                    let summary = input["summary"]?.string ?? ""
                    // A placeholder sent before reading the calendar (often in the same turn) isn't a real
                    // proposal: send it back without using up one of the reviewer's rejections.
                    if (!readCalendar || blocks.isEmpty) && earlyProposals < 3 {
                        earlyProposals += 1
                        return .init(output: readCalendar ? "Propose at least one block, based on the calendar you read."
                                                          : "Read the calendar with get_calendar_events first, then propose blocks that fit around it.",
                                     isError: true)
                    }
                    // Code checks first: always against the real calendar, not just what the model read.
                    let horizonEnd = (blocks.map(\.end).max() ?? now).addingTimeInterval(3600)
                    let events = await env.events(from: calendar.startOfDay(for: now), to: horizonEnd)
                    var problems = FocusBlock.problems(blocks, events: events, now: now)
                    if problems.isEmpty {
                        await env.progress("Checking the plan…")
                        problems = try await check(goal: goal, blocks: blocks, events: events.isEmpty ? lastEvents : events,
                                                   focus: await env.focusSummary())
                    }
                    if problems.isEmpty || rejections >= maxRejections {
                        // Out of retries: drop only blocks that break a code rule; show checker concerns as notes.
                        let valid = blocks.filter { FocusBlock.problems([$0], events: events, now: now).isEmpty }
                        let dropped = blocks.count - valid.count
                        var notes = problems.map { "Checker: \($0)" }
                        if dropped > 0 { notes = ["\(dropped) block(s) were removed because they clash with your calendar or rules."] }
                        return .init(output: "Plan accepted.",
                                     finish: Result(blocks: valid, summary: summary, notes: notes, rejections: rejections,
                                                    approvedByChecker: problems.isEmpty))
                    }
                    rejections += 1
                    let valid = blocks.filter { FocusBlock.problems([$0], events: events, now: now).isEmpty }
                    if !valid.isEmpty {
                        lastProposal = Result(blocks: valid, summary: summary, notes: problems.map { "Checker: \($0)" },
                                              rejections: rejections, approvedByChecker: false)
                    }
                    await env.progress("Revising the plan…")
                    return .init(output: "The plan was sent back. Fix these and propose again:\n- " + problems.joined(separator: "\n- "),
                                 isError: true)
                default:
                    return .init(output: "Unknown tool.", isError: true)
                }
            }
        } catch ToolLoop<Result>.LoopError.noResult {
            if let lastProposal { return lastProposal }
            throw AgentError.noPlan
        }
    }

    func check(goal: String, blocks: [FocusBlock], events: [CalendarEvent], focus: String) async throws -> [String] {
        let text = """
        Goal: \(goal.isEmpty ? "(none)" : goal)
        Focus history: \(focus)
        Calendar:
        \(events.isEmpty ? "No events." : events.map { Self.describe($0, calendar) }.joined(separator: "\n"))
        Proposed focus blocks:
        \(blocks.map { "- \(Self.stamp($0.start, calendar))-\(Self.time($0.end, calendar)) \($0.title)\($0.repeatWeekly ? " (weekly)" : "")" }.joined(separator: "\n"))
        """
        let reply = try await send(.checker, Self.checkerPrompt, [.user(text)], nil, IntentAgent.checkerSchema)
        guard let verdict = try? JSONDecoder().decode(JSONValue.self, from: Data(reply.text.utf8)) else { return [] }
        if verdict["approved"]?.bool == true { return [] }
        let problems = verdict["problems"]?.strings ?? []
        return problems.isEmpty ? ["The reviewer didn't approve the plan."] : problems
    }

    static func blocks(from input: JSONValue, calendar: Calendar) -> [FocusBlock] {
        (input["blocks"]?.array ?? []).compactMap { b in
            guard let day = Schedule.day(from: b["date"]?.string ?? "", calendar: calendar),
                  let s = minutes(b["start"]?.string), let e = minutes(b["end"]?.string),
                  let start = calendar.date(byAdding: .minute, value: s, to: day),
                  let end = calendar.date(byAdding: .minute, value: e > s ? e : e + 24 * 60, to: day)
            else { return nil }
            return FocusBlock(title: String((b["title"]?.string ?? "Deep work").prefix(60)), start: start, end: end,
                              repeatWeekly: b["repeat_weekly"]?.bool ?? false)
        }
    }

    private static func minutes(_ hhmm: String?) -> Int? {
        let parts = (hhmm ?? "").split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return parts[0] * 60 + parts[1]
    }

    static func stamp(_ date: Date, _ calendar: Calendar) -> String {
        let f = DateFormatter()
        f.calendar = calendar; f.timeZone = calendar.timeZone; f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE yyyy-MM-dd HH:mm"
        return f.string(from: date)
    }

    static func time(_ date: Date, _ calendar: Calendar) -> String {
        let f = DateFormatter()
        f.calendar = calendar; f.timeZone = calendar.timeZone; f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    static func describe(_ e: CalendarEvent, _ calendar: Calendar) -> String {
        if e.isAllDay { return "\(stamp(e.start, calendar).prefix(14)) all day: \(e.title ?? "busy")" }
        return "\(stamp(e.start, calendar))-\(time(e.end, calendar)) \(e.title ?? "busy")"
    }

    static func describe(_ s: Schedule) -> String {
        let when = s.date ?? "weekdays \(s.weekdays.sorted().map(String.init).joined(separator: ","))"
        return "\(s.name): \(when) \(String(format: "%02d:%02d-%02d:%02d", s.start / 60, s.start % 60, s.end / 60, s.end % 60))\(s.enabled ? "" : " (off)")"
    }

    // MARK: Prompts and tools

    static let plannerPrompt = """
    You plan deep-work blocks for the coming week in MacLock, a macOS app that hard-locks distractions. \
    Each block you propose becomes a scheduled focus session that can't be ended early, so plan carefully.

    Steps: call get_calendar_events for the next 7 days, get_focus_stats to learn when and how long the user \
    usually focuses, and get_schedules to avoid duplicating what already exists. Then call propose_focus_blocks.

    Rules: never overlap calendar events, and leave at least 15 minutes around them. Prefer the times of day \
    the user already focuses well, and lengths close to their usual sessions (25-120 minutes is typical). \
    No more than about 4 hours of blocks in one day, with breaks between blocks. Nothing before 07:00 or \
    after 23:00 unless their history shows they work then. If they gave a goal (an exam, a deadline), put \
    more blocks before it. Use repeat_weekly only for a slot that is clearly free every week. Titles are \
    short ("Essay draft", "Exam review"). The summary is two sentences explaining the plan.
    """

    static let checkerPrompt = """
    You review a week of deep-work blocks another AI planned for MacLock, an app that hard-locks distractions \
    during each block. Approve unless there is a real problem:
    - a block overlaps or sits right against a calendar event (less than 10 minutes apart);
    - more than about 5 hours of blocks in one day, or blocks back to back with no break;
    - blocks at times the history suggests the user doesn't work (very late at night, very early) without reason;
    - the plan ignores the stated goal (for example nothing before an exam);
    - titles or summary that are misleading.
    List each problem in one short sentence. Don't nitpick.
    """

    static let tools: [JSONValue] = [
        tool("get_calendar_events", "Events in the user's calendars between two dates (inclusive), one per line.", [
            "start_date": ["type": "string", "description": "yyyy-MM-dd"],
            "end_date": ["type": "string", "description": "yyyy-MM-dd"],
        ]),
        tool("get_focus_stats", "When and how long the user usually focuses: lengths, times of day, weekdays.", [:]),
        tool("get_schedules", "The user's existing MacLock schedules.", [:]),
        tool("propose_focus_blocks", "Proposes the week's focus blocks. The user approves each one.", [
            "blocks": ["type": "array", "items": [
                "type": "object",
                "properties": [
                    "date": ["type": "string", "description": "yyyy-MM-dd"],
                    "start": ["type": "string", "description": "HH:mm, 24-hour"],
                    "end": ["type": "string", "description": "HH:mm, 24-hour"],
                    "title": ["type": "string"],
                    "repeat_weekly": ["type": "boolean"],
                ],
                "required": ["date", "start", "end", "title", "repeat_weekly"],
                "additionalProperties": false,
            ]],
            "summary": ["type": "string"],
        ]),
    ]

    private static func tool(_ name: String, _ description: String, _ properties: [String: JSONValue]) -> JSONValue {
        [
            "name": .string(name),
            "description": .string(description),
            "strict": true,
            "input_schema": [
                "type": "object",
                "properties": .object(properties),
                "required": .array(properties.keys.sorted().map { .string($0) }),
                "additionalProperties": false,
            ],
        ]
    }
}
