import Foundation

/// Raw HTTP shapes for Claude's Messages API (there's no official Swift SDK). Pure functions,
/// so building requests and reading responses is unit-tested without the network.
nonisolated enum ClaudeAPI {
    static let version = "2026-10-21"

    struct Settings: Equatable, Sendable {
        /// Includes the `/v1` path, e.g. `https://api.anthropic.com/v1`.
        var baseURL: String
        var model: String

        /// The cheapest current model by default; the address and model can be changed in Settings → AI.
        static let defaults = Settings(baseURL: "https://api.anthropic.com/v1", model: "claude-haiku-5-5")
    }

    struct Message: Encodable, Equatable, Sendable {
        let role: String
        /// A string, or an array of content blocks (text, tool_use, tool_result).
        let content: JSONValue
        static func user(_ text: String) -> Message { Message(role: "user", content: .string(text)) }
    }

    struct Reply: Equatable, Sendable {
        /// The content blocks as sent, to echo back unchanged in the next request of a tool loop.
        var content: [JSONValue] = []
        let text: String
        let stopReason: String?
        let inputTokens: Int
        let outputTokens: Int
    }

    enum Failure: Error, Equatable, LocalizedError {
        case noKey
        case badURL
        case noCredit(String)
        case unauthorized(String)
        case http(Int, String)
        case refused
        case truncated
        case unreadable

        var errorDescription: String? {
            switch self {
            case .noKey: "Add an API key first."
            case .badURL: "The API address isn't a valid URL."
            case .noCredit(let m): "The account has no credit left. \(m)"
            case .unauthorized(let m): "The API key was rejected. \(m)"
            case .http(let code, let m): "The API returned an error (\(code)). \(m)"
            case .refused: "The model declined this request."
            case .truncated: "The reply was cut off before it finished."
            case .unreadable: "The API's reply couldn't be read."
            }
        }
    }

    private struct Body: Encodable {
        struct OutputConfig: Encodable {
            struct Format: Encodable { let type = "json_schema"; let schema: JSONValue }
            let format: Format
        }
        let model: String
        let max_tokens: Int
        let system: String?
        let messages: [Message]
        let output_config: OutputConfig?
        let tools: [JSONValue]?
    }

    /// `schema`: when set, the reply's text is JSON matching it (structured outputs).
    /// `tools`: tool definitions for a tool-use loop. `model`: overrides the settings' model.
    static func request(settings: Settings, key: String, system: String?, messages: [Message], maxTokens: Int = 4000,
                        schema: JSONValue? = nil, tools: [JSONValue]? = nil, model: String? = nil) throws -> URLRequest {
        let base = settings.baseURL.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + "/messages"), let scheme = url.scheme, scheme == "https" || scheme == "http", url.host != nil else {
            throw Failure.badURL
        }
        var request = URLRequest(url: url, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue(version, forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONEncoder().encode(Body(model: model ?? settings.model, max_tokens: maxTokens, system: system, messages: messages,
                                                         output_config: schema.map { .init(format: .init(schema: $0)) },
                                                         tools: tools))
        return request
    }

    private struct ResponseBody: Decodable {
        struct Usage: Decodable { let input_tokens: Int?; let output_tokens: Int? }
        let content: [JSONValue]
        let stop_reason: String?
        let usage: Usage?
    }

    private struct ErrorBody: Decodable {
        struct Detail: Decodable { let message: String?; let type: String?; let code: String? }
        let error: Detail
    }

    /// Turns an HTTP status and body into a reply, or the reason there isn't one.
    static func parse(status: Int, data: Data) throws -> Reply {
        guard (200..<300).contains(status) else {
            let detail = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error
            let message = detail?.message ?? ""
            if status == 402 || detail?.code == "insufficient_credit" { throw Failure.noCredit(message) }
            if status == 401 || status == 403 { throw Failure.unauthorized(message) }
            throw Failure.http(status, message)
        }
        guard let body = try? JSONDecoder().decode(ResponseBody.self, from: data) else { throw Failure.unreadable }
        if body.stop_reason == "refusal" { throw Failure.refused }
        if body.stop_reason == "max_tokens" { throw Failure.truncated }
        let text = body.content.filter { $0["type"]?.string == "text" }.compactMap { $0["text"]?.string }.joined()
        return Reply(content: body.content, text: text, stopReason: body.stop_reason,
                     inputTokens: body.usage?.input_tokens ?? 0, outputTokens: body.usage?.output_tokens ?? 0)
    }
}
