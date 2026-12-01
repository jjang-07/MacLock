import Foundation
import Observation
import os

/// Sends requests to Claude when the user has turned AI features on. Off by default: nothing
/// leaves the Mac until then. The AI only ever suggests; it can't change a session or the rules.
@Observable
final class AIService {
    static let shared = AIService()

    private static let log = Logger(subsystem: MacLockID.app, category: "AI")
    private let defaults = UserDefaults.standard

    var enabled: Bool {
        didSet { defaults.set(enabled, forKey: "ai.enabled") }
    }
    var settings: ClaudeAPI.Settings {
        didSet {
            defaults.set(settings.baseURL, forKey: "ai.baseURL")
            defaults.set(settings.model, forKey: "ai.model")
        }
    }
    /// The cheaper model that double-checks AI proposals before the user sees them.
    var checkerModel: String {
        didSet { defaults.set(checkerModel, forKey: "ai.checkerModel") }
    }
    static let defaultCheckerModel = "anthropic/claude-haiku-5-5"
    /// Off by default: the planner sees events only as "busy".
    var shareEventTitles: Bool {
        didSet { defaults.set(shareEventTitles, forKey: "ai.shareEventTitles") }
    }
    private(set) var hasKey: Bool

    init() {
        enabled = defaults.bool(forKey: "ai.enabled")
        settings = ClaudeAPI.Settings(
            baseURL: defaults.string(forKey: "ai.baseURL") ?? ClaudeAPI.Settings.defaults.baseURL,
            model: defaults.string(forKey: "ai.model") ?? ClaudeAPI.Settings.defaults.model)
        checkerModel = defaults.string(forKey: "ai.checkerModel") ?? Self.defaultCheckerModel
        shareEventTitles = defaults.bool(forKey: "ai.shareEventTitles")
        hasKey = APIKeyStore.read() != nil
    }

    var isReady: Bool { enabled && hasKey }

    func saveKey(_ key: String) -> Bool {
        let ok = APIKeyStore.save(key)
        hasKey = APIKeyStore.read() != nil
        return ok
    }

    func removeKey() {
        APIKeyStore.remove()
        hasKey = false
    }

    /// One request, one reply. Throws `ClaudeAPI.Failure` with a message fit to show the user.
    func send(system: String?, _ messages: [ClaudeAPI.Message], maxTokens: Int = 4000, schema: JSONValue? = nil,
              tools: [JSONValue]? = nil, model: String? = nil) async throws -> ClaudeAPI.Reply {
        guard let key = APIKeyStore.read() else { throw ClaudeAPI.Failure.noKey }
        let request = try ClaudeAPI.request(settings: settings, key: key, system: system, messages: messages,
                                            maxTokens: maxTokens, schema: schema, tools: tools, model: model)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        do {
            let reply = try ClaudeAPI.parse(status: status, data: data)
            Self.log.info("AI reply: \(reply.inputTokens) in / \(reply.outputTokens) out tokens")
            return reply
        } catch {
            Self.log.error("AI request failed: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    /// A tiny request that checks the address, key, model and credit.
    func testConnection() async -> String {
        do {
            let reply = try await send(system: nil, [.user("Reply with exactly: MacLock connected")], maxTokens: 50)
            return "✓ Connected. \(settings.model) replied: \(reply.text.trimmingCharacters(in: .whitespacesAndNewlines))"
        } catch {
            return "✗ " + ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }
}
