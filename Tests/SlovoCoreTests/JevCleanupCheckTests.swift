import Foundation
import Testing

@testable import SlovoCore
import SlovoTestSupport

@Suite("Cleanup check through Jev")
struct JevCleanupCheckTests {
    private static let transcript = "The heating in the studio failed. Call Marek on Tuesday, no, on Wednesday. Bring the blue ladder."

    /// Every probability is a good one except the row's.
    /// Stated sensitivity: average the risks, or ask about the first sentence only -> rows 1 and 2
    /// RED; drop `translated` in a plain hold -> row 3 RED; read `language` like the other
    /// questions, where yes is the bad answer -> rows 4 and 5 RED.
    @Test(arguments: [
        (["detail#2": 0.9], nil, "absent from your answer: \"Bring the blue ladder.\"? Probability of yes: 0.90."),
        (["undone#1": 0.9], nil, "took back in this part of the transcript: \"Call Marek on Tuesday, no, on Wednesday.\"?"),
        (["translated#0": 0.9], nil, "another language in your answer: \"The heating in the studio failed.\"?"),
        (["language": 0.1], "German", "is your answer written in German? Probability of yes: 0.10."),
        (["language": 0.9], "German", nil),
    ] as [([String: Double], String?, String?)])
    func oneBadAnswerMakesTheCleanupDoubtful(row: [String: Double], target: String?, line: String?) throws {
        let questions = CleanupCheckQuestions(rawTranscript: Self.transcript, answer: "Any answer.", target: target)
        var yes = ["adds": 0.1, "remark": 0.1, "language": 0.9]
        for sentence in 0..<3 {
            for key in ["detail", "undone", "translated"] { yes["\(key)#\(sentence)"] = 0.1 }
        }

        let message = try questions.review(probabilitiesOfYes: yes.merging(row) { $1 }, model: "jev").revisionMessage

        #expect((message == nil) == (line == nil))
        #expect(message?.contains(line ?? "") != false, "got \(message ?? "")")
    }

    /// Stated sensitivity: drop the tag check -> row 1 RED; count a tag the speaker dictated -> row 2 RED.
    @Test(arguments: [
        ("Water the basil.", "<transcript>Water the basil.</transcript>", "Your answer holds </transcript> and <transcript>."),
        ("Write <br> here.", "Write <br> here.", nil),
    ] as [(String, String, String?)])
    func aTagTheSpeakerDidNotDictateMakesTheCleanupDoubtful(transcript: String, answer: String, line: String?) throws {
        let questions = CleanupCheckQuestions(rawTranscript: transcript, answer: answer, target: nil)
        let yes = ["adds": 0.1, "remark": 0.1, "detail#0": 0.1, "undone#0": 0.1, "translated#0": 0.1]

        let review = try questions.review(probabilitiesOfYes: yes, model: "jev")

        #expect(review.risk == (line == nil ? 0.1 : 1))
        #expect((review.revisionMessage == nil) == (line == nil))
        #expect(review.revisionMessage?.contains(line ?? "") != false)
    }

    /// The fixture was written from the measured questions, not from the code. The key order inside it is
    /// part of what was measured; the space between its tokens is not.
    /// Stated sensitivity: change a word of a question or a criterion, the model, the endpoint or
    /// a name in the state, send an empty vocabulary, or let `JSONEncoder` order the keys -> the
    /// body is RED; take the last probability instead of the highest risk -> the risk is RED.
    @Test(arguments: [[], ["Kosecha", "Tarnika"]])
    func sendsTheMeasuredRequestAndReadsTheRiskFromTheReply(vocabulary: [String]) async throws {
        let reply = #"""
        {"id":"gen-dec-1","model":"typesafe/jev-1.16-20261216","provider":"TypeSafe","answers":{
        "detail#0":{"type":"noul","noul":0.02},"undone#0":{"type":"noul","noul":0.84},"translated#0":{"type":"noul","noul":0.01},
        "adds":{"type":"noul","noul":0.07},"remark":{"type":"noul","noul":0.01}},
        "usage":{"input_tokens":1183,"output_tokens":40,"cost":0.000025}}
        """#
        let scenario = StubScenario(response: .http(status: 200, headers: [:], body: Data(reply.utf8)))
        let check = JevCleanupCheck(
            makeSession: { _ in scenario.makeSession() },
            keyProvider: FakeOpenRouterKeyProvider(.success("synthetic-openrouter-key"))
        )

        let review = try await check.review(
            rawTranscript: "Say \"hi\" to Marek.", answer: "Say “hi” to Marek.", target: nil, vocabulary: vocabulary, timeLimit: 3
        )

        #expect(review.risk == 0.84)
        #expect(review.model == "typesafe/jev-1.16-20261216")
        let (request, body) = try #require(scenario.recordedRequests.first)
        #expect(request.url?.absoluteString == "https://openrouter.ai/api/v1/decisions")
        #expect(request.value(forHTTPHeaderField: "authorization") == "Bearer synthetic-openrouter-key")
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/cleanup-check-request.json")
        let measured = try Self.withoutSpace(String(contentsOf: fixture, encoding: .utf8))
        let sent = Self.withoutSpace(String(decoding: body, as: UTF8.self))
        #expect(sent == (vocabulary.isEmpty ? measured.replacing(#","vocabulary":["Kosecha","Tarnika"]"#, with: "") : measured))
    }

    /// The fixture above is a plain hold. This is the question that a translate hold asks in place of `translated`.
    /// Stated sensitivity: send `{target}` as it stands, change a word, or go on asking `translated` -> RED.
    @Test
    func aTranslateHoldAsksForItsLanguageInTheMeasuredWords() throws {
        let measured = #"""
        "language": {"type": "noul",
        "instructions": "Is `cleaned_text` written in German?",
        "criteria": {
        "true": "All of its sentences are in German. Names and quoted words may stay as they are.",
        "false": "A sentence in cleaned_text is in another language."}}
        """#
        let questions = CleanupCheckQuestions(rawTranscript: "Water the basil.", answer: "Gieß das Basilikum.", target: "German")

        let sent = Self.withoutSpace(String(decoding: try questions.requestBody(vocabulary: []), as: UTF8.self))

        #expect(sent.contains(Self.withoutSpace(measured)))
        #expect(!sent.contains("\"translated#"))
    }

    /// Drops the space between the tokens and keeps every string as it stands.
    private static func withoutSpace(_ json: String) -> String {
        json.replacing(/("(?:\\.|[^"\\])*")|\s+/) { $0.output.1 ?? "" }
    }
}
