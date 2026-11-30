import AppKit
import Foundation
import Observation

/// Drives the "Plan a Session" window: runs the session-intent agent, relays its questions, and
/// holds the proposal while the user edits and approves it.
@Observable
final class IntentModel {
    enum Phase: Equatable {
        case idle
        case working
        case question(String, [String])
        case proposal
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var status: [String] = []
    /// The plan as the user edits it. Starts as the agent's proposal (after the code checks).
    var plan: SessionPlan?
    private(set) var notes: [String] = []
    private(set) var approvedByChecker = false
    private(set) var installed: [BlockConfig.App] = []

    private var pendingAnswer: CheckedContinuation<String, Never>?
    private var runTask: Task<Void, Never>?

    func start(task: String) {
        let task = task.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !task.isEmpty, phase != .working else { return }
        phase = .working
        status = []
        plan = nil
        notes = []
        installed = InstalledApps.scan()
        let env = AppIntentEnvironment(model: self, installed: installed)
        let ai = AIService.shared
        let agent = IntentAgent { role, system, messages, tools, schema in
            try await ai.send(system: system, messages, maxTokens: 8000, schema: schema, tools: tools,
                              model: role == .checker ? ai.checkerModel : nil)
        }
        runTask = Task {
            do {
                let result = try await agent.run(task: task, environment: env)
                plan = result.plan
                notes = result.notes
                approvedByChecker = result.approvedByChecker
                phase = .proposal
            } catch {
                phase = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            }
        }
    }

    func reset() {
        runTask?.cancel()
        pendingAnswer?.resume(returning: "The user cancelled.")
        pendingAnswer = nil
        phase = .idle
        plan = nil
    }

    // Called by the environment.
    func addStatus(_ text: String) { status.append(text) }

    func ask(_ question: String, options: [String]) async -> String {
        phase = .question(question, options)
        return await withCheckedContinuation { pendingAnswer = $0 }
    }

    func answer(_ text: String) {
        guard let pendingAnswer else { return }
        self.pendingAnswer = nil
        phase = .working
        status.append("You: \(text)")
        pendingAnswer.resume(returning: text)
    }

    /// Apps the user could add to the allowed list.
    var addableApps: [BlockConfig.App] {
        let allowed = Set(plan?.allowedApps?.map(\.bundleID) ?? [])
        let blocked = SessionStore.shared.config.appBundleIDs
        return installed.filter { !allowed.contains($0.bundleID) && !blocked.contains($0.bundleID) }
    }
}

/// The agent's view of the Mac. Not main-actor-bound itself; hops to the main actor for UI.
nonisolated final class AppIntentEnvironment: IntentEnvironment {
    private let model: IntentModel
    private let installed: [BlockConfig.App]

    init(model: IntentModel, installed: [BlockConfig.App]) {
        self.model = model
        self.installed = installed
    }

    func installedApps() async -> [BlockConfig.App] { installed }

    func blockConfig() async -> BlockConfig { await SessionStore.shared.config }

    func focusSummary() async -> String {
        let records = (try? Data(contentsOf: DaemonPaths.statsFile)).map(FocusRecord.parseLog) ?? []
        let recent = records.filter { $0.end > Date().addingTimeInterval(-30 * 86400) }
        guard !recent.isEmpty else { return "No completed sessions in the last 30 days." }
        let minutes = recent.map { Int($0.duration / 60) }.sorted()
        let hours = recent.map { Calendar.current.component(.hour, from: $0.start) }
        let commonHour = Dictionary(grouping: hours, by: { $0 }).max { $0.value.count < $1.value.count }?.key ?? 9
        return "\(recent.count) sessions in the last 30 days. Median length \(minutes[minutes.count / 2]) min, longest \(minutes.last!) min. Most often started around \(commonHour):00."
    }

    func ask(question: String, options: [String]) async -> String {
        await model.ask(question, options: options)
    }

    func progress(_ text: String) async {
        await model.addStatus(text)
    }
}

/// Apps in the usual install folders, by name. Excludes MacLock and the protected system apps.
enum InstalledApps {
    static func scan() -> [BlockConfig.App] {
        let fm = FileManager.default
        let roots = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                     fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path]
        var seen = Set<String>()
        var apps: [BlockConfig.App] = []
        for root in roots {
            guard let items = try? fm.contentsOfDirectory(atPath: root) else { continue }
            for item in items where item.hasSuffix(".app") {
                let url = URL(fileURLWithPath: root).appendingPathComponent(item)
                guard let id = Bundle(url: url)?.bundleIdentifier, !AppBlocklist.protected.contains(id),
                      seen.insert(id).inserted else { continue }
                apps.append(.init(bundleID: id, name: fm.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")))
            }
        }
        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
