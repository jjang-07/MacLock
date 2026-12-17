import Foundation
import Testing

/// The Assistant's loop and its code checks, with scripted model replies.
struct ChatAgentTests {
    actor Env: ChatEnvironment {
        var proposed: [ChatAction] = []
        func focusReport() async -> String { "Today: 1h 10m." }
        func blockConfig() async -> BlockConfig { BlockConfig(apps: [], websites: ["youtube.com"]) }
        func installedApps() async -> [BlockConfig.App] { [.init(bundleID: "com.valvesoftware.steam", name: "Steam")] }
        func events(from: Date, to: Date) async -> [CalendarEvent] { [] }
        func sessionStatus() async -> String { "No session running." }
        func propose(_ action: ChatAction) async { proposed.append(action) }
        func progress(_ text: String) async {}
    }

    actor Script {
        var replies: [ClaudeAPI.Reply]
        var sent: [[ClaudeAPI.Message]] = []
        init(_ replies: [ClaudeAPI.Reply]) { self.replies = replies }
        func next(_ messages: [ClaudeAPI.Message]) -> ClaudeAPI.Reply { sent.append(messages); return replies.removeFirst() }
    }

    static func text(_ t: String) -> ClaudeAPI.Reply {
        ClaudeAPI.Reply(content: [["type": "text", "text": .string(t)]], text: t, stopReason: "end_turn", inputTokens: 0, outputTokens: 0)
    }

    @Test func runsToolsThenAnswersAndKeepsHistory() async throws {
        let script = Script([
            IntentAgentTests.reply(IntentAgentTests.toolUse("a", "get_focus_report"),
                                   IntentAgentTests.toolUse("b", "propose_block_websites", ["domains": ["https://www.CNN.com/x", "youtube.com", "junk"]])),
            Self.text("You focused 1h 10m today. I've added a card to block cnn.com."),
        ])
        let env = Env()
        let agent = ChatAgent { _, messages, _ in await script.next(messages) }
        let (text, history) = try await agent.reply(history: [.user("How am I doing? Also block CNN.")], now: .now, environment: env)
        #expect(text.contains("1h 10m"))
        // Normalized, minus what's already blocked and what isn't a domain.
        #expect(await env.proposed == [.blockWebsites(["cnn.com"])])
        // user, assistant (tools), user (results), assistant (text)
        #expect(history.count == 4)
        let results = history[2].content.array!
        #expect(results.map { $0["tool_use_id"]?.string } == ["a", "b"])
    }

    @Test func appsMustBeInstalledAndNotBlockedAlready() async {
        let env = Env()
        let agent = ChatAgent { _, _, _ in Self.text("") }
        let (_, bad) = await agent.handle("propose_block_apps", ["bundle_ids": ["com.made.up"]], now: .now, env: env)
        #expect(bad)
        let (_, ok) = await agent.handle("propose_block_apps", ["bundle_ids": ["com.valvesoftware.steam"]], now: .now, env: env)
        #expect(!ok)
        #expect(await env.proposed == [.blockApps([.init(bundleID: "com.valvesoftware.steam", name: "Steam")])])
    }

    @Test func schedulesAreCheckedInCode() {
        let cal = Calendar(identifier: .gregorian)
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12))!
        func make(_ input: JSONValue) -> Result<Schedule, ChatAgent.Problem> { ChatAgent.schedule(from: input, now: now, calendar: cal) }
        if case .success(let s) = make(["name": "Study", "date": "2026-12-18", "weekdays": [], "start": "15:00", "end": "16:30"]) {
            #expect(s.date == "2026-12-18" && s.start == 900 && s.durationMinutes == 90)
        } else { Issue.record("valid one-time block refused") }
        if case .success(let s) = make(["name": "Gym-free", "date": "", "weekdays": [2, 4, 9], "start": "09:00", "end": "10:00"]) {
            #expect(s.weekdays == [2, 4])
        } else { Issue.record("valid weekly block refused") }
        #expect((try? make(["name": "x", "date": "2026-12-16", "weekdays": [], "start": "09:00", "end": "10:00"]).get()) == nil)   // past
        #expect((try? make(["name": "x", "date": "", "weekdays": [], "start": "09:00", "end": "10:00"]).get()) == nil)            // no days
        #expect((try? make(["name": "x", "date": "2026-12-18", "weekdays": [], "start": "08:00", "end": "17:30"]).get()) == nil)   // > 8 h
    }

    @Test func sessionLengthIsCheckedAndToolsAreStrict() async {
        let env = Env()
        let agent = ChatAgent { _, _, _ in Self.text("") }
        let (_, tooLong) = await agent.handle("propose_session", ["minutes": 900, "task": "x"], now: .now, env: env)
        #expect(tooLong)
        for tool in ChatAgent.tools { #expect(tool["input_schema"]?["additionalProperties"]?.bool == false) }
        #expect(ChatAgent.prompt(now: .now, calendar: .current).contains("can't unblock anything"))
    }
}
