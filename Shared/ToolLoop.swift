import Foundation

/// The agent loop shared by MacLock's AI agents: send the conversation, run every tool the model
/// called, return all results in one message, repeat until a tool handler says it's finished.
nonisolated struct ToolLoop<Output: Sendable>: Sendable {
    struct Outcome {
        var output: String
        var isError = false
        /// Set when this tool call ends the run (e.g. an accepted proposal).
        var finish: Output?
    }

    enum LoopError: Error, Equatable { case noResult }

    let send: @Sendable (_ messages: [ClaudeAPI.Message]) async throws -> ClaudeAPI.Reply
    var maxSteps = 12
    /// Sent once if the model replies without calling any tool.
    var nudge = "Please call a tool to continue."

    func run(first: String, handle: (_ name: String, _ input: JSONValue) async throws -> Outcome) async throws -> Output {
        var messages: [ClaudeAPI.Message] = [.user(first)]
        var nudged = false
        for _ in 0..<maxSteps {
            let reply = try await send(messages)
            messages.append(ClaudeAPI.Message(role: "assistant", content: .array(reply.content)))

            let calls = reply.content.filter { $0["type"]?.string == "tool_use" }
            if calls.isEmpty {
                guard !nudged else { throw LoopError.noResult }
                nudged = true
                messages.append(.user(nudge))
                continue
            }
            var results: [JSONValue] = []
            var finished: Output?
            for call in calls {
                let outcome = try await handle(call["name"]?.string ?? "", call["input"] ?? .object([:]))
                var result: [String: JSONValue] = ["type": "tool_result", "tool_use_id": call["id"] ?? "",
                                                   "content": .string(outcome.output)]
                if outcome.isError { result["is_error"] = true }
                results.append(.object(result))
                if let finish = outcome.finish { finished = finish }
            }
            if let finished { return finished }
            messages.append(ClaudeAPI.Message(role: "user", content: .array(results)))
        }
        throw LoopError.noResult
    }
}
