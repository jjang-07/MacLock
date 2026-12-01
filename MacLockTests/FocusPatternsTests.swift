import Foundation
import Testing

struct FocusPatternsTests {
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        c.locale = Locale(identifier: "en_US_POSIX")
        return c
    }()
    func date(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour))!
    }

    @Test func summarizesLengthsTimesAndDays() {
        let records = [
            FocusRecord(start: date(23, 9), end: date(23, 9).addingTimeInterval(50 * 60)),   // Mon morning
            FocusRecord(start: date(24, 10), end: date(24, 10).addingTimeInterval(25 * 60)), // Tue morning
            FocusRecord(start: date(25, 23), end: date(25, 23).addingTimeInterval(90 * 60)), // Wed night
        ]
        let text = FocusPatterns.summary(records: records, now: date(30, 12), calendar: calendar)
        #expect(text.contains("3 sessions, 2h 45m total"))
        #expect(text.contains("median 50 min, shortest 25 min, longest 90 min"))
        #expect(text.contains("morning (5-12): 2, night (22-5): 1"))
        #expect(text.contains("Mon 1, Tue 1, Wed 1"))
    }

    @Test func saysSoWhenThereIsNothing() {
        #expect(FocusPatterns.summary(records: [], now: date(30, 12), calendar: calendar) == "No completed sessions in the last 30 days.")
    }
}
