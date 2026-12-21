import Foundation
import Testing

@testable import SlovoCore
import SlovoTestSupport

// Beside OpenRouterRouteTests, to keep that file under the strict SwiftLint file_length gate.
@Suite("How a 200 reply ended")
struct OpenRouterBreakOffTests {
    /// The provider answers 200 and says beside the text that it is not a whole answer, so the
    /// user gets the raw transcript and one failure notice, never the fragment.
    /// Stated sensitivity: return the text of every 200 reply, drop one of the three reasons,
    /// or ignore an `error` beside another reason -> the fragment comes back with no notice -> RED.
    @Test(arguments: [
        #""finish_reason":"error""#,
        #""finish_reason":"length""#,
        #""finish_reason":"content_filter""#,
        #""finish_reason":"stop","error":{"code":502,"message":"Provider disconnected"}"#,
    ])
    func aReplyThatBrokeOffFallsBackToTheRawTranscriptWithOneNotice(ending: String) async throws {
        let (output, notices) = try await cleanRawTranscript(replyEnding: ending)

        #expect(output == "raw transcript")
        #expect(notices == [.cleanupUnavailableInsertedAsSpoken])
    }

    /// A reply with no `finish_reason` at all is pinned by
    /// `success200ReturnsAssistantMessageContentWithoutEdgeWhitespace`.
    /// Stated sensitivity: treat an unknown reason as broken off -> the `end_of_text` row goes
    /// RED; decode the reason strictly (`try?` to `try`) -> the rows with a reason that is not
    /// null go RED; take a null `error` for an error -> the last row goes RED.
    @Test(arguments: [
        #""finish_reason":"end_of_text""#,
        #""finish_reason":null"#,
        #""finish_reason":7"#,
        #""finish_reason":"stop","error":null"#,
    ])
    func anyOtherEndingKeepsTheAnswer(ending: String) async throws {
        let (output, notices) = try await cleanRawTranscript(replyEnding: ending)

        #expect(output == "The first")
        #expect(notices.isEmpty)
    }

    /// Cleans "raw transcript" against a 200 reply whose one choice holds the text "The first"
    /// and the JSON fields `ending`. Returns the text to insert and the notices.
    private func cleanRawTranscript(replyEnding ending: String) async throws -> (String, [StatusMessage]) {
        let body = Data(#"{"choices":[{"message":{"content":"The first"},\#(ending)}]}"#.utf8)
        let scenario = StubScenario(response: .http(status: 200, headers: [:], body: body))
        let provider = OpenRouterProvider(
            makeSession: { _ in scenario.makeSession() },
            keyProvider: FakeOpenRouterKeyProvider(.success("synthetic-openrouter-key"))
        )
        let route = CleanupRoute(providers: CleanupProviders(openRouter: provider), promptBuilder: PromptBuilder())
        var notices: [StatusMessage] = []
        let output = try await FallbackCleaner(cleaner: route, statusReporter: { notices.append($0) }).clean(
            "raw transcript",
            config: CleanupConfig(writingStyle: .casual),
            context: PersonalizationContext(vocabulary: [])
        )
        return (output, notices)
    }
}
