import Foundation
import Testing

struct SessionPlanTests {
    let config = BlockConfig(apps: [BlockConfig.App(bundleID: "com.apple.MobileSMS", name: "Messages")],
                             websites: ["youtube.com"])

    func plan(minutes: Int = 90, apps: [BlockConfig.App]? = nil, sites: [String] = []) -> SessionPlan {
        SessionPlan(task: "Essay", minutes: minutes, allowedApps: apps, extraWebsites: sites, reason: "Writing")
    }

    @Test func lengthIsClamped() {
        #expect(plan(minutes: 1).enforced(against: config).plan.minutes == 5)
        #expect(plan(minutes: 9000).enforced(against: config).plan.minutes == 480)
        #expect(plan(minutes: 90).enforced(against: config).notes.isEmpty)
    }

    @Test func blocklistedAppsCanNeverBeAllowed() {
        let docs = BlockConfig.App(bundleID: "com.google.Docs", name: "Docs")
        let messages = BlockConfig.App(bundleID: "com.apple.MobileSMS", name: "Messages")
        let (safe, notes) = plan(apps: [docs, messages, docs]).enforced(against: config)
        #expect(safe.allowedApps == [docs])
        #expect(notes == ["Messages is on your blocklist, so it stays blocked."])
    }

    @Test func protectedAppsArentListedButStayAllowed() {
        let finder = BlockConfig.App(bundleID: "com.apple.finder", name: "Finder")
        let safe = plan(apps: [finder]).enforced(against: config).plan
        #expect(safe.allowedApps == [])
        #expect(!AppBlocklist.shouldBlock("com.apple.finder", blocklist: [], allowlist: Set(safe.allowedApps!.map(\.bundleID))))
    }

    @Test func websitesAreNormalizedAndDeduplicated() {
        let safe = plan(sites: ["https://www.Netflix.com/browse", "netflix.com", "youtube.com", "not a site"]).enforced(against: config).plan
        #expect(safe.extraWebsites == ["netflix.com"])
    }

    @Test func becomesASessionWithItsRules() {
        let docs = BlockConfig.App(bundleID: "com.google.Docs", name: "Docs")
        let start = Date(timeIntervalSince1970: 1_000_000)
        let session = plan(minutes: 50, apps: [docs], sites: ["netflix.com"]).session(start: start)
        #expect(session.end == start.addingTimeInterval(3000))
        #expect(session.allowedApps == ["com.google.Docs"])
        #expect(session.extraWebsites == ["netflix.com"])
        #expect(session.canUndo(at: start.addingTimeInterval(1)))
    }
}
