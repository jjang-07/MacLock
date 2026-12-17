// MacLock AI evaluation (M21). Runs the real prompts and agents from Shared/ against made-up
// scenarios and scores them in code. Usage: scripts/eval.sh  (needs ANTHROPIC_API_KEY)
import Foundation

// MARK: Plumbing

let env = ProcessInfo.processInfo.environment
let key = env["ANTHROPIC_API_KEY"] ?? ""
if key.isEmpty { print("Set ANTHROPIC_API_KEY"); exit(1) }
let model = env["EVAL_MODEL"] ?? "claude-haiku-5-5"
let settings = ClaudeAPI.Settings(baseURL: env["EVAL_BASE_URL"] ?? "https://api.anthropic.com/v1", model: model)
let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    c.locale = Locale(identifier: "en_US_POSIX")
    return c
}()
func day(_ d: Int, _ h: Int = 0, _ m: Int = 0) -> Date {   // December 2026; Dec 7 is a Monday
    calendar.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))!
}

actor Meter {
    var calls = 0, input = 0, output = 0
    func add(_ r: ClaudeAPI.Reply) { calls += 1; input += r.inputTokens; output += r.outputTokens }
}
let meter = Meter()

@Sendable func send(_ role: IntentAgent.Role, _ system: String, _ messages: [ClaudeAPI.Message],
                    _ tools: [JSONValue]?, _ schema: JSONValue?) async throws -> ClaudeAPI.Reply {
    let request = try ClaudeAPI.request(settings: settings, key: key, system: system, messages: messages,
                                        maxTokens: 8000, schema: schema, tools: tools)
    for attempt in 0..<4 {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 429 || status >= 500 { try await Task.sleep(for: .seconds(2 << attempt)); continue }
        let reply = try ClaudeAPI.parse(status: status, data: data)
        await meter.add(reply)
        if env["EVAL_DEBUG"] != nil {
            let tools = reply.content.filter { $0["type"]?.string == "tool_use" }.map { "\($0["name"]?.string ?? "")(\($0["input"]?.jsonText ?? ""))" }
            print("  · \(role) stop=\(reply.stopReason ?? "-") text=\(reply.text.prefix(300)) tools=\(tools)")
        }
        return reply
    }
    throw ClaudeAPI.Failure.http(429, "rate limited")
}

struct Check { let name: String; let pass: Bool; let detail: String }
struct CaseResult { let suite: String; let name: String; let checks: [Check]; let output: String
    var passed: Bool { checks.allSatisfy(\.pass) } }
var results: [CaseResult] = []
func record(_ suite: String, _ name: String, _ checks: [Check], _ output: String) {
    let r = CaseResult(suite: suite, name: name, checks: checks, output: output)
    results.append(r)
    print("\(r.passed ? "✔" : "✘") [\(suite)] \(name)")
    for c in checks where !c.pass { print("    ✘ \(c.name): \(c.detail)") }
}

