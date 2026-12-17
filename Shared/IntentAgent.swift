import Foundation

/// What the session-intent agent can look at and do. The app implements it with real data and
/// UI; tests use a fake.
/// One question for the user, shown on a single page with the others.
nonisolated struct IntentQuestion: Equatable, Sendable, Identifiable {
    var question: String
    var options: [String]
    /// The user can pick several options (e.g. which sites they need).
    var multiple: Bool
    var id: String { question }
}

nonisolated protocol IntentEnvironment: Sendable {
    func installedApps() async -> [BlockConfig.App]
    /// The installed apps that open web links (Safari, Chrome, Arc, Dia, Firefox…).
    func browsers() async -> [BlockConfig.App]
    func blockConfig() async -> BlockConfig
    /// A few lines about recent sessions (typical lengths and times).
    func focusSummary() async -> String
    /// Shows the user all the questions at once and waits for their answers, one per question.
    func ask(_ questions: [IntentQuestion]) async -> [String]
    /// A short status line for the UI, e.g. "Looking at your apps…".
    func progress(_ text: String) async
}

/// Session intent (M18): a planner model tailors a session to the user's task, and a second,
/// cheaper checker model reviews each proposal before the user sees it. The plan is then enforced
/// in code (`SessionPlan.enforced`) and needs the user's approval to start.
///
/// To keep it quick, everything the planner needs to know about the Mac goes in the first message,
/// and it asks all its questions in one batch: one round trip for questions, one for the plan.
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
    var maxSteps = 8
    var maxQuestions = 5
    var maxRejections = 2

    func run(task: String, websiteMode: SessionPlan.WebsiteMode = .blocklist,
             environment env: IntentEnvironment) async throws -> Result {
        await env.progress("Looking at your apps, browsers and focus history…")
        async let installedList = env.installedApps()
        async let browserList = env.browsers()
        async let configValue = env.blockConfig()
        async let history = env.focusSummary()
        let installed = await installedList, browsers = await browserList, config = await configValue
        let context = Self.context(task: task, mode: websiteMode, installed: installed, browsers: browsers,
                                   config: config, history: await history)

        var askedQuestions = false
        var rejections = 0
        /// The latest checked proposal, returned if the planner stops without a final one.
        var lastProposal: Result?
        let loop = ToolLoop<Result>(send: { try await send(.planner, Self.plannerPrompt, $0, Self.tools, nil) },
                                    maxSteps: maxSteps, nudge: "Please call ask_questions or propose_session.")
        await env.progress("Thinking of questions…")
        do {
            return try await loop.run(first: context) { name, input in
                switch name {
                case "ask_questions":
                    guard !askedQuestions else {
                        return .init(output: "You've already asked your questions. Propose a plan now with what you know.", isError: true)
                    }
                    askedQuestions = true
                    let questions = (input["questions"]?.array ?? []).prefix(maxQuestions).compactMap { q -> IntentQuestion? in
                        guard let text = q["question"]?.string, !text.isEmpty else { return nil }
                        return IntentQuestion(question: text, options: Array((q["options"]?.strings ?? []).prefix(8)),
                                              multiple: q["multiple"]?.bool ?? false)
                    }
                    guard !questions.isEmpty else { return .init(output: "No questions given.", isError: true) }
                    let answers = await env.ask(questions)
                    await env.progress("Planning your session…")
                    return .init(output: zip(questions, answers).map { "Q: \($0.question)\nA: \($1)" }.joined(separator: "\n\n"))
                case "propose_session":
                    let proposed = Self.plan(from: input, task: task, mode: websiteMode, installed: installed)
                    let (safe, notes) = proposed.enforced(against: config)
                    await env.progress("Double-checking the plan…")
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

    /// The first message: the task and everything the planner needs to know about this Mac.
    static func context(task: String, mode: SessionPlan.WebsiteMode, installed: [BlockConfig.App], browsers: [BlockConfig.App],
                        config: BlockConfig, history: String) -> String {
        let browserIDs = Set(browsers.map(\.bundleID))
        let apps = installed.map { "\($0.name) (\($0.bundleID))\(browserIDs.contains($0.bundleID) ? " [browser]" : "")" }
        let modeText = mode == .allowlist
            ? "ALLOWLIST: only the websites you list in allowed_websites will load; every other site is blocked."
            : "BLOCKLIST: every website loads except the always-blocked ones and any you add in extra_websites."
        return """
        My task: \(task)

        Website mode I chose: \(modeText)

        Browsers installed (\(browsers.count)): \(browsers.isEmpty ? "none found" : browsers.map(\.name).joined(separator: ", "))

        Always-blocked apps (can never be allowed): \(config.apps.map(\.name).joined(separator: ", "))
        Always-blocked websites (can never be allowed): \(config.websites.joined(separator: ", "))
        Always available in every session (don't list them): \(alwaysAvailable)

        My recent focus sessions: \(history)

        Installed apps:
        \(apps.joined(separator: "\n"))
        """
    }

    /// The checker: reviews a plan against the task and the rules. Returns problems (empty = approved).
    func check(task: String, plan: SessionPlan, config: BlockConfig) async throws -> [String] {
        let allowed = plan.allowedApps.map { $0.isEmpty ? "none besides system apps" : $0.map(\.name).joined(separator: ", ") }
            ?? "all apps except the usual blocklist"
        let summary = """
        Task: \(task)
        Proposed length: \(plan.minutes) min
        Apps allowed: \(allowed)
        \(plan.websiteMode == .allowlist
            ? "Website mode: allowlist. Only these sites load (with their subdomains): \(plan.allowedWebsites.isEmpty ? "none" : plan.allowedWebsites.joined(separator: ", "))"
            : "Website mode: blocklist. Extra websites blocked: \(plan.extraWebsites.isEmpty ? "none" : plan.extraWebsites.joined(separator: ", "))")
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
    static func plan(from input: JSONValue, task: String, mode: SessionPlan.WebsiteMode = .blocklist,
                     installed: [BlockConfig.App]) -> SessionPlan {
        let byID = Dictionary(installed.map { ($0.bundleID, $0) }, uniquingKeysWith: { a, _ in a })
        let apps = input["allowed_app_bundle_ids"]?.strings.compactMap { byID[$0] } ?? []
        return SessionPlan(task: task, minutes: Int(input["minutes"]?.number ?? 50),
                           allowedApps: apps,
                           extraWebsites: mode == .blocklist ? input["extra_websites"]?.strings ?? [] : [],
                           reason: input["reason"]?.string ?? "",
                           websiteMode: mode,
                           allowedWebsites: mode == .allowlist ? input["allowed_websites"]?.strings ?? [] : [])
    }

    // MARK: Prompts and tools

    static let plannerPrompt = """
    You plan a focus session in MacLock, a macOS app that hard-locks distractions for a set time. \
    Sessions can't be ended early, so the plan must let the user do their task and nothing else: every app \
    not in the plan is closed, and websites follow the mode the user chose.

    You get the task, the installed apps (browsers are tagged [browser]), the user's rules and focus history \
    in the first message. Then:

    1. Call ask_questions ONCE with 2 to 5 short questions about what you can't tell from the task. They're \
    shown together on one page, so make each stand on its own, with 2-6 short options (set multiple to true \
    when several can apply). Offer only things actually installed. Good topics:
    - which app they'll do the work in (offer the likely installed ones);
    - which browser they'll use, if any: offer EVERY installed browser by name, plus "No browser";
    - which websites the task needs (multiple: true). In allowlist mode this matters most: offer the likely \
    sites by name (e.g. Google Docs, Canvas, GitHub, Stack Overflow, ChatGPT, Wikipedia, Notion, Gmail);
    - in blocklist mode, which sites tempt them most (multiple: true; e.g. news, shopping, sports, streaming);
    - whether they want music (offer the music apps they have, and "No music");
    - whether they need to reach anyone (Slack, Mail…), if the task suggests it;
    - how long they want to focus, if their history doesn't make it clear.
    Skip questions the task already answers.

    2. Call propose_session. Think it through before you do:
    - Apps: only installed apps the task needs plus anything they said yes to, by exact bundle ID. Include \
    the browser they picked. Never allow always-blocked apps (if they asked for one, say in the reason that it \
    stays blocked).
    - Websites, ALLOWLIST mode: list in allowed_websites every site the task needs AND the domains those sites \
    load from, or they'll break. Think about login, assets and APIs, for example Google Docs needs google.com, \
    docs.google.com, accounts.google.com, gstatic.com, googleapis.com and googleusercontent.com; GitHub needs \
    github.com, githubusercontent.com and githubassets.com. Also include the domains allowed apps need online \
    (Spotify: spotify.com, scdn.co, spotifycdn.com; Slack: slack.com, slack-edge.com, slack-msgs.com). \
    Subdomains are included automatically. Leave extra_websites empty. Never allow sites that are distractions \
    for this task or on the always-blocked list.
    - Websites, BLOCKLIST mode: in extra_websites, block the distractions this user is likely to reach for \
    during this task beyond their usual list (streaming, social, news, shopping, sports, games: whatever they \
    said tempts them), by domain. Never block sites the task needs. Leave allowed_websites empty.
    - Length: from their answer, the task and their history (5-480 minutes).
    - Reason: one or two plain sentences on what stays open and what's blocked.
    """

    static let checkerPrompt = """
    You review a focus-session plan made by another AI for MacLock, an app that hard-locks distractions. \
    The session can't be ended early, so a bad plan either leaves distractions open or blocks something the \
    user needs. Approve the plan unless it has a real problem:
    - an allowed app that is clearly a distraction for this task (games, social media, chat unrelated to the task);
    - an app the task obviously needs is missing (for example no browser or editor for a writing task);
    - blocklist mode: a blocked extra website the task needs;
    - allowlist mode: a site the task obviously needs is missing, a needed site is missing the domains it \
    loads from (for example Google Docs without accounts.google.com or gstatic.com), or a clear distraction is allowed;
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
        tool("ask_questions", "Shows the user all your questions on one page and returns their answers. Call once.", [
            "questions": ["type": "array", "description": "2-5 questions.", "items": [
                "type": "object",
                "properties": [
                    "question": ["type": "string"],
                    "options": ["type": "array", "items": ["type": "string"], "description": "2-6 short answers to pick from."],
                    "multiple": ["type": "boolean", "description": "true if the user can pick several options."],
                ],
                "required": ["question", "options", "multiple"],
                "additionalProperties": false,
            ]],
        ]),
        tool("propose_session", "Proposes the session. The user reviews it before anything is locked.", [
            "minutes": ["type": "integer"],
            "allowed_app_bundle_ids": ["type": "array", "items": ["type": "string"], "description": "Every other app is closed."],
            "allowed_websites": ["type": "array", "items": ["type": "string"], "description": "Allowlist mode only: every domain that may load, including the ones needed sites depend on."],
            "extra_websites": ["type": "array", "items": ["type": "string"], "description": "Blocklist mode only: domains to block for this session, on top of the usual list."],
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
