import Foundation
import Testing

struct DistractionPatternsTests {
    let start = Date(timeIntervalSince1970: 1_000_000)
    func attempt(_ minutes: Double, _ kind: BlockedAttempt.Kind, _ app: String? = nil) -> BlockedAttempt {
        BlockedAttempt(time: start.addingTimeInterval(minutes * 60), kind: kind, detail: app, sessionStart: start)
    }

    @Test func countsByKindTimeAndApp() {
        let attempts = [attempt(1, .clockClick), attempt(2, .clockClick), attempt(4, .app, "Messages"),
                        attempt(15, .app, "Messages"), attempt(40, .app, "Discord"), attempt(70, .shortcut)]
        let record = FocusRecord(start: start, end: start.addingTimeInterval(2 * 3600))
        let p = DistractionPatterns(attempts: attempts, records: [record])
        #expect(p.total == 6)
        #expect(p.byKind.map(\.count) == [2, 1, 0, 3])
        #expect(p.byMinute.map(\.count) == [3, 1, 1, 1])
        #expect(p.topApps == [.init(label: "Messages", count: 2), .init(label: "Discord", count: 1)])
        #expect(p.perHour == 3)
        #expect(p.sessions == 1)
        #expect(p.summary.contains("6 blocked attempts (3.0 per focused hour)"))
        #expect(p.summary.contains("First 10 min: 3"))
        #expect(p.summary.contains("Apps tried most: Messages (2), Discord (1)."))
    }

    @Test func emptyIsQuiet() {
        let p = DistractionPatterns(attempts: [], records: [])
        #expect(p.total == 0 && p.perHour == 0)
        #expect(p.summary == "No blocked attempts.")
    }

    @Test func logRoundTrips() {
        let a = attempt(3, .app, "Discord")
        var data = a.logLine()!
        data.append(Data("garbage\n".utf8))
        #expect(BlockedAttempt.parseLog(data) == [a])
    }
}
