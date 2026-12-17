import Foundation

/// A change the assistant proposes. Shown as a card; nothing happens until the user taps Apply.
/// Every kind only makes the lock stricter: the assistant can't unblock anything or end a session.
nonisolated enum ChatAction: Equatable, Sendable {
    case blockWebsites([String])
    case blockApps([BlockConfig.App])
    case addSchedule(Schedule)
    case startSession(minutes: Int, task: String)
}

/// What the assistant can look at, and where its proposals go. The app implements it.
nonisolated protocol ChatEnvironment: Sendable {
    /// Focus totals, streaks, habits and blocked attempts, as text.
    func focusReport() async -> String
    func blockConfig() async -> BlockConfig
    func installedApps() async -> [BlockConfig.App]
    func events(from: Date, to: Date) async -> [CalendarEvent]
    /// Whether a session is running, and until when.
    func sessionStatus() async -> String
    /// Shows a proposed change to the user as a card.
    func propose(_ action: ChatAction) async
    func progress(_ text: String) async
}

/// The Assistant tab (M23): a free-form chat with tools to read the user's focus data, rules and
/// calendar, and to propose changes. Unlike the other agents it isn't steered toward one output;
/// it answers until it has nothing left to call, and keeps the whole conversation as context.
nonisolated struct ChatAgent: Sendable {
    let send: @Sendable (_ system: String, _ messages: [ClaudeAPI.Message], _ tools: [JSONValue]) async throws -> ClaudeAPI.Reply
    var calendar: Calendar = .current
    var maxSteps = 10

    /// Answers the last user message in `history`. Returns the reply text and the conversation
    /// with every step added (tool calls included), to send back next turn.
    func reply(history: [ClaudeAPI.Message], now: Date, environment env: ChatEnvironment) async throws
        -> (text: String, history: [ClaudeAPI.Message]) {
        var messages = history
        let system = Self.prompt(now: now, calendar: calendar)
        for _ in 0..<maxSteps {
            let reply = try await send(system, messages, Self.tools)
            messages.append(ClaudeAPI.Message(role: "assistant", content: .array(reply.content)))
            let calls = reply.content.filter { $0["type"]?.string == "tool_use" }
            guard !calls.isEmpty else { return (reply.text, messages) }
            var results: [JSONValue] = []
            for call in calls {
                let (output, isError) = await handle(call["name"]?.string ?? "", call["input"] ?? [:], now: now, env: env)
                var result: [String: JSONValue] = ["type": "tool_result", "tool_use_id": call["id"] ?? "", "content": .string(output)]
                if isError { result["is_error"] = true }
                results.append(.object(result))
            }
            messages.append(ClaudeAPI.Message(role: "user", content: .array(results)))
        }
        return ("I've done what I can for now. Ask me to continue if there's more.", messages)
    }

    func handle(_ name: String, _ input: JSONValue, now: Date, env: ChatEnvironment) async -> (String, Bool) {
        switch name {
        case "get_focus_report":
            await env.progress("Looking at your focus history…")
            return (await env.focusReport(), false)
        case "get_rules":
            let config = await env.blockConfig()
            let schedules = config.schedules.filter { !$0.isPast(at: now, calendar: calendar) }
            return ("""
            Blocked apps: \(config.apps.map(\.name).joined(separator: ", "))
            Blocked websites: \(config.websites.joined(separator: ", "))
            Schedules: \(schedules.isEmpty ? "none" : schedules.map(PlannerAgent.describe).joined(separator: "; "))
            Session: \(await env.sessionStatus())
            """, false)
        case "list_installed_apps":
            return (await env.installedApps().map { "\($0.name) (\($0.bundleID))" }.joined(separator: "\n"), false)
        case "get_calendar_events":
            await env.progress("Reading your calendar…")
            let from = Schedule.day(from: input["start_date"]?.string ?? "", calendar: calendar) ?? calendar.startOfDay(for: now)
            var to = Schedule.day(from: input["end_date"]?.string ?? "", calendar: calendar) ?? calendar.date(byAdding: .day, value: 7, to: from)!
            to = min(calendar.date(byAdding: .day, value: 1, to: to)!, calendar.date(byAdding: .day, value: 31, to: from)!)
            let events = await env.events(from: from, to: to)
            return (events.isEmpty ? "No events." : events.map { PlannerAgent.describe($0, calendar) }.joined(separator: "\n"), false)

        case "propose_block_websites":
            let config = await env.blockConfig()
            let sites = Set((input["domains"]?.strings ?? []).compactMap(HostsFile.normalize)).subtracting(config.websites).sorted()
            guard !sites.isEmpty else { return ("Those sites are already blocked (or aren't valid domains).", true) }
            await env.propose(.blockWebsites(sites))
            return ("Shown to the user as a card; it applies when they tap Apply.", false)
        case "propose_block_apps":
            let config = await env.blockConfig()
            let installed = Dictionary(await env.installedApps().map { ($0.bundleID, $0) }, uniquingKeysWith: { a, _ in a })
            let apps = (input["bundle_ids"]?.strings ?? []).compactMap { installed[$0] }.filter { !config.appBundleIDs.contains($0.bundleID) }
            guard !apps.isEmpty else { return ("None of those are installed apps that aren't already blocked. Use exact bundle IDs from list_installed_apps.", true) }
            await env.propose(.blockApps(apps))
            return ("Shown to the user as a card; it applies when they tap Apply.", false)
        case "propose_schedule":
            switch Self.schedule(from: input, now: now, calendar: calendar) {
            case .success(let schedule):
                await env.propose(.addSchedule(schedule))
                return ("Shown to the user as a card; it applies when they tap Apply.", false)
            case .failure(let problem):
                return (problem.message, true)
            }
        case "propose_session":
            let minutes = Int(input["minutes"]?.number ?? 0)
            guard SessionPlan.minutes.contains(minutes) else { return ("Sessions are 5 to 480 minutes.", true) }
            await env.propose(.startSession(minutes: minutes, task: String((input["task"]?.string ?? "").prefix(100))))
            return ("Shown to the user as a card; the session starts only if they tap Lock In.", false)
        default:
            return ("Unknown tool.", true)
        }
    }

    struct Problem: Error { let message: String }

    /// A one-time (date) or weekly (weekdays) schedule from tool input, checked in code.
    static func schedule(from input: JSONValue, now: Date, calendar: Calendar) -> Result<Schedule, Problem> {
        func minutes(_ s: String?) -> Int? {
            let p = (s ?? "").split(separator: ":").compactMap { Int($0) }
            return p.count == 2 && (0..<24).contains(p[0]) && (0..<60).contains(p[1]) ? p[0] * 60 + p[1] : nil
        }
        guard let start = minutes(input["start"]?.string), let end = minutes(input["end"]?.string), start != end else {
            return .failure(Problem(message: "start and end must be different HH:mm times."))
        }
        let name = String((input["name"]?.string ?? "Focus").prefix(60))
        let date = input["date"]?.string ?? ""
        let weekdays = Set((input["weekdays"]?.array ?? []).compactMap { $0.number.map(Int.init) }.filter { (1...7).contains($0) })
        var schedule: Schedule
        if !date.isEmpty {
            guard Schedule.day(from: date, calendar: calendar) != nil else { return .failure(Problem(message: "date must be yyyy-MM-dd.")) }
            schedule = Schedule(name: name, weekdays: [], start: start, end: end, date: date)
            guard !schedule.isPast(at: now, calendar: calendar) else { return .failure(Problem(message: "That time has already passed.")) }
        } else {
            guard !weekdays.isEmpty else { return .failure(Problem(message: "Give a date for a one-time block, or weekdays (1 = Sunday … 7 = Saturday) for a weekly one.")) }
            schedule = Schedule(name: name, weekdays: weekdays, start: start, end: end)
        }
        guard schedule.durationMinutes <= 8 * 60 else { return .failure(Problem(message: "Blocks are at most 8 hours.")) }
        return .success(schedule)
    }

    // MARK: Prompt and tools

    static func prompt(now: Date, calendar: Calendar) -> String {
        """
        You are the assistant inside MacLock, a macOS focus app that hard-locks distractions (apps, websites, \
        Notification Center) for a set time. Sessions can't be ended early. Users talk to you freely: questions \
        about their focus, analysis of their habits, help planning, or changes to their setup.

        Now: \(PlannerAgent.stamp(now, calendar)) (\(calendar.timeZone.identifier)).

        Use the tools to look things up rather than guessing; quote real numbers. To change anything, use a \
        propose_ tool: the user sees a card and taps Apply, so say "I've added a card for…" rather than claiming \
        it's done. You can only make the lock stricter: block more apps or sites, add focus blocks, start a \
        session. You can't unblock anything, remove or shorten schedules, or end a session; if asked, explain \
        how they can do it themselves (Settings → Blocking or Schedules, between sessions). For weekly \
        schedules, weekdays are 1 = Sunday … 7 = Saturday. Keep answers short and friendly, in plain text \
        (simple lists are fine, no tables or headings).
        """
    }

    static let tools: [JSONValue] = [
        tool("get_focus_report", "Focus totals, streaks, the last 14 days, session habits (lengths, times of day) and what the lock blocked this week.", [:]),
        tool("get_rules", "Blocked apps and websites, upcoming schedules, and whether a session is running.", [:]),
        tool("list_installed_apps", "Installed apps as 'Name (bundle ID)' lines.", [:]),
        tool("get_calendar_events", "Events in the user's calendars between two dates (inclusive).", [
            "start_date": ["type": "string", "description": "yyyy-MM-dd"],
            "end_date": ["type": "string", "description": "yyyy-MM-dd"],
        ]),
        tool("propose_block_websites", "Proposes adding websites to the blocklist.", [
            "domains": ["type": "array", "items": ["type": "string"]],
        ]),
        tool("propose_block_apps", "Proposes adding installed apps to the blocklist.", [
            "bundle_ids": ["type": "array", "items": ["type": "string"]],
        ]),
        tool("propose_schedule", "Proposes a focus block: one-time (date set, weekdays empty) or weekly (date empty, weekdays set).", [
            "name": ["type": "string"],
            "date": ["type": "string", "description": "yyyy-MM-dd for a one-time block, or empty."],
            "weekdays": ["type": "array", "items": ["type": "integer"], "description": "1 = Sunday … 7 = Saturday; empty for one-time."],
            "start": ["type": "string", "description": "HH:mm, 24-hour"],
            "end": ["type": "string", "description": "HH:mm, 24-hour"],
        ]),
        tool("propose_session", "Proposes starting a focus session now (the usual blocklist).", [
            "minutes": ["type": "integer"],
            "task": ["type": "string"],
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
