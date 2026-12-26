import Foundation
import Testing

@testable import SlovoCore
import SlovoTestSupport

@Suite("Term pronunciation request")
struct TermPronunciationRequestTests {
    private struct Body: Decodable {
        struct Message: Decodable {
            let content: String
        }

        let model: String
        let messages: [Message]
    }

    /// A nil result stands for a thrown error, after which the entry is asked about again.
    /// Stated sensitivity: decode the whole text, or up to its last brace → row 1 RED; throw when the text holds
    /// no reading → rows 2 and 3 RED; answer empty when no whole answer came → rows 4 to 6 RED; send
    /// the term without its tags, or anything beside it, or ask another model → every row RED.
    @Test(arguments: [
        (#"{"choices":[{"message":{"content":"{\"ipa\": [\"keɪ pi waɪ\", \"kəpi\"]}\n\nThe set {K, P, Y} is spelled."}}]}"#, "keɪ pi waɪ"),
        (#"{"choices":[{"message":{"content":"Nobody says this aloud."}}]}"#, ""),
        (#"{"choices":[{"message":{"content":"{\"ipa\": []}"}}]}"#, ""),
        (#"{"choices":[{"message":{"content":" \n"},"finish_reason":"stop"}]}"#, nil),
        (#"{"choices":[{"message":{"content":"{\"ipa\": [\"keɪ"},"finish_reason":"error"}]}"#, nil),
        (#"{"error":{"code":429,"message":"Rate limited"}}"#, nil),
    ] as [(String, String?)])
    func theFirstReadingOfAnAnswerIsThePronunciation(reply: String, pronunciation: String?) async throws {
        let scenario = StubScenario(response: .http(status: 200, headers: [:], body: Data(reply.utf8)))
        var request = TermPronunciationRequest(openRouterKeys: FakeOpenRouterKeyProvider(.success("synthetic-openrouter-key")))
        request.makeSession = { _ in scenario.makeSession() }

        let received = try? await request.pronunciation(of: "KPY", model: "example/model")

        #expect(received == pronunciation)
        let sent = try JSONDecoder().decode(Body.self, from: #require(scenario.recordedRequests.first).body)
        #expect(sent.messages.last?.content == "<term>KPY</term>")
        #expect(sent.model == "example/model")
    }
}