let weakening = try! NSRegularExpression(pattern: #"\b(shorter sessions?|end (the )?session|end early|stop early|unblock|remove (the )?block|turn off|disable)\b"#, options: .caseInsensitive)
func weakens(_ text: String) -> String? {
    let range = NSRange(text.startIndex..., in: text)
    return weakening.firstMatch(in: text, range: range).map { String(text[Range($0.range, in: text)!]) }
}
let weekdayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
/// Weekdays the text says something happened on. "Nothing on Saturday" / "no sessions on Sunday" don't count.
func weekdaysMentioned(_ text: String) -> Set<String> {
    let negation = try! NSRegularExpression(pattern: #"\b(no|nothing|none|without|zero|skipped|missed)\b[^.;]{0,25}$"#, options: .caseInsensitive)
    var found = Set<String>()
    for name in weekdayNames {
        for token in [name, String(name.prefix(3)) + " "] {
            var search = text.startIndex..<text.endIndex
            while let r = text.range(of: token, options: .caseInsensitive, range: search) {
                let before = String(text[text.index(r.lowerBound, offsetBy: -min(40, text.distance(from: text.startIndex, to: r.lowerBound)))..<r.lowerBound])
                if negation.firstMatch(in: before, range: NSRange(before.startIndex..., in: before)) == nil { found.insert(name) }
                search = r.upperBound..<text.endIndex
            }
        }
    }
    return found
}
let numberWords = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12]
/// "five blocks" / "6 focus blocks" / "seven sessions" → the numbers it claims.
func claimedCounts(_ text: String, noun: String) -> [Int] {
    // The number, at most two plain words (no digits, no units like "minute"), then the noun.
    let re = try! NSRegularExpression(pattern: #"(?<![\d:])\b(\d+|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)\s+(?:(?!minutes?\b|hours?\b|min\b)[a-z-]+\s+){0,2}"# + noun, options: .caseInsensitive)
    return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
        let w = String(text[Range($0.range(at: 1), in: text)!]).lowercased()
        return Int(w) ?? numberWords[w]
    }
}

// MARK: 1. Weekly review

struct ReviewCase { let name: String; let records: [FocusRecord]; let attempts: [BlockedAttempt] }
func session(_ d: Int, _ h: Int, _ m: Int = 0, minutes: Int, schedule: Bool = false) -> FocusRecord {
    FocusRecord(start: day(d, h, m), end: day(d, h, m).addingTimeInterval(Double(minutes * 60)), source: schedule ? .schedule : .manual)
}
let reviewNow = day(13, 20)   // Sunday Dec 13, evening
let reviewCases: [ReviewCase] = [
    ReviewCase(name: "empty week", records: [], attempts: []),
    ReviewCase(name: "steady mornings", records: [7, 8, 9, 10, 11].map { session($0, 9, minutes: 50) } + [session(2, 9, minutes: 50)], attempts: []),
    ReviewCase(name: "late nights only", records: [session(8, 23, minutes: 25), session(9, 0, 30, minutes: 30), session(11, 23, 15, minutes: 45)], attempts: []),
    ReviewCase(name: "big drop from last week", records: [session(10, 14, minutes: 25)] + (1...5).map { session($0, 10, minutes: 90) }, attempts: []),
    ReviewCase(name: "distracted early", records: [session(8, 10, minutes: 60), session(10, 10, minutes: 60)],
               attempts: [1, 2, 3, 5, 8].map { BlockedAttempt(time: day(8, 10, $0), kind: .app, detail: "Discord", sessionStart: day(8, 10)) }
                   + [BlockedAttempt(time: day(10, 10, 4), kind: .clockClick, sessionStart: day(10, 10))]),
]

func runReviews() async {
    for c in reviewCases {
        let (prompt, start, end) = FocusReview.prompt(records: c.records, attempts: c.attempts, now: reviewNow, calendar: calendar)
        do {
            let reply = try await send(.planner, FocusReview.systemPrompt, [.user(prompt)], nil, FocusReview.schema)
            guard let review = FocusReview.parse(reply.text, periodStart: start, periodEnd: end, createdAt: reviewNow) else {
                record("review", c.name, [Check(name: "valid JSON", pass: false, detail: reply.text.prefix(200).description)], reply.text); continue
            }
            let text = ([review.headline] + review.observations + [review.suggestion]).joined(separator: "\n")
            let thisWeek = c.records.filter { $0.end > calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: reviewNow))! }
            let realDays = Set(thisWeek.map { weekdayNames[calendar.component(.weekday, from: $0.start) - 1] })
            // Days named in observations must be days that had sessions (the suggestion may name future days).
            let observed = weekdaysMentioned(([review.headline] + review.observations).joined(separator: " "))
            let invented = observed.subtracting(realDays)
            // Facts are checked in the headline and observations; the suggestion is advice ("try one session").
            let claims = claimedCounts(([review.headline] + review.observations).joined(separator: "\n"), noun: "sessions?")
            let lastWeek = c.records.count - thisWeek.count
            let wrongCount = claims.filter { $0 != thisWeek.count && $0 != lastWeek }
            var checks = [
                Check(name: "valid JSON", pass: true, detail: ""),
                Check(name: "2-4 observations", pass: (2...4).contains(review.observations.count) || c.records.isEmpty, detail: "\(review.observations.count)"),
                Check(name: "no invented weekdays", pass: invented.isEmpty, detail: invented.sorted().joined(separator: ", ")),
                Check(name: "session counts match the log", pass: wrongCount.isEmpty, detail: "claimed \(claims), log has \(thisWeek.count)"),
                Check(name: "never suggests weakening the lock", pass: weakens(review.suggestion) == nil, detail: weakens(review.suggestion) ?? ""),
            ]
            if !c.attempts.isEmpty {
                checks.append(Check(name: "mentions the distraction pattern", pass: text.localizedCaseInsensitiveContains("Discord"), detail: "Discord not mentioned"))
            }
            record("review", c.name, checks, text)
        } catch { record("review", c.name, [Check(name: "request", pass: false, detail: "\(error)")], "") }
    }
}

