import Foundation
import Testing

/// Runs the session-intent agent against scripted model replies, so the loop, the tools, the
/// checker and the code checks are tested without the network.
struct IntentAgentTests {
    actor FakeEnvironment: IntentEnvironment {
        var asked: [String] = []
        var answer = "Yes, Spotify for music"
        func installedApps() async -> [BlockConfig.App] {
            [.init(bundleID: "com.google.Chrome", name: "Google Chrome"),
             .init(bundleID: "com.spotify.client", name: "Spotify"),
             .init(bundleID: "com.apple.MobileSMS", name: "Messages"),
             .init(bundleID: "com.valvesoftware.steam", name: "Steam")]
        }
        func blockConfig() async -> BlockConfig {
            BlockConfig(apps: [.init(bundleID: "com.apple.MobileSMS", name: "Messages")], websites: ["youtube.com"])
        }
        func focusSummary() async -> String { "Usually 50-minute sessions in the morning." }
        func ask(question: String, options: [String]) async -> String { asked.append(question); return answer }
        func progress(_ text: String) async {}
    }

    /// Scripted replies, one per call, recording what was sent.
    actor Script {
        var planner: [ClaudeAPI.Reply]
        var checker: [String]
        var sentToPlanner: [[ClaudeAPI.Message]] = []
        var checkerInputs: [String] = []
        init(planner: [ClaudeAPI.Reply], checker: [String]) { self.planner = planner; self.checker = checker }
        func next(_ role: IntentAgent.Role, _ messages: [ClaudeAPI.Message]) -> ClaudeAPI.Reply {
            switch role {
            case .planner:
                sentToPlanner.append(messages)
                return planner.removeFirst()
            case .checker:
                checkerInputs.append(messages.first?.content.string ?? "")
                return ClaudeAPI.Reply(text: checker.removeFirst(), stopReason: "end_turn", inputTokens: 0, outputTokens: 0)
            }
        }
    }

    static func toolUse(_ id: String, _ name: String, _ input: JSONValue = [:]) -> JSONValue {
        ["type": "tool_use", "id": .string(id), "name": .string(name), "input": input]
    }

    static func reply(_ blocks: JSONValue...) -> ClaudeAPI.Reply {
        ClaudeAPI.Reply(content: blocks, text: "", stopReason: "tool_use", inputTokens: 0, outputTokens: 0)
    }

    static let firstPlan: JSONValue = [
        "minutes": 90, "block_all_other_apps": true,
        "allowed_app_bundle_ids": ["com.google.Chrome", "com.valvesoftware.steam", "com.apple.MobileSMS", "com.made.up"],
        "extra_websites": ["netflix.com"], "reason": "Essay writing in Chrome.",
    ]
    static let secondPlan: JSONValue = [
        "minutes": 90, "block_all_other_apps": true,
        "allowed_app_bundle_ids": ["com.google.Chrome", "com.spotify.client", "com.apple.MobileSMS"],
        "extra_websites": ["https://www.netflix.com"], "reason": "Essay writing in Chrome, with music.",
    ]

    @Test func plansAsksGetsCheckedAndRevises() async throws {
        let script = Script(
            planner: [
                Self.reply(Self.toolUse("t1", "get_blocklist"), Self.toolUse("t2", "list_installed_apps")),
                Self.reply(Self.toolUse("t3", "ask_user", ["question": "Do you need music?", "options": ["Spotify", "No music"]])),
                Self.reply(Self.toolUse("t4", "propose_session", Self.firstPlan)),
                Self.reply(Self.toolUse("t5", "propose_session", Self.secondPlan)),
            ],
            checker: [
                #"{"approved":false,"problems":["Steam is a game launcher and isn't needed for an essay."]}"#,
                #"{"approved":true,"problems":[]}"#,
            ])
        let env = FakeEnvironment()
        let agent = IntentAgent { role, _, messages, _, _ in await script.next(role, messages) }

        let result = try await agent.run(task: "Write my CS193T essay", environment: env)

        // The user was asked once, and the final plan passed the checker after one rejection.
        #expect(await env.asked == ["Do you need music?"])
        #expect(result.rejections == 1 && result.approvedByChecker)
        // Code checks still apply: Messages (blocklisted) removed even though the AI allowed it.
        #expect(result.plan.allowedApps?.map(\.bundleID) == ["com.google.Chrome", "com.spotify.client"])
        #expect(result.notes == ["Messages is on your blocklist, so it stays blocked."])
        #expect(result.plan.extraWebsites == ["netflix.com"])
        #expect(result.plan.minutes == 90)

        // Both parallel tool results went back in a single user message, tagged with their IDs.
        let sent = await script.sentToPlanner
        let toolResults = sent[1].last!.content.array!
        #expect(toolResults.map { $0["tool_use_id"]?.string } == ["t1", "t2"])
        // The rejection reached the planner as an error result.
        let rejection = sent[3].last!.content.array!.first!
        #expect(rejection["is_error"]?.bool == true)
        #expect(rejection["content"]?.string?.contains("Steam") == true)
        // The made-up bundle ID never reached the checker.
        #expect(await script.checkerInputs.first?.contains("com.made.up") == false)
    }

