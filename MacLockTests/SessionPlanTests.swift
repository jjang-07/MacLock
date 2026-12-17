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

struct WebsiteAllowlistTests {
    @Test func bypassListCoversSubdomainsAndEssentials() {
        let list = WebsiteAllowlist.bypassList(allowed: ["https://docs.google.com/doc/1", "github.com", "github.com", "not a domain"])
        #expect(list.prefix(4) == ["docs.google.com", "*.docs.google.com", "github.com", "*.github.com"])
        #expect(list.contains("*.apple.com") && list.contains("localhost"))
        #expect(Set(list).count == list.count)
    }

    @Test func allowsMatchesTheSiteAndItsSubdomainsOnly() {
        #expect(WebsiteAllowlist.allows("github.com", allowed: ["github.com"]))
        #expect(WebsiteAllowlist.allows("gist.github.com", allowed: ["github.com"]))
        #expect(!WebsiteAllowlist.allows("notgithub.com", allowed: ["github.com"]))
        #expect(!WebsiteAllowlist.allows("reddit.com", allowed: ["github.com"]))
    }

    @Test func oldPlansDecodeAsBlocklist() throws {
        let json = #"{"task":"Essay","minutes":50,"extraWebsites":[],"reason":"x"}"#
        let plan = try JSONDecoder().decode(SessionPlan.self, from: Data(json.utf8))
        #expect(plan.websiteMode == .blocklist && plan.allowedWebsites.isEmpty)
        #expect(plan.session(start: .now).allowedWebsites == nil)
    }

    @Test func allowedSubdomainOfABlockedSiteStaysBlocked() {
        var plan = SessionPlan(task: "Study", minutes: 50, allowedApps: [], extraWebsites: ["netflix.com"], reason: "",
                               websiteMode: .allowlist, allowedWebsites: ["music.youtube.com", "wikipedia.org"])
        plan = plan.enforced(against: BlockConfig(apps: [], websites: ["youtube.com"])).plan
        #expect(plan.allowedWebsites == ["wikipedia.org"])
        #expect(plan.extraWebsites.isEmpty)
    }
}