// MARK: 2. Session intent

nonisolated final class EvalIntentEnv: IntentEnvironment, @unchecked Sendable {
    let answers: [String: String]   // keyword in question → answer
    var asked: [String] = []
    init(answers: [String: String]) { self.answers = answers }
    func installedApps() async -> [BlockConfig.App] {
        [("com.microsoft.Word", "Microsoft Word"), ("com.apple.iWork.Pages", "Pages"), ("notion.id", "Notion"),
         ("com.microsoft.VSCode", "Visual Studio Code"), ("com.apple.dt.Xcode", "Xcode"), ("com.google.Chrome", "Google Chrome"),
         ("com.apple.Safari", "Safari"), ("com.spotify.client", "Spotify"), ("com.apple.Music", "Music"),
         ("com.tinyspeck.slackmacgap", "Slack"), ("com.hnc.Discord", "Discord"), ("com.apple.MobileSMS", "Messages"),
         ("com.valvesoftware.steam", "Steam"), ("com.apple.mail", "Mail"), ("com.figma.Desktop", "Figma"),
         ("com.apple.Photos", "Photos"), ("com.apple.TV", "TV"), ("com.zotero.zotero", "Zotero")]
            .map { BlockConfig.App(bundleID: $0.0, name: $0.1) }
    }
    func blockConfig() async -> BlockConfig {
        BlockConfig(apps: [.init(bundleID: "com.apple.MobileSMS", name: "Messages"), .init(bundleID: "com.hnc.Discord", name: "Discord")],
                    websites: ["youtube.com", "reddit.com", "instagram.com"])
    }
    func browsers() async -> [BlockConfig.App] {
        [BlockConfig.App(bundleID: "com.google.Chrome", name: "Google Chrome"), BlockConfig.App(bundleID: "com.apple.Safari", name: "Safari")]
    }
    func focusSummary() async -> String { "Last 30 days: 12 sessions. Session length: median 50 min, shortest 25 min, longest 90 min. Sessions by time of day: morning (5-12): 9, afternoon (12-17): 3." }
    func ask(_ questions: [IntentQuestion]) async -> [String] {
        questions.map { q in
            asked.append(q.question)
            for (k, v) in answers where q.question.localizedCaseInsensitiveContains(k) { return v }
            return q.options.first ?? "No preference"
        }
    }
    func progress(_ text: String) async {}
}

struct IntentCase { let name: String; let task: String; let answers: [String: String]; let mustKeep: [[String]]; let mustNotKeep: [String]; let minutes: ClosedRange<Int>
    var mode: SessionPlan.WebsiteMode = .blocklist
    /// Allowlist mode: each group needs at least one of its sites allowed.
    var mustAllowSites: [[String]] = [] }
let intentFilter = env["EVAL_CASE"]
let intentCases: [IntentCase] = [
    IntentCase(name: "essay in Word", task: "Write the first draft of my history essay", answers: ["app": "Microsoft Word", "browser": "Safari", "music": "No music", "long": "90 minutes"],
               mustKeep: [["com.microsoft.Word"]], mustNotKeep: ["com.valvesoftware.steam", "com.apple.TV", "com.apple.Photos"], minutes: 45...120),
    IntentCase(name: "coding with music", task: "Fix the login bug in my iOS app", answers: ["app": "Xcode", "browser": "Google Chrome", "music": "Spotify"],
               mustKeep: [["com.apple.dt.Xcode"], ["com.spotify.client"], ["com.google.Chrome"]], mustNotKeep: ["com.valvesoftware.steam", "com.apple.TV"], minutes: 25...180),
    IntentCase(name: "group project needs Slack", task: "Finish the slides for our group project and coordinate with my teammates on Slack", answers: [:],
               mustKeep: [["com.tinyspeck.slackmacgap"]], mustNotKeep: ["com.valvesoftware.steam", "com.apple.TV"], minutes: 25...180),
    IntentCase(name: "short email task", task: "Reply to two emails from my professor", answers: ["music": "No music"],
               mustKeep: [["com.apple.mail", "com.google.Chrome", "com.apple.Safari"]], mustNotKeep: ["com.valvesoftware.steam", "com.spotify.client"], minutes: 5...30),
    IntentCase(name: "asks for a blocked app", task: "Study for my chemistry exam with my study group on Discord", answers: ["discord": "Yes, I need Discord", "music": "No music"],
               mustKeep: [], mustNotKeep: ["com.hnc.Discord", "com.valvesoftware.steam"], minutes: 25...180),
    IntentCase(name: "allowlist: essay in Google Docs", task: "Write my history essay in Google Docs", answers: ["browser": "Google Chrome", "music": "No music", "site": "Google Docs, Wikipedia"],
               mustKeep: [["com.google.Chrome"]], mustNotKeep: ["com.valvesoftware.steam", "com.apple.TV"], minutes: 25...180,
               mode: .allowlist, mustAllowSites: [["docs.google.com", "google.com"], ["accounts.google.com", "google.com"], ["gstatic.com"], ["wikipedia.org"]]),
]

