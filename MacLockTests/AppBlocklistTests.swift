import Foundation
import Testing

struct AppBlocklistTests {
    @Test func blocksListedApps() {
        #expect(AppBlocklist.shouldBlock("com.apple.MobileSMS", blocklist: AppBlocklist.defaults))
        #expect(AppBlocklist.shouldBlock("com.hnc.Discord", blocklist: AppBlocklist.defaults))
    }

    @Test func allowsUnlistedApps() {
        #expect(!AppBlocklist.shouldBlock("com.apple.Safari", blocklist: AppBlocklist.defaults))
    }

    @Test func neverBlocksProtectedApps() {
        let careless = ["com.apple.finder", MacLockID.app, "com.apple.systempreferences"]
        for id in careless {
            #expect(!AppBlocklist.shouldBlock(id, blocklist: careless))
        }
    }

    @Test func ignoresAppsWithoutBundleID() {
        #expect(!AppBlocklist.shouldBlock(nil, blocklist: AppBlocklist.defaults))
    }
}

struct AllowlistTests {
    @Test func allowlistBlocksEverythingElseButNeverProtectedApps() {
        let allow: Set<String> = ["com.google.Chrome"]
        #expect(!AppBlocklist.shouldBlock("com.google.Chrome", blocklist: [], allowlist: allow))
        #expect(AppBlocklist.shouldBlock("com.spotify.client", blocklist: [], allowlist: allow))
        #expect(!AppBlocklist.shouldBlock("com.apple.finder", blocklist: [], allowlist: allow))
        #expect(!AppBlocklist.shouldBlock(MacLockID.app, blocklist: [], allowlist: allow))
    }

    @Test func theUsualBlocklistWinsOverTheAllowlist() {
        #expect(AppBlocklist.shouldBlock("com.apple.MobileSMS", blocklist: ["com.apple.MobileSMS"], allowlist: ["com.apple.MobileSMS"]))
    }

    @Test func sessionsWithoutRulesStillDecode() throws {
        let old = #"{"id":"87111D32-56BB-48E1-8A3B-71614F5620A4","start":817724337,"end":817724397,"source":"manual"}"#
        let s = try JSONDecoder().decode(Session.self, from: Data(old.utf8))
        #expect(s.allowedApps == nil && s.extraWebsites.isEmpty)
        let planned = Session(start: .now, duration: .seconds(60), allowedApps: ["a"], extraWebsites: ["x.com"])
        let back = try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(planned))
        #expect(back == planned)
        #expect(planned.extended(to: planned.end.addingTimeInterval(60)).allowedApps == ["a"])
    }
}
