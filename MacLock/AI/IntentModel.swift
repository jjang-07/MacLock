import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

/// Drives the "Plan a Session" window: runs the session-intent agent, relays its questions, and
/// holds the proposal while the user edits and approves it.
@Observable
final class IntentModel {
    enum Phase: Equatable {
        case idle
        case working
        case questions([IntentQuestion])
        case proposal
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var status: [String] = []
    /// Chosen before planning: block a few sites, or allow only the ones the task needs.
    var websiteMode: SessionPlan.WebsiteMode = .blocklist
    /// Answers on the questions page: picked options and any typed answer, by question.
    var picked: [String: Set<String>] = [:]
    var typed: [String: String] = [:]
    /// The plan as the user edits it. Starts as the agent's proposal (after the code checks).
    var plan: SessionPlan?
    private(set) var notes: [String] = []
    private(set) var approvedByChecker = false
    private(set) var installed: [BlockConfig.App] = []
    private(set) var browsers: [BlockConfig.App] = []

    private var pendingAnswers: CheckedContinuation<[String], Never>?
    private var runTask: Task<Void, Never>?

    func start(task: String) {
        let task = task.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !task.isEmpty, phase != .working else { return }
        phase = .working
        status = []
        plan = nil
        notes = []
        picked = [:]
        typed = [:]
        installed = InstalledApps.scan()
        browsers = InstalledApps.browsers(in: installed)
        let env = AppIntentEnvironment(model: self, installed: installed, browsers: browsers)
        let ai = AIService.shared
        let agent = IntentAgent { role, system, messages, tools, schema in
            try await ai.send(system: system, messages, maxTokens: 8000, schema: schema, tools: tools,
                              model: role == .checker ? ai.checkerModel : nil)
        }
        let mode = websiteMode
        runTask = Task {
            do {
                let result = try await agent.run(task: task, websiteMode: mode, environment: env)
                plan = result.plan
                notes = result.notes
                approvedByChecker = result.approvedByChecker
                phase = .proposal
            } catch is CancellationError {
            } catch {
                guard phase != .idle else { return }   // cancelled
                phase = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            }
        }
    }

    func reset() {
        runTask?.cancel()
        pendingAnswers?.resume(returning: [])
        pendingAnswers = nil
        phase = .idle
        plan = nil
        status = []
    }

    // Called by the environment.
    func addStatus(_ text: String) { status.append(text) }

    func ask(_ questions: [IntentQuestion]) async -> [String] {
        phase = .questions(questions)
        return await withCheckedContinuation { pendingAnswers = $0 }
    }

    /// Sends every answer at once. A question left blank is answered "No preference".
    func submitAnswers() {
        guard case .questions(let questions) = phase, let pendingAnswers else { return }
        self.pendingAnswers = nil
        let answers = questions.map { q -> String in
            var parts = q.options.filter { picked[q.id]?.contains($0) == true }
            let text = typed[q.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { parts.append(text) }
            return parts.isEmpty ? "No preference" : parts.joined(separator: ", ")
        }
        phase = .working
        pendingAnswers.resume(returning: answers)
    }

    func toggle(_ option: String, in question: IntentQuestion) {
        var set = picked[question.id, default: []]
        if set.contains(option) {
            set.remove(option)
        } else {
            if !question.multiple { set = [] }
            set.insert(option)
        }
        picked[question.id] = set
    }

    /// Apps the user could add to the allowed list.
    var addableApps: [BlockConfig.App] {
        let allowed = Set(plan?.allowedApps?.map(\.bundleID) ?? [])
        let blocked = SessionStore.shared.config.appBundleIDs
        return installed.filter { !allowed.contains($0.bundleID) && !blocked.contains($0.bundleID) }
    }

    /// Adds a typed site to the plan's website list for its mode. Returns false if it isn't a domain.
    @discardableResult
    func addWebsite(_ text: String) -> Bool {
        guard let site = HostsFile.normalize(text), var plan else { return false }
        if plan.websiteMode == .allowlist {
            if !plan.allowedWebsites.contains(site) { plan.allowedWebsites.append(site) }
        } else if !plan.extraWebsites.contains(site), !SessionStore.shared.config.websites.contains(site) {
            plan.extraWebsites.append(site)
        }
        self.plan = plan
        return true
    }

    func removeWebsite(_ site: String) {
        plan?.allowedWebsites.removeAll { $0 == site }
        plan?.extraWebsites.removeAll { $0 == site }
    }
}

/// The agent's view of the Mac. Not main-actor-bound itself; hops to the main actor for UI.
nonisolated final class AppIntentEnvironment: IntentEnvironment {
    private let model: IntentModel
    private let installed: [BlockConfig.App]
    private let browserList: [BlockConfig.App]

    init(model: IntentModel, installed: [BlockConfig.App], browsers: [BlockConfig.App]) {
        self.model = model
        self.installed = installed
        self.browserList = browsers
    }

    func installedApps() async -> [BlockConfig.App] { installed }

    func browsers() async -> [BlockConfig.App] { browserList }

    func blockConfig() async -> BlockConfig { await SessionStore.shared.config }

    func focusSummary() async -> String {
        let records = (try? Data(contentsOf: DaemonPaths.statsFile)).map(FocusRecord.parseLog) ?? []
        return FocusPatterns.summary(records: records, now: Date())
    }

    func ask(_ questions: [IntentQuestion]) async -> [String] {
        await model.ask(questions)
    }

    func progress(_ text: String) async {
        await model.addStatus(text)
    }
}

/// Apps in the usual install folders (and one folder deeper, e.g. /Applications/Setapp), by name.
/// Excludes MacLock and the protected system apps.
enum InstalledApps {
    static func scan() -> [BlockConfig.App] {
        let fm = FileManager.default
        let roots = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                     fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path]
        var seen = Set<String>()
        var apps: [BlockConfig.App] = []
        func add(_ url: URL) {
            guard let id = Bundle(url: url)?.bundleIdentifier, !AppBlocklist.protected.contains(id), id != MacLockID.app,
                  seen.insert(id).inserted else { return }
            apps.append(.init(bundleID: id, name: fm.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")))
        }
        for root in roots {
            guard let items = try? fm.contentsOfDirectory(atPath: root) else { continue }
            for item in items {
                let url = URL(fileURLWithPath: root).appendingPathComponent(item)
                if item.hasSuffix(".app") {
                    add(url)
                } else if !item.hasPrefix("."), (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true,
                          let inner = try? fm.contentsOfDirectory(atPath: url.path) {
                    for sub in inner where sub.hasSuffix(".app") { add(url.appendingPathComponent(sub)) }
                }
            }
        }
        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Installed apps that can open both web links and HTML files: the browsers (Safari, Chrome,
    /// Arc, Dia, Firefox, Brave, Edge…), as Launch Services knows them.
    static func browsers(in installed: [BlockConfig.App]) -> [BlockConfig.App] {
        let workspace = NSWorkspace.shared
        let web = Set(workspace.urlsForApplications(toOpen: URL(string: "https://example.com")!).compactMap { Bundle(url: $0)?.bundleIdentifier })
        let html = Set(workspace.urlsForApplications(toOpen: .html).compactMap { Bundle(url: $0)?.bundleIdentifier })
        let ids = web.intersection(html)
        return installed.filter { ids.contains($0.bundleID) }
    }
}