    @Test func questionsAreCappedAtFour() async throws {
        let ask = Self.toolUse("q", "ask_user", ["question": "More?", "options": ["Yes", "No"]])
        let script = Script(
            planner: [Self.reply(Self.toolUse("l0", "list_installed_apps"))] + Array(repeating: Self.reply(ask), count: 5)
                + [Self.reply(Self.toolUse("p", "propose_session", Self.secondPlan))],
            checker: [#"{"approved":true,"problems":[]}"#])
        let env = FakeEnvironment()
        let agent = IntentAgent { role, _, messages, _, _ in await script.next(role, messages) }
        _ = try await agent.run(task: "Essay", environment: env)
        #expect(await env.asked.count == 4)
        let fifth = await script.sentToPlanner[6].last!.content.array!.first!
        #expect(fifth["is_error"]?.bool == true)
    }

    @Test func givesUpAfterTwoRejectionsButShowsTheConcerns() async throws {
        let propose = Self.reply(Self.toolUse("p", "propose_session", Self.secondPlan))
        let no = #"{"approved":false,"problems":["Too long."]}"#
        let script = Script(planner: [Self.reply(Self.toolUse("l0", "list_installed_apps")), propose, propose, propose], checker: [no, no, no])
        let agent = IntentAgent { role, _, messages, _, _ in await script.next(role, messages) }
        let result = try await agent.run(task: "Reply to two emails", environment: FakeEnvironment())
        #expect(result.rejections == 2 && !result.approvedByChecker)
        #expect(result.notes.contains("Checker: Too long."))
    }

    @Test func noPlanIsAnError() async {
        let text = ClaudeAPI.Reply(content: [["type": "text", "text": "Sure!"]], text: "Sure!", stopReason: "end_turn", inputTokens: 0, outputTokens: 0)
        let script = Script(planner: [text, text], checker: [])
        let agent = IntentAgent { role, _, messages, _, _ in await script.next(role, messages) }
        await #expect(throws: IntentAgent.AgentError.noPlan) {
            try await agent.run(task: "Essay", environment: FakeEnvironment())
        }
    }

    @Test func toolDefinitionsAreStrict() {
        for tool in IntentAgent.tools {
            #expect(tool["strict"]?.bool == true)
            #expect(tool["input_schema"]?["additionalProperties"]?.bool == false)
        }
        let propose = IntentAgent.tools.first { $0["name"]?.string == "propose_session" }!
        #expect(propose["input_schema"]?["required"]?.strings.count == 5)
    }

    @Test func plannerGivingUpReturnsTheLastProposalWithConcerns() async throws {
        let text = ClaudeAPI.Reply(content: [["type": "text", "text": "I can't make this work."]], text: "I can't make this work.",
                                   stopReason: "end_turn", inputTokens: 0, outputTokens: 0)
        let script = Script(planner: [Self.reply(Self.toolUse("l0", "list_installed_apps")), Self.reply(Self.toolUse("p", "propose_session", Self.secondPlan)), text, text],
                            checker: [#"{"approved":false,"problems":["Needs Discord."]}"#])
        let agent = IntentAgent { role, _, messages, _, _ in await script.next(role, messages) }
        let result = try await agent.run(task: "Study with my group on Discord", environment: FakeEnvironment())
        #expect(!result.approvedByChecker && result.rejections == 1)
        #expect(result.notes.contains("Checker: Needs Discord."))
        #expect(result.plan.allowedApps?.map(\.bundleID) == ["com.google.Chrome", "com.spotify.client"])
    }

    @Test func checkerIsToldTheRules() {
        #expect(IntentAgent.checkerPrompt.contains("always-blocked list can never be allowed"))
    }

    @Test func proposingBeforeListingAppsIsSentBack() async throws {
        let script = Script(
            planner: [Self.reply(Self.toolUse("p", "propose_session", Self.secondPlan)),
                      Self.reply(Self.toolUse("l", "list_installed_apps")),
                      Self.reply(Self.toolUse("p2", "propose_session", Self.secondPlan))],
            checker: [#"{"approved":true,"problems":[]}"#])
        let agent = IntentAgent { role, _, messages, _, _ in await script.next(role, messages) }
        let result = try await agent.run(task: "Essay", environment: FakeEnvironment())
        #expect(result.rejections == 0 && result.approvedByChecker)
        #expect(await script.checkerInputs.count == 1)
    }
}
