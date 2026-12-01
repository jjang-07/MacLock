import Foundation
import Testing

struct PlannerAgentTests {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return c
    }()
    static func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    /// Tuesday Dec 1, 08:00.
    let now = date(1, 8)

    struct FakeCalendar: PlannerEnvironment {
        // Tuesday Dec 1: class 10:00-11:30.
        func events(from: Date, to: Date) async -> [CalendarEvent] {
            [CalendarEvent(title: nil, start: PlannerAgentTests.date(1, 10), end: PlannerAgentTests.date(1, 11, 30), isAllDay: false)]
                .filter { $0.start < to && $0.end > from }
        }
        func focusSummary() async -> String { "Usually 50 min, mornings." }
        func schedules() async -> [Schedule] { [] }
        func progress(_ text: String) async {}
    }

    actor Script {
        var planner: [ClaudeAPI.Reply]
        var checker: [String]
        var plannerCalls = 0
        var checkerCalls = 0
        var sent: [[ClaudeAPI.Message]] = []
        init(planner: [ClaudeAPI.Reply], checker: [String]) { self.planner = planner; self.checker = checker }
        func next(_ role: IntentAgent.Role, _ messages: [ClaudeAPI.Message]) -> ClaudeAPI.Reply {
            if role == .planner { plannerCalls += 1; sent.append(messages); return planner.removeFirst() }
            checkerCalls += 1
            return ClaudeAPI.Reply(text: checker.removeFirst(), stopReason: "end_turn", inputTokens: 0, outputTokens: 0)
        }
    }

    static func propose(_ blocks: [(String, String, String)]) -> ClaudeAPI.Reply {
        let list: [JSONValue] = blocks.map { ["date": .string($0.0), "start": .string($0.1), "end": .string($0.2),
                                               "title": "Essay", "repeat_weekly": false] }
        return IntentAgentTests.reply(IntentAgentTests.toolUse("p", "propose_focus_blocks", ["blocks": .array(list), "summary": "Mornings."]))
    }

    @Test func overlapIsCaughtInCodeThenCheckerThenApproved() async throws {
        let script = Script(
            planner: [
                IntentAgentTests.reply(IntentAgentTests.toolUse("a", "get_calendar_events", ["start_date": "2026-12-01", "end_date": "2026-12-07"]),
                                       IntentAgentTests.toolUse("b", "get_focus_stats"), IntentAgentTests.toolUse("c", "get_schedules")),
                Self.propose([("2026-12-01", "10:30", "12:00")]),               // overlaps the class
                Self.propose([("2026-12-01", "22:30", "23:59")]),               // valid in code, checker objects
                Self.propose([("2026-12-01", "13:00", "14:30"), ("2026-12-02", "09:00", "10:00")]),
            ],
            checker: [#"{"approved":false,"problems":["22:30 is late for a morning person."]}"#, #"{"approved":true,"problems":[]}"#])
        var agent = PlannerAgent { role, _, messages, _, _ in await script.next(role, messages) }
        agent.calendar = Self.calendar

        let result = try await agent.run(goal: "Essay due Friday", now: now, environment: FakeCalendar())

        #expect(result.approvedByChecker && result.rejections == 2)
        #expect(result.blocks.map(\.start) == [Self.date(1, 13), Self.date(2, 9)])
        // The overlap never reached the checker: code caught it first.
        #expect(await script.checkerCalls == 2)
        let codeRejection = await script.sent[2].last!.content.array!.first!
        #expect(codeRejection["is_error"]?.bool == true)
        #expect(codeRejection["content"]?.string?.contains("overlaps") == true)
        // Event titles weren't shared, so the calendar reads "busy".
        let calendarResult = await script.sent[1].last!.content.array!.first!["content"]?.string ?? ""
        #expect(calendarResult.contains("10:00-11:30 busy"))
    }

    @Test func outOfRetriesKeepsOnlyValidBlocks() async throws {
        let bad = Self.propose([("2026-12-01", "10:00", "11:00"), ("2026-12-02", "09:00", "10:00")])
        let read = IntentAgentTests.reply(IntentAgentTests.toolUse("a", "get_calendar_events", ["start_date": "2026-12-01", "end_date": "2026-12-07"]))
        let script = Script(planner: [read, bad, bad, bad], checker: [])
        var agent = PlannerAgent { role, _, messages, _, _ in await script.next(role, messages) }
        agent.calendar = Self.calendar
        let result = try await agent.run(goal: "", now: now, environment: FakeCalendar())
        #expect(result.blocks.map(\.start) == [Self.date(2, 9)])
        #expect(!result.approvedByChecker)
        #expect(result.notes.first?.contains("removed") == true)
    }

    @Test func codeRules() {
        let ok = FocusBlock(title: "A", start: Self.date(2, 9), end: Self.date(2, 10), repeatWeekly: false)
        #expect(FocusBlock.problems([ok], events: [], now: now).isEmpty)
        let tiny = FocusBlock(title: "B", start: Self.date(2, 9), end: Self.date(2, 9, 5), repeatWeekly: false)
        let past = FocusBlock(title: "C", start: Self.date(1, 8, 5), end: Self.date(1, 9), repeatWeekly: false)
        let far = FocusBlock(title: "D", start: Self.date(20, 9), end: Self.date(20, 10), repeatWeekly: false)
        let clash = FocusBlock(title: "E", start: Self.date(2, 9, 30), end: Self.date(2, 11), repeatWeekly: false)
        #expect(FocusBlock.problems([tiny], events: [], now: now).count == 1)
        #expect(FocusBlock.problems([past], events: [], now: now).count == 1)
        #expect(FocusBlock.problems([far], events: [], now: now).count == 1)
        #expect(FocusBlock.problems([ok, clash], events: [], now: now).contains { $0.contains("overlap each other") })
        let allDay = CalendarEvent(title: "Holiday", start: Self.date(2, 0), end: Self.date(3, 0), isAllDay: true)
        #expect(FocusBlock.problems([ok], events: [allDay], now: now).isEmpty)   // all-day events don't block time
    }

    @Test func blocksBecomeSchedules() {
        let once = FocusBlock(title: "Essay", start: Self.date(2, 14), end: Self.date(2, 16), repeatWeekly: false)
        let s = once.schedule(calendar: Self.calendar)
        #expect(s.date == "2026-12-02" && s.weekdays.isEmpty && s.start == 14 * 60 && s.end == 16 * 60)
        #expect(s.activeWindow(at: Self.date(2, 15), calendar: Self.calendar) != nil)
        let weekly = FocusBlock(title: "Review", start: Self.date(2, 9), end: Self.date(2, 10), repeatWeekly: true)
        let w = weekly.schedule(calendar: Self.calendar)
        #expect(w.date == nil && w.weekdays == [4])   // Wednesday
    }

    @Test func placeholderBeforeReadingTheCalendarDoesntCountAsARejection() async throws {
        let placeholder = IntentAgentTests.reply(
            IntentAgentTests.toolUse("a", "get_calendar_events", ["start_date": "2026-12-01", "end_date": "2026-12-07"]),
            IntentAgentTests.toolUse("p", "propose_focus_blocks", ["blocks": [], "summary": "placeholder"]))
        let script = Script(planner: [placeholder, Self.propose([("2026-12-02", "09:00", "10:00")])],
                            checker: [#"{"approved":true,"problems":[]}"#])
        var agent = PlannerAgent { role, _, messages, _, _ in await script.next(role, messages) }
        agent.calendar = Self.calendar
        let result = try await agent.run(goal: "", now: now, environment: FakeCalendar())
        #expect(result.rejections == 0 && result.approvedByChecker)
        #expect(result.blocks.count == 1)
        #expect(await script.checkerCalls == 1)
    }
}
