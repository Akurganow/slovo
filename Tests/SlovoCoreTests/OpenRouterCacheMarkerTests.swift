import Foundation
import Testing

@testable import SlovoCore
import SlovoTestSupport

@Suite("Cache marker on the cleanup system message")
struct OpenRouterCacheMarkerTests {
    /// Stated sensitivity: never marking an Anthropic or OpenAI model -> RED; the system message
    /// split into more than one part, or sent without the marker -> RED.
    @Test(arguments: ["anthropic/claude-haiku-5.5", "openai/gpt-6-luna"])
    func markedModelsSendTheSystemMessageAsOneMarkedPart(model: String) async throws {
        let prompt = CleanupPrompt(model: model, systemText: "instructions block", userText: "<transcript>raw</transcript>", deadline: 10)

        let json = try await sentRequest(for: prompt)
        let messages = try #require(json["messages"] as? [[String: Any]])
        let parts = try #require(messages.first?["content"] as? [[String: Any]])

        try #require(parts.count == 1, "one part expected, got \(parts.count)")
        #expect(parts[0]["text"] as? String == "instructions block")
        #expect(parts[0]["cache_control"] as? [String: String] == ["type": "ephemeral", "ttl": "1h"])
    }

    /// Stated sensitivity: sending the marker to every vendor (a qwen or deepseek id
    /// included) -> RED.
    @Test(arguments: ["qwen/qwen3.8-flash", "deepseek/deepseek-v4.1-flash"])
    func unmarkedModelsSendThePlainSystemString(model: String) async throws {
        let prompt = CleanupPrompt(model: model, systemText: "instructions block", userText: "<transcript>raw</transcript>", deadline: 10)

        let json = try await sentRequest(for: prompt)
        let messages = try #require(json["messages"] as? [[String: Any]])

        #expect(messages.first?["content"] as? String == "instructions block")
    }

    /// Sends one cleanup request for `prompt` through a stub session and returns its body.
    private func sentRequest(for prompt: CleanupPrompt) async throws -> [String: Any] {
        let scenario = StubScenario(response: .http(
            status: 200,
            headers: [:],
            body: Data(#"{"choices":[{"message":{"role":"assistant","content":"cleaned"}}]}"#.utf8)
        ))
        let provider = OpenRouterProvider(
            makeSession: { _ in scenario.makeSession() },
            keyProvider: FakeOpenRouterKeyProvider(.success("synthetic-openrouter-key"))
        )

        _ = try await provider.reply(to: prompt)

        try #require(scenario.recordedRequests.count == 1, "exactly one request expected")
        return try #require(JSONSerialization.jsonObject(with: scenario.recordedRequests[0].body) as? [String: Any])
    }
}
