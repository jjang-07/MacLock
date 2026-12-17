import Foundation
import Observation

/// Drives the Assistant tab: the conversation as shown, the full history sent to the model, and
/// the cards for proposed changes.
@Observable
final class ChatModel {
    static let shared = ChatModel()

    struct Item: Identifiable, Equatable {
        enum Kind: Equatable {
            case user(String)
            case assistant(String)
            case action(ChatAction, Status)
            case error(String)
        }
        enum Status: Equatable { case pending, applied, dismissed, failed(String) }
        let id = UUID()
        var kind: Kind
    }

    private(set) var items: [Item] = []
    private(set) var status: String?
    private(set) var isThinking = false
    private var history: [ClaudeAPI.Message] = []
    private var task: Task<Void, Never>?

    func send(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isThinking else { return }
        items.append(Item(kind: .user(text)))
        history.append(.user(text))
        isThinking = true
        status = nil
        let ai = AIService.shared
        let agent = ChatAgent { system, messages, tools in
            try await ai.send(system: system, messages, maxTokens: 4000, tools: tools)
        }
        let sent = history
        task = Task {
            defer { isThinking = false; status = nil }
            do {
                let (reply, updated) = try await agent.reply(history: sent, now: Date(), environment: AppChatEnvironment(model: self))
                history = updated
                let trimmed = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { items.append(Item(kind: .assistant(trimmed))) }
            } catch is CancellationError {
            } catch {
                // Drop the unanswered message so the next one starts from a clean history.
                history = Array(sent.dropLast())
                items.append(Item(kind: .error((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)))
            }
        }
    }

    func newChat() {
        task?.cancel()
        items = []
        history = []
        isThinking = false
        status = nil
    }

    // Called by the environment.
    func setStatus(_ text: String) { status = text }
    func addCard(_ action: ChatAction) { items.append(Item(kind: .action(action, .pending))) }

    func apply(_ id: UUID) async {
        guard let index = items.firstIndex(where: { $0.id == id }), case .action(let action, .pending) = items[index].kind else { return }
        let store = SessionStore.shared
        var config = store.config
        var refusal: String?
        switch action {
        case .blockWebsites(let sites):
            config.websites += sites
            refusal = await store.updateConfig(config)
        case .blockApps(let apps):
            config.apps += apps
            refusal = await store.updateConfig(config)
        case .addSchedule(let schedule):
            config.schedules.append(schedule)
            refusal = await store.updateConfig(config)
        case .startSession(let minutes, let task):
            if store.isActive { refusal = "A session is already running." } else {
                CalendarSync.shared.nextTask = task.isEmpty ? nil : task
                store.startAfterClosingApps(.duration(minutes * 60))
            }
        }
        items[index].kind = .action(action, refusal.map { .failed($0) } ?? .applied)
    }

    func dismiss(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }), case .action(let action, .pending) = items[index].kind else { return }
        items[index].kind = .action(action, .dismissed)
    }
}

/// The assistant's view of the Mac. Hops to the main actor for app state.
nonisolated final class AppChatEnvironment: ChatEnvironment {
    private let model: ChatModel
    init(model: ChatModel) { self.model = model }

    func focusReport() async -> String {
        let now = Date()
        let records = (try? Data(contentsOf: DaemonPaths.statsFile)).map(FocusRecord.parseLog) ?? []
        let stats = FocusStats(records: records, now: now)
        let weekRecords = records.filter { $0.start > now.addingTimeInterval(-7 * 86400) }
        let attempts = await AttemptLog.load(since: now.addingTimeInterval(-7 * 86400))
        let days = stats.lastDays.map { "\($0.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())): \(FocusStats.format($0.seconds))" }
        return """
        Today: \(FocusStats.format(stats.today)). This week: \(FocusStats.format(stats.thisWeek)). All time: \(FocusStats.format(stats.allTime)) over \(stats.sessionCount) sessions.
        Streak: \(stats.currentStreak) days (longest \(stats.longestStreak)).
        Last 14 days: \(days.joined(separator: ", ")).
        Habits: \(FocusPatterns.summary(records: records, now: now))
        Blocked this week: \(DistractionPatterns(attempts: attempts, records: weekRecords).summary)
        """
    }

    func blockConfig() async -> BlockConfig { await SessionStore.shared.config }

    func installedApps() async -> [BlockConfig.App] { await InstalledApps.scan() }

    func events(from: Date, to: Date) async -> [CalendarEvent] {
        guard await CalendarAccess.shared.requestAccess() else { return [] }
        let titles = await AIService.shared.shareEventTitles
        return await CalendarAccess.shared.events(from: from, to: to, includeTitles: titles).filter { !$0.isMacLock }
    }

    func sessionStatus() async -> String {
        await MainActor.run {
            let store = SessionStore.shared
            guard store.isActive, let session = store.session else { return "No session running." }
            return "A session is running until \(session.end.formatted(date: .omitted, time: .shortened)) (\(Countdown.format(store.remaining)) left)."
        }
    }

    func propose(_ action: ChatAction) async { await model.addCard(action) }

    func progress(_ text: String) async { await model.setStatus(text) }
}
