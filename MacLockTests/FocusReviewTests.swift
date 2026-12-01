import Foundation
import Testing

struct FocusReviewTests {
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return c
    }()

    func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    @Test func promptListsTheLastSevenDaysAndTotalsTheWeekBefore() {
        let records = [
            FocusRecord(start: date(29, 9), end: date(29, 9, 50), source: .schedule),   // this week
            FocusRecord(start: date(24, 14), end: date(24, 14, 25)),                     // this week (Tue)
            FocusRecord(start: date(20, 10), end: date(20, 11)),                         // week before
            FocusRecord(start: date(30, 20), end: date(30, 21)),                         // not finished yet
        ]
        let (text, start, _) = FocusReview.prompt(records: records, now: date(30, 12), calendar: calendar)
        #expect(start == date(24, 0))
        #expect(text.contains("2 sessions, 1h 15m total"))
        #expect(text.contains("- Sun Nov 29, 09:00-09:50, 50 min, started by a schedule"))
        #expect(text.contains("- Tue Nov 24, 14:00-14:25, 25 min, started by hand"))
        #expect(text.contains("The 7 days before: 1 sessions, 1h 0m total."))
        #expect(!text.contains("20:00"))
    }

    @Test func parsesTheModelsJSON() {
        let json = #"{"headline":"A steady week","observations":["Most focus was before noon."],"suggestion":"Try weekdays 9:00-11:00."}"#
        let review = FocusReview.parse(json, periodStart: date(24, 0), periodEnd: date(30, 12), createdAt: date(30, 12))
        #expect(review?.headline == "A steady week")
        #expect(review?.observations == ["Most focus was before noon."])
        #expect(FocusReview.parse("not json", periodStart: .now, periodEnd: .now, createdAt: .now) == nil)
    }

    @Test func requestCarriesTheSchema() throws {
        let request = try ClaudeAPI.request(settings: .defaults, key: "k", system: nil, messages: [.user("x")], schema: FocusReview.schema)
        let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
        let format = (body["output_config"] as? [String: Any])?["format"] as? [String: Any]
        #expect(format?["type"] as? String == "json_schema")
        let schema = format?["schema"] as? [String: Any]
        #expect(schema?["additionalProperties"] as? Bool == false)
        // Without a schema, no output_config is sent.
        let plain = try ClaudeAPI.request(settings: .defaults, key: "k", system: nil, messages: [.user("x")])
        #expect((try JSONSerialization.jsonObject(with: plain.httpBody!) as! [String: Any])["output_config"] == nil)
    }

    @Test func promptIncludesWhatWasBlocked() {
        let session = FocusRecord(start: date(29, 9), end: date(29, 10))
        let attempts = [BlockedAttempt(time: date(29, 9, 3), kind: .app, detail: "Discord", sessionStart: date(29, 9)),
                        BlockedAttempt(time: date(29, 9, 5), kind: .clockClick, sessionStart: date(29, 9)),
                        BlockedAttempt(time: date(10, 9), kind: .clockClick, sessionStart: date(10, 9))]   // too old
        let text = FocusReview.prompt(records: [session], attempts: attempts, now: date(30, 12), calendar: calendar).text
        #expect(text.contains("2 blocked attempts (2.0 per focused hour)"))
        #expect(text.contains("Apps tried most: Discord (1)."))
    }
}
