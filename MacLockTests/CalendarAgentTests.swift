import Foundation
import Testing

/// The calendar agent's code half: finding missed and clashing blocks, free slots, and picking one.
struct CalendarAgentTests {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return c
    }()
    /// December 2026; Dec 14 is a Monday.
    static func at(_ day: Int, _ h: Int, _ m: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
    }
    static func once(_ name: String, day: Int, _ h: Int, _ m: Int, minutes: Int) -> Schedule {
        Schedule(name: name, weekdays: [], start: h * 60 + m, end: h * 60 + m + minutes, date: Schedule.dayString(at(day, 0), calendar: calendar))
    }
    static func event(_ day: Int, _ h: Int, _ eh: Int, _ title: String = "Meeting", mine: Bool = false) -> CalendarEvent {
        CalendarEvent(title: title, start: at(day, h), end: at(day, eh), isAllDay: false, isMacLock: mine)
    }

    @Test func blockWithNoSessionIsMissed() {
        let block = Self.once("Essay", day: 14, 9, 0, minutes: 60)
        let issues = CalendarAgent.issues(schedules: [block], events: [], records: [], session: nil, now: Self.at(14, 12), calendar: Self.calendar)
        #expect(issues.map(\.kind) == [.missed])
        #expect(issues.first?.window.start == Self.at(14, 9))
    }

    @Test func blockWithASessionIsNotMissed() {
        let block = Self.once("Essay", day: 14, 9, 0, minutes: 60)
        let record = FocusRecord(start: Self.at(14, 9, 5), end: Self.at(14, 10), source: .schedule)
        #expect(CalendarAgent.issues(schedules: [block], events: [], records: [record], session: nil, now: Self.at(14, 12), calendar: Self.calendar).isEmpty)
    }

    @Test func oldMissesAreIgnored() {
        let block = Self.once("Essay", day: 12, 9, 0, minutes: 60)
        #expect(CalendarAgent.issues(schedules: [block], events: [], records: [], session: nil, now: Self.at(14, 12), calendar: Self.calendar).isEmpty)
    }

    @Test func missedWeeklyBlockIsFound() {
        let weekly = Schedule(name: "Gym-free study", weekdays: [2], start: 9 * 60, end: 10 * 60)   // Mondays
        let issues = CalendarAgent.issues(schedules: [weekly], events: [], records: [], session: nil, now: Self.at(14, 12), calendar: Self.calendar)
        #expect(issues.count == 1 && issues[0].kind == .missed)
    }

    @Test func newEventOnAnUpcomingBlockIsAConflict() {
        let block = Self.once("Exam review", day: 15, 14, 0, minutes: 90)
        let issues = CalendarAgent.issues(schedules: [block], events: [Self.event(15, 15, 16, "Dentist")], records: [], session: nil,
                                          now: Self.at(14, 12), calendar: Self.calendar)
        #expect(issues.map(\.kind) == [.conflict(event: "Dentist")])
    }

    @Test func ownEventsAndAllDayEventsAreNotConflicts() {
        let block = Self.once("Exam review", day: 15, 14, 0, minutes: 90)
        let allDay = CalendarEvent(title: "Holiday", start: Self.at(15, 0), end: Self.at(16, 0), isAllDay: true)
        let issues = CalendarAgent.issues(schedules: [block], events: [Self.event(15, 14, 16, mine: true), allDay], records: [], session: nil,
                                          now: Self.at(14, 12), calendar: Self.calendar)
        #expect(issues.isEmpty)
    }

    @Test func blocksAboutToStartArentMoved() {
        let block = Self.once("Soon", day: 14, 12, 5, minutes: 60)
        #expect(CalendarAgent.issues(schedules: [block], events: [Self.event(14, 12, 13)], records: [], session: nil,
                                     now: Self.at(14, 12), calendar: Self.calendar).isEmpty)
    }

    @Test func freeSlotsAvoidEventsBuffersAndOtherBlocks() {
        let events = [Self.event(14, 13, 15)]
        let other = Self.once("Other", day: 14, 16, 0, minutes: 60)
        let slots = CalendarAgent.freeSlots(minutes: 60, events: events, schedules: [other], after: Self.at(14, 12),
                                            days: 0, perDay: 5, calendar: Self.calendar)
        #expect(!slots.isEmpty)
        for slot in slots {
            #expect(slot.start >= Self.at(14, 12, 15))                                     // not within the lock lead
            #expect(!slot.intersects(DateInterval(start: Self.at(14, 12, 45), end: Self.at(14, 15, 15))) || slot.end == Self.at(14, 12, 45))
            #expect(slot.end <= Self.at(14, 16) || slot.start >= Self.at(14, 17))           // clear of the other block
            #expect(slot.end <= Self.at(14, 22))
        }
    }

    @Test func aiChoosesAmongTheSlots() async {
        let issue = AgentIssue(kind: .missed, schedule: Self.once("Essay", day: 14, 9, 0, minutes: 60),
                               window: DateInterval(start: Self.at(14, 9), duration: 3600))
        let slots = [DateInterval(start: Self.at(14, 15), duration: 3600), DateInterval(start: Self.at(14, 18), duration: 3600)]
        let pick: IntentAgent.Send = { _, _, _, _, _ in
            ClaudeAPI.Reply(text: #"{"choice":1,"reason":"Evenings suit you."}"#, stopReason: "end_turn", inputTokens: 0, outputTokens: 0)
        }
        let s = await CalendarAgent.suggest(for: issue, slots: slots, focus: "", send: pick, calendar: Self.calendar)
        #expect(s.newWindow == slots[1] && s.reason == "Evenings suit you.")

        // A made-up slot number falls back to the first slot; no AI means the first slot too.
        let bad: IntentAgent.Send = { _, _, _, _, _ in
            ClaudeAPI.Reply(text: #"{"choice":7,"reason":"x"}"#, stopReason: "end_turn", inputTokens: 0, outputTokens: 0)
        }
        #expect(await CalendarAgent.suggest(for: issue, slots: slots, focus: "", send: bad, calendar: Self.calendar).newWindow == slots[0])
        #expect(await CalendarAgent.suggest(for: issue, slots: slots, focus: "", send: nil, calendar: Self.calendar).newWindow == slots[0])
        // No slots: nothing to move to.
        #expect(await CalendarAgent.suggest(for: issue, slots: [], focus: "", send: pick, calendar: Self.calendar).newWindow == nil)
    }
}