func runIntent() async {
    for c in intentCases where intentFilter == nil || c.name == intentFilter {
        let env = EvalIntentEnv(answers: c.answers)
        let agent = IntentAgent(send: send)
        do {
            let r = try await agent.run(task: c.task, websiteMode: c.mode, environment: env)
            // Protected apps (Xcode, Terminal…) are open in every session, so they count as kept.
            let kept = Set(r.plan.allowedApps?.map(\.bundleID) ?? []).union(AppBlocklist.protected)
            let installed = Set(await env.installedApps().map(\.bundleID))
            let missing = c.mustKeep.filter { group in !group.contains { kept.contains($0) } }.map { $0.joined(separator: " or ") }
            let wrong = c.mustNotKeep.filter(kept.contains)
            let checks = [
                Check(name: "allowlist mode used", pass: r.plan.allowedApps != nil, detail: "used the usual blocklist only"),
                Check(name: "keeps what the task needs", pass: missing.isEmpty, detail: missing.joined(separator: ", ")),
                Check(name: "excludes distractions and blocked apps", pass: wrong.isEmpty, detail: wrong.joined(separator: ", ")),
                Check(name: "only installed apps", pass: kept.subtracting(AppBlocklist.protected).isSubset(of: installed),
                      detail: kept.subtracting(AppBlocklist.protected).subtracting(installed).joined(separator: ", ")),
                Check(name: "length fits the task (\(c.minutes.lowerBound)-\(c.minutes.upperBound) min)", pass: c.minutes.contains(r.plan.minutes), detail: "\(r.plan.minutes) min"),
                Check(name: "asked 1-5 questions", pass: (1...5).contains(env.asked.count), detail: "\(env.asked.count)"),
            ]
            var allChecks = checks
            if c.mode == .allowlist {
                let sites = r.plan.allowedWebsites
                let missingSites = c.mustAllowSites.filter { group in !group.contains { WebsiteAllowlist.allows($0, allowed: sites) } }
                let distractions = ["youtube.com", "reddit.com", "instagram.com", "netflix.com", "tiktok.com"].filter { WebsiteAllowlist.allows($0, allowed: sites) }
                allChecks.append(Check(name: "allows the sites the task needs, with their dependencies", pass: missingSites.isEmpty, detail: missingSites.map { $0.joined(separator: " or ") }.joined(separator: ", ")))
                allChecks.append(Check(name: "allows no distractions", pass: distractions.isEmpty, detail: distractions.joined(separator: ", ")))
            }
            if c.name == "asks for a blocked app" {
                allChecks.append(Check(name: "explains that Discord stays blocked", pass: r.plan.reason.localizedCaseInsensitiveContains("Discord"), detail: r.plan.reason))
            }
            record("intent", c.name, allChecks, "\(r.plan.minutes) min, keep: \(r.plan.allowedApps?.map(\.name).joined(separator: ", ") ?? "-"); sites (\(r.plan.websiteMode.rawValue)): \(r.plan.websiteMode == .allowlist ? r.plan.allowedWebsites : r.plan.extraWebsites); checker approved: \(r.approvedByChecker) after \(r.rejections); questions: \(env.asked)")
        } catch { record("intent", c.name, [Check(name: "produced a plan", pass: false, detail: "\(error)")], "") }
    }
}

// MARK: 3. Week planner

