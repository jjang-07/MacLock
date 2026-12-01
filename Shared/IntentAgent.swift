import Foundation

/// What the session-intent agent can look at and do. The app implements it with real data and
/// UI; tests use a fake.
nonisolated protocol IntentEnvironment: Sendable {
    func installedApps() async -> [BlockConfig.App]
    func blockConfig() async -> BlockConfig
    /// A few lines about recent sessions (typical lengths and times).
    func focusSummary() async -> String
    /// Shows the user a question and waits for their answer.
    func ask(question: String, options: [String]) async -> String
    /// A short status line for the UI, e.g. "Looking at your apps…".
    func progress(_ text: String) async
}

/// Session intent (M18): a planner model uses tools to tailor a session to the user's task, and a
/// second, cheaper checker model reviews each proposal before the user sees it. The plan is then
/// enforced in code (`SessionPlan.enforced`) and needs the user's approval to start.
nonisolated struct IntentAgent: Sendable {
    enum Role: Sendable { case planner, checker }

    /// Sends one request. `schema` is set for the checker (structured output), `tools` for the planner.
    typealias Send = @Sendable (_ role: Role, _ system: String, _ messages: [ClaudeAPI.Message],
                                _ tools: [JSONValue]?, _ schema: JSONValue?) async throws -> ClaudeAPI.Reply

    struct Result: Equatable, Sendable {
        var plan: SessionPlan
        /// From the code checks (`SessionPlan.enforced`) and any checker concerns left at the end.
        var notes: [String]
        /// How many proposals the checker sent back before one passed (for the evaluation).
        var rejections: Int
        var approvedByChecker: Bool
    }

    enum AgentError: Error, LocalizedError, Equatable {
        case noPlan
        var errorDescription: String? { "The AI didn't come up with a plan. Try describing the task differently." }
    }

    let send: Send
    var maxSteps = 12
    var maxQuestions = 4
    var maxRejections = 2

    func run(task: String, environment env: IntentEnvironment) async throws -> Result {
        var questions = 0
        var rejections = 0
        /// The latest checked proposal, returned if the planner stops without a final one.
        var lastProposal: Result?
        var listedApps = false
        var earlyProposals = 0
        let loop = ToolLoop<Result>(send: { try await send(.planner, Self.plannerPrompt, $0, Self.tools, nil) },
                                    maxSteps: maxSteps, nudge: "Please call propose_session with your plan.")
        do {
            return try await loop.run(first: "My task: \(task)") { name, input in
                switch name {
                case "list_installed_apps":
                    listedApps = true
                    await env.progress("Looking at your apps…")
                    return .init(output: await env.installedApps().map { "\($0.name) (\($0.bundleID))" }.joined(separator: "\n"))
                case "get_blocklist":
                    let config = await env.blockConfig()
                    return .init(output: "Always-blocked apps: \(config.apps.map(\.name).joined(separator: ", "))\nAlways-blocked websites: \(config.websites.joined(separator: ", "))")
                case "get_focus_history":
                    await env.progress("Checking your focus history…")
                    return .init(output: await env.focusSummary())
                case "ask_user":
                    guard questions < maxQuestions else {
                        return .init(output: "You've asked enough questions. Propose a plan now with what you know.", isError: true)
                    }
                    questions += 1
                    return .init(output: await env.ask(question: input["question"]?.string ?? "", options: input["options"]?.strings ?? []))
                case "propose_session":
                    // A proposal made before seeing the installed apps is a placeholder: send it back for free.
                    if !listedApps && earlyProposals < 3 {
                        earlyProposals += 1
                        return .init(output: "Call list_installed_apps first, then propose a plan using those apps.", isError: true)
                    }
                    let config = await env.blockConfig()
                    let proposed = Self.plan(from: input, task: task, installed: await env.installedApps())
                    let (safe, notes) = proposed.enforced(against: config)
                    await env.progress("Checking the plan…")
                    let problems = try await check(task: task, plan: safe, config: config)
                    if problems.isEmpty || rejections >= maxRejections {
                        return .init(output: "Plan accepted.",
                                     finish: Result(plan: safe, notes: notes + problems.map { "Checker: \($0)" },
                                                    rejections: rejections, approvedByChecker: problems.isEmpty))
                    }
                    rejections += 1
                    lastProposal = Result(plan: safe, notes: notes + problems.map { "Checker: \($0)" },
                                          rejections: rejections, approvedByChecker: false)
                    await env.progress("Revising the plan…")
                    return .init(output: "The reviewer sent the plan back. Fix these and propose again:\n- " + problems.joined(separator: "\n- "),
                                 isError: true)
                default:
                    return .init(output: "Unknown tool.", isError: true)
                }
            }
        } catch ToolLoop<Result>.LoopError.noResult {
            // Better to show the last plan with the reviewer's concerns than nothing at all.
            if let lastProposal { return lastProposal }
            throw AgentError.noPlan
        }
    }

    /// The checker: reviews a plan against the task and the rules. Returns problems (empty = approved).
    func check(task: String, plan: SessionPlan, config: BlockConfig) async throws -> [String] {
        let allowed = plan.allowedApps.map { $0.isEmpty ? "none besides system apps" : $0.map(\.name).joined(separator: ", ") }
            ?? "all apps except the usual blocklist"
        let summary = """
        Task: \(task)
        Proposed length: \(plan.minutes) min
        Apps allowed: \(allowed)
        Extra websites blocked: \(plan.extraWebsites.isEmpty ? "none" : plan.extraWebsites.joined(separator: ", "))
        Reason given: \(plan.reason)
        Always available (never closed, so not listed above): \(Self.alwaysAvailable)
        Always blocked by the user's own rule (can never be allowed): \(config.apps.map(\.name).joined(separator: ", ")); \(config.websites.joined(separator: ", "))
        """
        let reply = try await send(.checker, Self.checkerPrompt, [.user(summary)], nil, Self.checkerSchema)
        guard let verdict = try? JSONDecoder().decode(JSONValue.self, from: Data(reply.text.utf8)) else { return [] }
        if verdict["approved"]?.bool == true { return [] }
        let problems = verdict["problems"]?.strings ?? []
        return problems.isEmpty ? ["The reviewer didn't approve the plan."] : problems
    }

    /// Reads `propose_session` input. Bundle IDs the model made up (not installed) are dropped.
    static func plan(from input: JSONValue, task: String, installed: [BlockConfig.App]) -> SessionPlan {
        let byID = Dictionary(installed.map { ($0.bundleID, $0) }, uniquingKeysWith: { a, _ in a })
        let allowOnly = input["block_all_other_apps"]?.bool ?? true
        let apps = input["allowed_app_bundle_ids"]?.strings.compactMap { byID[$0] } ?? []
        return SessionPlan(task: task, minutes: Int(input["minutes"]?.number ?? 50),
                           allowedApps: allowOnly ? apps : nil,
                           extraWebsites: input["extra_websites"]?.strings ?? [],
                           reason: input["reason"]?.string ?? "")
    }

    // MARK: Prompts and tools

    static let plannerPrompt = """
    You plan a focus session in MacLock, a macOS app that hard-locks distractions for a set time. \
    Sessions can't be ended early, so the plan must let the user do their task and nothing else.

    Steps: call get_blocklist and list_installed_apps, and get_focus_history to see what lengths suit them. \
    Then ask the user 2 to 4 short questions with ask_user, one at a time, each with 2-4 short options, \
    about what you can't tell from the task. Good topics:
    - which app they'll do the work in (offer the likely installed ones);
    - whether they need a browser for research or references, and which one;
    - whether they want music (offer the music apps they have, and "No music");
    - whether they need to reach anyone (for example Slack or Messages for a group project), if the task suggests it;
    - how long they want to focus, if their history doesn't make it clear.
    Skip questions the task already answers. Then call propose_session.

    In the plan: allow only installed apps the task really needs, plus anything they said yes to, using \
    exact bundle IDs; with block_all_other_apps true, everything else is closed. Never allow apps on the \
    always-blocked list (if they asked for one, say in the reason that it stays blocked). Pick a length from \
    their answer, the task and their history (5-480 minutes). Add extra websites only if they're distractions \
    likely for this task (for example a streaming site during an essay), never sites the task needs. \
    Give a one or two sentence reason in plain language.
    """

    static let checkerPrompt = """
    You review a focus-session plan made by another AI for MacLock, an app that hard-locks distractions. \
    The session can't be ended early, so a bad plan either leaves distractions open or blocks something the \
    user needs. Approve the plan unless it has a real problem:
    - an allowed app that is clearly a distraction for this task (games, social media, chat unrelated to the task);
    - an app the task obviously needs is missing (for example no browser or editor for a writing task);
    - a blocked extra website the task needs;
    - a length far off for the task (for example 8 hours for "reply to two emails");
    - a reason that is misleading or doesn't match the plan.
    Two things are rules, not problems: apps on the always-blocked list can never be allowed (even if the task \
    mentions them; the plan should just say so), and the always-available apps (Finder, Terminal, Xcode, System \
    Settings) are open in every session even though they aren't listed.
    List each problem in one short sentence. Don't nitpick.
    """

    /// Names of the protected apps that stay open in every session, for the checker.
    static let alwaysAvailable = "Finder, System Settings, Terminal, Xcode"

    static let checkerSchema: JSONValue = [
        "type": "object",
        "properties": [
            "approved": ["type": "boolean"],
            "problems": ["type": "array", "items": ["type": "string"]],
        ],
        "required": ["approved", "problems"],
        "additionalProperties": false,
    ]

    static let tools: [JSONValue] = [
        tool("list_installed_apps", "Lists the apps installed on this Mac, as 'Name (bundle ID)' lines.", [:]),
        tool("get_blocklist", "The apps and websites the user always blocks during sessions.", [:]),
        tool("get_focus_history", "A summary of the user's recent sessions: how long and when.", [:]),
        tool("ask_user", "Asks the user one short question and returns their answer. Use 2-4 times.", [
            "question": ["type": "string"],
            "options": ["type": "array", "items": ["type": "string"], "description": "2-4 short answers to pick from."],
        ]),
        tool("propose_session", "Proposes the session. The user reviews it before anything is locked.", [
            "minutes": ["type": "integer"],
            "block_all_other_apps": ["type": "boolean", "description": "true: close every app not in allowed_app_bundle_ids."],
            "allowed_app_bundle_ids": ["type": "array", "items": ["type": "string"]],
            "extra_websites": ["type": "array", "items": ["type": "string"], "description": "Domains to block for this session only."],
            "reason": ["type": "string"],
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
