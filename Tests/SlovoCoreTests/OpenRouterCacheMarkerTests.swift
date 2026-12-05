import Foundation
import Testing

@testable import SlovoCore
import SlovoTestSupport

@Suite("Cache marker on the cleanup system message")
struct OpenRouterCacheMarkerTests {
    /// Stated sensitivity: never marking an Anthropic or OpenAI model -> RED; the marker on a
    /// part after the first -> RED; the advisory folded into part 1, or the `\n\n` separator
    /// before part 2 lost or moved -> RED.
    @Test(arguments: [
        ("anthropic/claude-haiku-5.5", String?.none, ["instructions block\n\nvocabulary block"]),
        ("openai/gpt-6-luna", "Advisory context: the keyboard language is Russian.", [
            "instructions block\n\nvocabulary block",
            "\n\nAdvisory context: the keyboard language is Russian.",
        ]),
    ])
    func markedModelsCacheOnlyTheStablePart(model: String, advisory: String?, expectedParts: [String]) async throws {
        let prompt = CleanupPrompt(
            model: model,
            prefixBlocks: ["instructions block", "vocabulary block"],
            advisory: advisory,
            input: "<transcript>raw</transcript>"
        )

        let json = try await sentRequest(for: prompt)
        let messages = try #require(json["messages"] as? [[String: Any]])
        let parts = try #require(messages.first?["content"] as? [[String: Any]])

        try #require(parts.count == expectedParts.count, "one part per expected text, got \(parts.count)")
        #expect(parts.compactMap { $0["text"] as? String } == expectedParts)
        #expect(parts[0]["cache_control"] as? [String: String] == ["type": "ephemeral", "ttl": "1h"])
        #expect(parts.dropFirst().allSatisfy { $0["cache_control"] == nil }, "only the first part carries the marker")
    }

    /// Stated sensitivity: sending the marker to every vendor (a qwen or deepseek id
    /// included) -> RED.
    @Test(arguments: [
        ("qwen/qwen3.8-flash", "Advisory context: the keyboard language is Russian."),
        ("deepseek/deepseek-v4.1-flash", String?.none),
    ])
    func unmarkedModelsSendThePlainSystemString(model: String, advisory: String?) async throws {
        let prompt = CleanupPrompt(
            model: model,
            prefixBlocks: ["instructions block", "vocabulary block"],
            advisory: advisory,
            input: "<transcript>raw</transcript>"
        )

        let json = try await sentRequest(for: prompt)
        let messages = try #require(json["messages"] as? [[String: Any]])

        #expect(messages.first?["content"] as? String == prompt.systemText)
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
