import Foundation
import Testing

struct ClaudeAPITests {
    let settings = ClaudeAPI.Settings(baseURL: "https://api.example.com/v1/", model: "test-model")

    @Test func buildsAMessagesRequest() throws {
        let request = try ClaudeAPI.request(settings: settings, key: "k", system: "Be brief.", messages: [.user("Hi")], maxTokens: 100)
        #expect(request.url?.absoluteString == "https://api.example.com/v1/messages")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "k")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == ClaudeAPI.version)
        let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
        #expect(body["model"] as? String == "test-model")
        #expect(body["max_tokens"] as? Int == 100)
        #expect(body["system"] as? String == "Be brief.")
        let messages = body["messages"] as! [[String: String]]
        #expect(messages == [["role": "user", "content": "Hi"]])
    }

    @Test func rejectsABadAddress() {
        var bad = settings
        bad.baseURL = "not a url"
        #expect(throws: ClaudeAPI.Failure.badURL) {
            try ClaudeAPI.request(settings: bad, key: "k", system: nil, messages: [.user("Hi")])
        }
    }

    @Test func readsTextAndUsage() throws {
        let json = #"{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"Hello "},{"type":"text","text":"there"}],"stop_reason":"end_turn","usage":{"input_tokens":12,"output_tokens":3}}"#
        let reply = try ClaudeAPI.parse(status: 200, data: Data(json.utf8))
        #expect(reply.text == "Hello there")
        #expect(reply.stopReason == "end_turn" && reply.inputTokens == 12 && reply.outputTokens == 3)
        #expect(reply.content.count == 3)
    }

    @Test func explainsCommonErrors() {
        let credit = #"{"error":{"message":"This account has $0.00 available.","code":"insufficient_credit"}}"#
        #expect(throws: ClaudeAPI.Failure.noCredit("This account has $0.00 available.")) {
            try ClaudeAPI.parse(status: 402, data: Data(credit.utf8))
        }
        let auth = #"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#
        #expect(throws: ClaudeAPI.Failure.unauthorized("invalid x-api-key")) {
            try ClaudeAPI.parse(status: 401, data: Data(auth.utf8))
        }
        #expect(throws: ClaudeAPI.Failure.http(500, "")) {
            try ClaudeAPI.parse(status: 500, data: Data("oops".utf8))
        }
    }

    @Test func refusalsAndCutoffsAreErrors() {
        let refusal = #"{"content":[],"stop_reason":"refusal"}"#
        #expect(throws: ClaudeAPI.Failure.refused) { try ClaudeAPI.parse(status: 200, data: Data(refusal.utf8)) }
        let cut = #"{"content":[{"type":"text","text":"Half"}],"stop_reason":"max_tokens"}"#
        #expect(throws: ClaudeAPI.Failure.truncated) { try ClaudeAPI.parse(status: 200, data: Data(cut.utf8)) }
    }
}
