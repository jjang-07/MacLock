#if DEBUG
import Foundation
import os

/// Debug builds only: run the AI agents from the command line and log what they propose.
/// Nothing is started or scheduled.
enum DebugAgentRuns {
    nonisolated static let log = Logger(subsystem: MacLockID.app, category: "Debug")

    /// Answers the agent's questions with the first option, and logs everything.
    nonisolated final class AutoEnvironment: IntentEnvironment {
        let installed: [BlockConfig.App]
        init(installed: [BlockConfig.App]) { self.installed = installed }
        func installedApps() async -> [BlockConfig.App] { installed }
        func browsers() async -> [BlockConfig.App] { await InstalledApps.browsers(in: installed) }
        func blockConfig() async -> BlockConfig { await SessionStore.shared.config }
        func focusSummary() async -> String {
            let records = (try? Data(contentsOf: DaemonPaths.statsFile)).map(FocusRecord.parseLog) ?? []
            return FocusPatterns.summary(records: records, now: Date())
        }
        func ask(_ questions: [IntentQuestion]) async -> [String] {
            questions.map { q in
                let answer = q.options.first ?? "No preference"
                DebugAgentRuns.log.notice("Agent asked: \(q.question, privacy: .public) options: \(q.options.joined(separator: " | "), privacy: .public) -> answered: \(answer, privacy: .public)")
                return answer
            }
        }
        func progress(_ text: String) async { DebugAgentRuns.log.notice("Agent: \(text, privacy: .public)") }
    }

    static func intent(task: String, websiteMode: SessionPlan.WebsiteMode = .blocklist) async {
        let ai = AIService.shared
        let agent = IntentAgent { role, system, messages, tools, schema in
            try await ai.send(system: system, messages, maxTokens: 8000, schema: schema, tools: tools,
                              model: role == .checker ? ai.checkerModel : nil)
        }
        do {
            let r = try await agent.run(task: task, websiteMode: websiteMode, environment: AutoEnvironment(installed: InstalledApps.scan()))
            let apps = r.plan.allowedApps.map { $0.map(\.name).joined(separator: ", ") } ?? "(usual blocklist)"
            log.notice("INTENT RESULT: \(r.plan.minutes) min | keep: \(apps, privacy: .public) | sites (\(r.plan.websiteMode.rawValue, privacy: .public)): \((r.plan.websiteMode == .allowlist ? r.plan.allowedWebsites : r.plan.extraWebsites).joined(separator: ", "), privacy: .public) | reason: \(r.plan.reason, privacy: .public) | checker approved: \(r.approvedByChecker) after \(r.rejections) rejection(s) | notes: \(r.notes.joined(separator: " / "), privacy: .public)")
        } catch {
            log.error("INTENT FAILED: \(error.localizedDescription, privacy: .public)")
        }
    }

    nonisolated final class LoggingPlannerEnvironment: PlannerEnvironment {
        let base: AppPlannerEnvironment
        init(base: AppPlannerEnvironment) { self.base = base }
        func events(from: Date, to: Date) async -> [CalendarEvent] { await base.events(from: from, to: to) }
        func focusSummary() async -> String { await base.focusSummary() }
        func schedules() async -> [Schedule] { await base.schedules() }
        func progress(_ text: String) async { DebugAgentRuns.log.notice("Planner: \(text, privacy: .public)") }
    }

    static func weekPlan(goal: String) async {
        guard await CalendarAccess.shared.requestAccess() else { return log.error("WEEKPLAN: no calendar access") }
        let ai = AIService.shared
        let agent = PlannerAgent { role, system, messages, tools, schema in
            try await ai.send(system: system, messages, maxTokens: 8000, schema: schema, tools: tools,
                              model: role == .checker ? ai.checkerModel : nil)
        }
        do {
            let env = LoggingPlannerEnvironment(base: AppPlannerEnvironment(model: WeekPlanModel()))
            let r = try await agent.run(goal: goal, now: Date(), environment: env)
            let blocks = r.blocks.map { "\($0.start.formatted(.dateTime.weekday(.abbreviated).month().day().hour().minute()))-\($0.end.formatted(date: .omitted, time: .shortened)) \($0.title)\($0.repeatWeekly ? " (weekly)" : "")" }
            log.notice("WEEKPLAN RESULT: \(r.blocks.count) blocks | \(blocks.joined(separator: " ; "), privacy: .public) | summary: \(r.summary, privacy: .public) | checker approved: \(r.approvedByChecker) after \(r.rejections) rejection(s) | notes: \(r.notes.joined(separator: " / "), privacy: .public)")
        } catch {
            log.error("WEEKPLAN FAILED: \(error.localizedDescription, privacy: .public)")
        }
    }
}
#endif
