import Foundation
import Observation

/// Drives "Plan My Week": runs the deep work planner and holds its proposal for approval.
@Observable
final class WeekPlanModel {
    enum Phase: Equatable { case idle, working, proposal, failed(String), added(Int) }

    private(set) var phase: Phase = .idle
    private(set) var status: [String] = []
    private(set) var result: PlannerAgent.Result?
    /// Blocks the user has ticked to add.
    var selected: Set<UUID> = []
    private var runTask: Task<Void, Never>?

    func start(goal: String) {
        guard phase != .working else { return }
        phase = .working
        status = []
        result = nil
        runTask = Task {
            guard await CalendarAccess.shared.requestAccess() else {
                phase = .failed("MacLock needs access to your calendars to plan around them. Allow it in System Settings → Privacy & Security → Calendars.")
                return
            }
            let ai = AIService.shared
            let agent = PlannerAgent { role, system, messages, tools, schema in
                try await ai.send(system: system, messages, maxTokens: 8000, schema: schema, tools: tools,
                                  model: role == .checker ? ai.checkerModel : nil)
            }
            do {
                let result = try await agent.run(goal: goal.trimmingCharacters(in: .whitespacesAndNewlines), now: Date(),
                                                 environment: AppPlannerEnvironment(model: self))
                self.result = result
                selected = Set(result.blocks.map(\.id))
                phase = .proposal
            } catch {
                phase = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            }
        }
    }

    func cancel() {
        runTask?.cancel()
        phase = .idle
    }

    func addStatus(_ text: String) { status.append(text) }

    /// Adds the ticked blocks as schedules. Adding is always allowed, even during a session.
    func addSelected() async -> String? {
        guard let result else { return nil }
        let blocks = result.blocks.filter { selected.contains($0.id) }
        let chosen = blocks.map { $0.schedule() }
        guard !chosen.isEmpty else { return nil }
        var config = SessionStore.shared.config
        config.schedules.append(contentsOf: chosen)
        if let refusal = await SessionStore.shared.updateConfig(config) { return refusal }
        CalendarSync.shared.blocksAdded(zip(chosen, blocks).map { (schedule: $0, start: $1.start, end: $1.end, weekly: $1.repeatWeekly) })
        phase = .added(chosen.count)
        return nil
    }
}

nonisolated final class AppPlannerEnvironment: PlannerEnvironment {
    private let model: WeekPlanModel
    init(model: WeekPlanModel) { self.model = model }

    func events(from: Date, to: Date) async -> [CalendarEvent] {
        let titles = await AIService.shared.shareEventTitles
        // MacLock's own events (logged sessions, blocks) aren't the user's commitments; existing
        // blocks reach the planner as schedules instead.
        return await CalendarAccess.shared.events(from: from, to: to, includeTitles: titles).filter { !$0.isMacLock }
    }

    func focusSummary() async -> String {
        let records = (try? Data(contentsOf: DaemonPaths.statsFile)).map(FocusRecord.parseLog) ?? []
        return FocusPatterns.summary(records: records, now: Date())
    }

    func schedules() async -> [Schedule] { await SessionStore.shared.config.schedules }

    func progress(_ text: String) async { await model.addStatus(text) }
}
