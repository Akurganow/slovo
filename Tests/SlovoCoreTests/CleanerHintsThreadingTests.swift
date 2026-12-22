import Foundation
import Testing

@testable import SlovoCore
import SlovoTestSupport

@Suite("Cleaner hint threading")
struct CleanerHintsThreadingTests {
    private static var config: CleanupConfig {
        CleanupConfig(model: "qwen/qwen3.8-flash", writingStyle: .casual)
    }

    private static var context: PersonalizationContext {
        PersonalizationContext(vocabulary: [])
    }

    private static let hints = CleanupHints(inputLocale: "ru")

    /// Stated sensitivity: a route that ignores `hints` (passes `CleanupHints()` to
    /// `buildPrompt`) sends a user message with no advisory block, so the
    /// locale never reaches the request body — this turns red.
    @Test
    func routePutsHintsInTheRequestBody() async throws {
        let scenario = StubScenario(response: .http(
            status: 200,
            headers: [:],
            body: Data(#"{"choices":[{"message":{"role":"assistant","content":"cleaned"}}]}"#.utf8)
        ))
        let cleaner = CleanupRoute(
            provider: OpenRouterProvider(
                makeSession: { _ in scenario.makeSession() },
                keyProvider: FakeOpenRouterKeyProvider(.success("synthetic-openrouter-key"))
            ),
            promptBuilder: PromptBuilder(),
            log: RedactionSafeLog(subsystem: "slovo", category: "cleaner")
        )

        _ = try await cleaner.clean("raw", config: Self.config, context: Self.context, hints: Self.hints)

        try #require(scenario.recordedRequests.count == 1)
        let (_, body) = scenario.recordedRequests[0]
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try #require(json["messages"] as? [[String: String]])
        let userContent = try #require(messages.last?["content"])
        #expect(userContent.contains("Keyboard input language at dictation time: Russian (ru)."))
    }
}
