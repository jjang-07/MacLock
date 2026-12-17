import Foundation

/// A session tailored to a task (session intent, M18): proposed by the AI, edited and approved by
/// the user, then started by the helper.
nonisolated struct SessionPlan: Codable, Equatable, Sendable {
    var task: String
    var minutes: Int
    /// Apps the task needs. Every other app is blocked. nil = just the usual blocklist.
    var allowedApps: [BlockConfig.App]?
    /// Websites to block for this session only, on top of the usual list.
    var extraWebsites: [String]
    /// Why the AI chose this, in a sentence or two (shown to the user).
    var reason: String
    /// Blocklist: the usual blocked sites plus `extraWebsites`. Allowlist: only `allowedWebsites` load.
    var websiteMode: WebsiteMode = .blocklist
    /// Allowlist mode: the sites the task needs, including the domains they load from.
    var allowedWebsites: [String] = []

    enum WebsiteMode: String, Codable, Sendable, CaseIterable { case blocklist, allowlist }

    static let minutes = 5...480
    static let maxAllowedWebsites = 150

    /// Rules enforced in code, whatever the AI proposed:
    /// - length kept within 5 min – 8 h;
    /// - apps on the usual blocklist stay blocked, even if the plan allows them;
    /// - protected system apps are always allowed, so they're not listed;
    /// - websites normalized, junk and duplicates of the usual list dropped.
    /// Returns the safe plan and a note for each change.
    func enforced(against config: BlockConfig) -> (plan: SessionPlan, notes: [String]) {
        var plan = self
        var notes: [String] = []

        let clamped = min(max(minutes, Self.minutes.lowerBound), Self.minutes.upperBound)
        if clamped != minutes {
            notes.append("Length changed from \(minutes) to \(clamped) min (sessions are 5 min to 8 h).")
            plan.minutes = clamped
        }

        if let allowed = allowedApps {
            let blocked = config.appBundleIDs
            var seen = Set<String>()
            var kept: [BlockConfig.App] = []
            for app in allowed where seen.insert(app.bundleID).inserted {
                if blocked.contains(app.bundleID) {
                    notes.append("\(app.name) is on your blocklist, so it stays blocked.")
                } else if !AppBlocklist.protected.contains(app.bundleID), !app.bundleID.isEmpty {
                    kept.append(app)
                }
            }
            plan.allowedApps = kept
        }

        let usual = Set(config.websites)
        var seenSites = Set<String>()
        plan.extraWebsites = extraWebsites.compactMap(HostsFile.normalize).filter { !usual.contains($0) && seenSites.insert($0).inserted }

        // Allowlist: the usual blocked sites can't be allowed; sites outside the list never load anyway.
        var seenAllowed = Set<String>()
        var allowedSites: [String] = []
        for site in allowedWebsites.compactMap(HostsFile.normalize) where seenAllowed.insert(site).inserted {
            if usual.contains(site) || usual.contains(where: { site.hasSuffix("." + $0) }) {
                if websiteMode == .allowlist { notes.append("\(site) is on your website blocklist, so it stays blocked.") }
            } else {
                allowedSites.append(site)
            }
        }
        plan.allowedWebsites = Array(allowedSites.prefix(Self.maxAllowedWebsites))
        if websiteMode == .allowlist { plan.extraWebsites = [] }

        plan.task = String(task.prefix(200))
        plan.reason = String(reason.prefix(500))
        return (plan, notes)
    }

    func session(start: Date) -> Session {
        Session(start: start, duration: .seconds(minutes * 60), source: .manual,
                allowedApps: allowedApps.map { Set($0.map(\.bundleID)) }, extraWebsites: extraWebsites,
                allowedWebsites: websiteMode == .allowlist ? allowedWebsites : nil)
    }
}

nonisolated extension SessionPlan {
    /// Plans saved before the website modes have neither key.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        task = try c.decode(String.self, forKey: .task)
        minutes = try c.decode(Int.self, forKey: .minutes)
        allowedApps = try c.decodeIfPresent([BlockConfig.App].self, forKey: .allowedApps)
        extraWebsites = try c.decodeIfPresent([String].self, forKey: .extraWebsites) ?? []
        reason = try c.decodeIfPresent(String.self, forKey: .reason) ?? ""
        websiteMode = try c.decodeIfPresent(WebsiteMode.self, forKey: .websiteMode) ?? .blocklist
        allowedWebsites = try c.decodeIfPresent([String].self, forKey: .allowedWebsites) ?? []
    }
}
