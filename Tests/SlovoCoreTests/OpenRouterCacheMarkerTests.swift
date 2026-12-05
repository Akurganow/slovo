import Foundation
import Testing

@testable import SlovoCore
import SlovoTestSupport

@Suite("Cache marker on the cleanup system message")
struct OpenRouterCacheMarkerTests {
    /// Stated sensitivity: never sending the marker to an Anthropic or OpenAI model -> RED;
    /// moving the marker to a part after the first -> the advisory row RED; folding the
    /// advisory into part 1, or losing the `\n\n` separator before part 2 -> RED.
    @Test(arguments: [
        ("anthropic/claude-haiku-5.5", "Advisory context: the keyboard language is Russian."),
        ("openai/gpt-6-luna", String?.none),
    ])
    func markedModelsCacheOnlyTheStablePart(model: String, advisory: String?) async throws {
        let prompt = CleanupPrompt(
            model: model,
            prefixBlocks: ["instructions block", "vocabulary block"],
            advisory: advisory,
            input: "<transcript>raw</transcript>"
        )
        let expectedSegments = [prompt.prefixBlocks.joined(separator: "\n\n")] + (advisory.map { ["\n\n" + $0] } ?? [])

        let json = try await sentRequest(for: prompt)
        let messages = try #require(json["messages"] as? [[String: Any]])
        let parts = try #require(messages.first?["content"] as? [[String: Any]])

        try #require(parts.count == prompt.systemSegments.count, "one part per system segment, got \(parts.count)")
        #expect(parts.compactMap { $0["text"] as? String } == prompt.systemSegments)
        #expect(prompt.systemSegments == expectedSegments, "the advisory segment opens after a blank line")
        #expect(parts[0]["cache_control"] as? [String: String] == ["type": "ephemeral", "ttl": "1h"])
        #expect(parts.dropFirst().allSatisfy { $0["cache_control"] == nil }, "only the first part carries the marker")
    }

    /// Stated sensitivity: sending the marker to every vendor (a qwen or deepseek id
    /// included) -> RED; dropping `session_id` for these vendors -> RED.
    @Test(arguments: [
        ("qwen/qwen3.8-flash", "Advisory context: the keyboard language is Russian."),
        ("deepseek/deepseek-v4.1-flash", String?.none),
    ])
    func unmarkedModelsSendThePlainSystemStringAndSessionID(model: String, advisory: String?) async throws {
        let prompt = CleanupPrompt(
            model: model,
            prefixBlocks: ["instructions block", "vocabulary block"],
            advisory: advisory,
            input: "<transcript>raw</transcript>"
        )

        let json = try await sentRequest(for: prompt)
        let messages = try #require(json["messages"] as? [[String: Any]])

        #expect(messages.first?["content"] as? String == prompt.systemText)
        #expect(json["session_id"] as? String == "slovo-cleanup")
    }

    /// Sends one cleanup request for `prompt` through a stub session and returns its body.
    private func sentRequest(for prompt: CleanupPrompt) async throws -> [String: Any] {
        let scenario = StubScenario(response: .http(
            status: 200,
            headers: [:],
            body: Data(#"{"choices":[{"message":{"role":"assistant","content":"cleaned"}}]}"#.utf8)
        ))
        let provider = OpenRouterProvider(
            session: scenario.makeSession(),
            keyProvider: FakeOpenRouterKeyProvider(.success("synthetic-openrouter-key"))
        )

        _ = try await provider.reply(to: prompt)

        try #require(scenario.recordedRequests.count == 1, "exactly one request expected")
        return try #require(JSONSerialization.jsonObject(with: scenario.recordedRequests[0].body) as? [String: Any])
    }
}