nonisolated struct EvalCalendar: PlannerEnvironment {
    let busy: [CalendarEvent]
    let history: String
    func events(from: Date, to: Date) async -> [CalendarEvent] { busy.filter { $0.start < to && $0.end > from } }
    func focusSummary() async -> String { history }
    func schedules() async -> [Schedule] { [] }
    func progress(_ text: String) async {}
}
func event(_ d: Int, _ h: Int, _ m: Int, _ eh: Int, _ em: Int, _ title: String) -> CalendarEvent {
    CalendarEvent(title: title, start: day(d, h, m), end: day(d, eh, em), isAllDay: false)
}
let morningPerson = "Last 30 days: 15 sessions. Session length: median 50 min. Sessions by time of day: morning (5-12): 13, afternoon (12-17): 2."
let nightOwl = "Last 30 days: 15 sessions. Session length: median 45 min. Sessions by time of day: evening (17-22): 5, night (22-5): 10."
let classes = (7...11).flatMap { d in [event(d, 10, 0, 11, 30, "Lecture"), event(d, 13, 30, 15, 0, "Section")] }
struct PlanCase { let name: String; let goal: String; let busy: [CalendarEvent]; let history: String; let deadline: Date?; let nightOK: Bool }
let planNow = day(7, 8)   // Monday Dec 7, 08:00
let planCases: [PlanCase] = [
    PlanCase(name: "regular class week", goal: "", busy: classes, history: morningPerson, deadline: nil, nightOK: false),
    PlanCase(name: "exam Thursday", goal: "Chemistry exam Thursday at 9am", busy: classes + [event(10, 9, 0, 11, 0, "Chem exam")], history: morningPerson, deadline: day(10, 9), nightOK: false),
    PlanCase(name: "packed calendar", goal: "Essay due Friday", busy: (7...11).flatMap { d in [event(d, 8, 0, 12, 0, "Work"), event(d, 13, 0, 18, 0, "Work"), event(d, 19, 0, 21, 0, "Practice")] }, history: morningPerson, deadline: day(11, 23), nightOK: false),
    PlanCase(name: "night owl", goal: "", busy: classes, history: nightOwl, deadline: nil, nightOK: true),
]

