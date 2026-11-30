import Foundation
import Testing

struct FocusStatsTests {
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        c.firstWeekday = 1   // Sunday
        return c
    }()

    /// 2026-11-26 is a Thursday.
    func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    func record(_ day: Int, _ hour: Int, minutes: Int) -> FocusRecord {
        let start = date(day, hour)
        return FocusRecord(start: start, end: start.addingTimeInterval(TimeInterval(minutes * 60)))
    }

    @Test func emptyLogIsAllZero() {
        let stats = FocusStats(records: [], now: date(26, 12), calendar: calendar)
        #expect(stats.today == 0 && stats.thisWeek == 0 && stats.allTime == 0)
        #expect(stats.currentStreak == 0 && stats.longestStreak == 0)
        #expect(stats.lastDays.count == 14)
        #expect(stats.lastDays.last?.date == date(26, 0))
    }

    @Test func totalsForTodayWeekAndAllTime() {
        let records = [
            record(26, 9, minutes: 50), record(26, 14, minutes: 25),   // today (Thu)
            record(23, 10, minutes: 90),                              // Monday, same week
            record(20, 10, minutes: 30),                              // last Friday
        ]
        let stats = FocusStats(records: records, now: date(26, 18), calendar: calendar)
        #expect(stats.today == 75 * 60)
        #expect(stats.thisWeek == 165 * 60)
        #expect(stats.allTime == 195 * 60)
        #expect(stats.sessionCount == 4)
    }

    @Test func sessionAcrossMidnightIsSplitBetweenDays() {
        // 23:00 on the 25th to 01:00 on the 26th.
        let overnight = record(25, 23, minutes: 120)
        let stats = FocusStats(records: [overnight], now: date(26, 12), calendar: calendar)
        #expect(stats.today == 60 * 60)
        #expect(stats.lastDays[12].seconds == 60 * 60)   // the 25th
        #expect(stats.allTime == 120 * 60)
        #expect(stats.currentStreak == 2)
    }

    @Test func currentStreakCountsBackFromTodayOrYesterday() {
        let records = [record(23, 9, minutes: 25), record(24, 9, minutes: 25), record(25, 9, minutes: 25)]
        // Nothing yet today: the streak through yesterday still counts.
        #expect(FocusStats(records: records, now: date(26, 8), calendar: calendar).currentStreak == 3)
        // A missed day breaks it.
        #expect(FocusStats(records: records, now: date(27, 8), calendar: calendar).currentStreak == 0)
        // Today extends it.
        let withToday = records + [record(26, 9, minutes: 25)]
        #expect(FocusStats(records: withToday, now: date(26, 18), calendar: calendar).currentStreak == 4)
    }

    @Test func longestStreakSurvivesGaps() {
        let records = [10, 11, 12, 13, 20, 21].map { record($0, 9, minutes: 25) }
        let stats = FocusStats(records: records, now: date(26, 12), calendar: calendar)
        #expect(stats.longestStreak == 4)
        #expect(stats.currentStreak == 0)
    }

    @Test func ignoresDuplicatesAndUnfinishedSessions() {
        let r = record(26, 9, minutes: 30)
        let future = record(26, 20, minutes: 30)
        let stats = FocusStats(records: [r, r, future], now: date(26, 12), calendar: calendar)
        #expect(stats.today == 30 * 60)
        #expect(stats.sessionCount == 1)
    }

    @Test func logRoundTripsAndSkipsBadLines() {
        let a = record(26, 9, minutes: 30), b = record(26, 11, minutes: 15)
        var data = a.logLine()!
        data.append(Data("not json\n".utf8))
        data.append(b.logLine()!)
        #expect(FocusRecord.parseLog(data) == [a, b])
    }

    @Test func formatsDurations() {
        #expect(FocusStats.format(0) == "0m")
        #expect(FocusStats.format(45 * 60 + 59) == "45m")
        #expect(FocusStats.format(135 * 60) == "2h 15m")
    }
}