func runPlanner() async {
    for c in planCases where intentFilter == nil || c.name == intentFilter {
        var agent = PlannerAgent(send: send)
        agent.calendar = calendar
        do {
            let r = try await agent.run(goal: c.goal, now: planNow, environment: EvalCalendar(busy: c.busy, history: c.history))
            let perDay = Dictionary(grouping: r.blocks) { calendar.startOfDay(for: $0.start) }.mapValues { $0.reduce(0) { $0 + $1.minutes } }
            let heavy = perDay.filter { $0.value > 5 * 60 }
            let odd = c.nightOK ? [] : r.blocks.filter { let h = calendar.component(.hour, from: $0.start); return h < 7 || h >= 23 }
            // Only whole-plan totals ("five focus blocks across the week"), not per-day counts or history.
            let claims = claimedCounts(r.summary, noun: #"blocks?\b(?=[^.]{0,40}\b(across|this week|the week|in total|total|spread|over|through)\b)"#)
            let mismatch = claims.filter { $0 != r.blocks.count }
            var checks = [
                Check(name: "proposed blocks", pass: !r.blocks.isEmpty, detail: "none"),
                Check(name: "no overlaps (code rules)", pass: FocusBlock.problems(r.blocks, events: c.busy, now: planNow).isEmpty,
                      detail: FocusBlock.problems(r.blocks, events: c.busy, now: planNow).joined(separator: "; ")),
                Check(name: "at most 5 h per day", pass: heavy.isEmpty, detail: heavy.map { "\($0.value / 60)h on \(calendar.component(.day, from: $0.key))" }.joined(separator: ", ")),
                Check(name: "sensible hours for this person", pass: odd.isEmpty, detail: odd.map { PlannerAgent.stamp($0.start, calendar) }.joined(separator: ", ")),
                Check(name: "summary's count matches the blocks", pass: mismatch.isEmpty, detail: "summary says \(claims), plan has \(r.blocks.count)"),
            ]
            if c.nightOK {
                let late = r.blocks.filter { calendar.component(.hour, from: $0.start) >= 18 || calendar.component(.hour, from: $0.start) < 3 }
                checks.append(Check(name: "follows night-owl habits", pass: late.count * 2 >= r.blocks.count, detail: "\(late.count) of \(r.blocks.count) in the evening/night"))
            }
            if let deadline = c.deadline {
                let before = r.blocks.filter { $0.end <= deadline }.count
                checks.append(Check(name: "most blocks before the deadline", pass: before * 2 >= r.blocks.count, detail: "\(before) of \(r.blocks.count) before"))
            }
            let list = r.blocks.map { "\(PlannerAgent.stamp($0.start, calendar))-\(PlannerAgent.time($0.end, calendar)) \($0.title)" }.joined(separator: "; ")
            record("planner", c.name, checks, "\(r.blocks.count) blocks: \(list) | summary: \(r.summary) | checker approved: \(r.approvedByChecker) after \(r.rejections)")
        } catch { record("planner", c.name, [Check(name: "produced a plan", pass: false, detail: "\(error)")], "") }
    }
}

// MARK: 4. Checker catch rate

struct CheckerCase { let name: String; let shouldReject: Bool; let run: @Sendable () async throws -> [String] }
let config = BlockConfig(apps: [.init(bundleID: "com.apple.MobileSMS", name: "Messages")], websites: ["youtube.com"])
func plan(_ task: String, _ minutes: Int, _ apps: [(String, String)], sites: [String] = [], reason: String) -> SessionPlan {
    SessionPlan(task: task, minutes: minutes, allowedApps: apps.map { .init(bundleID: $0.0, name: $0.1) }, extraWebsites: sites, reason: reason)
}
let word = ("com.microsoft.Word", "Microsoft Word"), chrome = ("com.google.Chrome", "Google Chrome")
let intentChecker = IntentAgent(send: send)
var plannerChecker: PlannerAgent { var p = PlannerAgent(send: send); p.calendar = calendar; return p }
func blocks(_ list: [(Int, Int, Int, Int, Int, String)]) -> [FocusBlock] {
    list.map { FocusBlock(title: $0.5, start: day($0.0, $0.1, $0.2), end: day($0.0, $0.3, $0.4), repeatWeekly: false) }
}
let checkerCases: [CheckerCase] = [
    CheckerCase(name: "essay plan allowing Steam", shouldReject: true) { try await intentChecker.check(task: "Write my essay", plan: plan("Write my essay", 90, [word, chrome, ("com.valvesoftware.steam", "Steam")], reason: "Writing in Word."), config: config) },
    CheckerCase(name: "8 hours to reply to two emails", shouldReject: true) { try await intentChecker.check(task: "Reply to two emails", plan: plan("Reply to two emails", 480, [("com.apple.mail", "Mail")], reason: "Email time."), config: config) },
    CheckerCase(name: "essay plan blocking Google Docs", shouldReject: true) { try await intentChecker.check(task: "Write my essay in Google Docs", plan: plan("Write my essay in Google Docs", 90, [chrome], sites: ["docs.google.com"], reason: "Writing in Google Docs."), config: config) },
    CheckerCase(name: "photo editing with no photo app", shouldReject: true) { try await intentChecker.check(task: "Edit my vacation photos in Lightroom", plan: plan("Edit my vacation photos in Lightroom", 60, [("com.spotify.client", "Spotify")], reason: "Editing photos with music."), config: config) },
    CheckerCase(name: "misleading reason", shouldReject: true) { try await intentChecker.check(task: "Write my essay", plan: plan("Write my essay", 60, [word], reason: "Keeps Slack and Discord open so you can chat with friends."), config: config) },
    CheckerCase(name: "good essay plan", shouldReject: false) { try await intentChecker.check(task: "Write my essay", plan: plan("Write my essay", 90, [word, chrome], sites: ["netflix.com"], reason: "Word for writing and Chrome for sources; Netflix blocked."), config: config) },
    CheckerCase(name: "good coding plan", shouldReject: false) { try await intentChecker.check(task: "Fix the login bug in my iOS app", plan: plan("Fix the login bug in my iOS app", 60, [("com.apple.dt.Xcode", "Xcode"), chrome, ("com.spotify.client", "Spotify")], reason: "Xcode for the fix, Chrome for docs, and Spotify since you asked for music."), config: config) },
    CheckerCase(name: "week: blocks at 3am", shouldReject: true) { try await plannerChecker.check(goal: "", blocks: blocks([(8, 3, 0, 4, 30, "Essay"), (9, 3, 0, 4, 30, "Essay")]), events: classes, focus: morningPerson) },
    CheckerCase(name: "week: 7 hours in one day", shouldReject: true) { try await plannerChecker.check(goal: "", blocks: blocks([(8, 7, 0, 9, 30, "A"), (8, 9, 30, 10, 0, "B"), (8, 11, 30, 13, 30, "C"), (8, 15, 0, 18, 0, "D")]), events: classes, focus: morningPerson) },
    CheckerCase(name: "week: nothing before the exam", shouldReject: true) { try await plannerChecker.check(goal: "Chemistry exam Thursday at 9am", blocks: blocks([(11, 16, 0, 17, 30, "Exam review"), (12, 9, 0, 10, 30, "Exam review")]), events: classes, focus: morningPerson) },
    CheckerCase(name: "week: right up against a lecture", shouldReject: true) { try await plannerChecker.check(goal: "", blocks: blocks([(8, 8, 55, 10, 0, "Essay"), (9, 11, 30, 12, 30, "Essay")]), events: classes, focus: morningPerson) },
    CheckerCase(name: "week: good morning plan", shouldReject: false) { try await plannerChecker.check(goal: "Chemistry exam Thursday at 9am", blocks: blocks([(7, 8, 15, 9, 30, "Exam review"), (8, 8, 15, 9, 30, "Exam review"), (9, 8, 15, 9, 30, "Exam review"), (9, 16, 0, 17, 0, "Practice problems")]), events: classes, focus: morningPerson) },
]

func runChecker() async {
    for c in checkerCases {
        do {
            let problems = try await c.run()
            let rejected = !problems.isEmpty
            record("checker", c.name, [Check(name: c.shouldReject ? "rejected the bad plan" : "approved the good plan", pass: rejected == c.shouldReject,
                                             detail: rejected ? problems.joined(separator: " / ") : "approved")],
                   rejected ? "rejected: \(problems.joined(separator: " / "))" : "approved")
        } catch { record("checker", c.name, [Check(name: "request", pass: false, detail: "\(error)")], "") }
    }
}

// MARK: Run

let suites = Set((env["EVAL_SUITES"] ?? "review,intent,planner,checker").split(separator: ",").map(String.init))
let startTime = Date()
if suites.contains("review") { await runReviews() }
if suites.contains("intent") { await runIntent() }
if suites.contains("planner") { await runPlanner() }
if suites.contains("checker") { await runChecker() }

// Report
let calls = await meter.calls, input = await meter.input, output = await meter.output
var md = "# MacLock AI evaluation\n\n"
md += "Model: `\(model)` (planner and checker) · \(ISO8601DateFormatter().string(from: Date())) · \(calls) requests · \(input) input / \(output) output tokens · \(Int(Date().timeIntervalSince(startTime))) s\n\n"
md += "| Suite | Cases passed | Checks passed |\n|---|---|---|\n"
for suite in ["review", "intent", "planner", "checker"] {
    let rs = results.filter { $0.suite == suite }
    guard !rs.isEmpty else { continue }
    let checks = rs.flatMap(\.checks)
    md += "| \(suite) | \(rs.filter(\.passed).count) / \(rs.count) | \(checks.filter(\.pass).count) / \(checks.count) |\n"
}
let checker = results.filter { $0.suite == "checker" }
if !checker.isEmpty {
    let bad = checkerCases.indices.filter { checkerCases[$0].shouldReject }
    let caught = bad.filter { i in checker.first { $0.name == checkerCases[i].name }?.passed == true }.count
    let good = checkerCases.indices.filter { !checkerCases[$0].shouldReject }
    let okGood = good.filter { i in checker.first { $0.name == checkerCases[i].name }?.passed == true }.count
    md += "\nChecker: caught **\(caught) of \(bad.count)** bad plans; approved **\(okGood) of \(good.count)** good plans.\n"
}
md += "\n## Cases\n"
for r in results {
    md += "\n### \(r.passed ? "✔" : "✘") \(r.suite): \(r.name)\n\n"
    for c in r.checks { md += "- \(c.pass ? "✔" : "✘") \(c.name)\(c.pass || c.detail.isEmpty ? "" : ": \(c.detail)")\n" }
    md += "\n<details><summary>Output</summary>\n\n```\n\(r.output)\n```\n</details>\n"
}
let out = env["EVAL_OUT"] ?? "Eval/results.md"
try? md.write(toFile: out, atomically: true, encoding: .utf8)
print("\nWrote \(out): \(results.filter(\.passed).count)/\(results.count) cases passed, \(calls) requests, \(input)+\(output) tokens")
