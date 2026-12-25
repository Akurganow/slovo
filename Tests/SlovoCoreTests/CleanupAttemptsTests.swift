import Foundation
import Synchronization
import Testing

@testable import SlovoCore
import SlovoTestSupport

@Suite("Up to three cleanup attempts")
struct CleanupAttemptsTests {
    /// Each row is one dictation: what every attempt answered and the risk its check gave,
    /// `nil` for an attempt that failed and for a check without a result.
    /// Stated sensitivity: repeat an accepted answer -> row 1 RED; insert the last or the first
    /// answer instead of the lowest risk -> rows 2 and 3 RED; insert the latest of equal risks ->
    /// row 3 RED; treat a check without a result as doubtful, or go back to an earlier answer ->
    /// rows 4 and 5 RED; let the failure of a later attempt fail the cleanup -> row 6 RED.
    @Test(arguments: [
        ([ScriptedAttempt("one", 0.2)], "one"),
        ([ScriptedAttempt("one", 0.9), ScriptedAttempt("two", 0.75), ScriptedAttempt("three", 0.8)], "two"),
        ([ScriptedAttempt("one", 0.8), ScriptedAttempt("two", 0.8), ScriptedAttempt("three", 0.9)], "one"),
        ([ScriptedAttempt("one", nil)], "one"),
        ([ScriptedAttempt("one", 0.8), ScriptedAttempt("two", nil)], "two"),
        ([ScriptedAttempt("one", 0.9), ScriptedAttempt("two", 0.8), ScriptedAttempt(nil, nil)], "two"),
    ])
    func insertsTheBestAnswerAndSendsNoAttemptBeyondTheScript(steps: [ScriptedAttempt], inserted: String) async throws {
        let model = ScriptedModel(steps)

        #expect(try await model.cleanedText() == inserted)
        #expect(model.prompts.count == steps.count)
    }

    /// Stated sensitivity: return the raw transcript or an empty text instead of throwing -> RED.
    @Test
    func aFailedFirstAttemptFailsTheCleanup() async {
        let model = ScriptedModel([ScriptedAttempt(nil, nil)])

        await #expect(throws: CleanupError.self) { try await model.cleanedText() }
        #expect(model.prompts.count == 1)
    }

    /// Stated sensitivity: leave the revision out of the request -> RED; send the first answer
    /// and its message with the third attempt too -> the third row of roles or texts is RED.
    @Test
    func aRepeatCarriesTheAnswerBeforeItAndItsMessage() async throws {
        let model = ScriptedModel([ScriptedAttempt("one", 0.9), ScriptedAttempt("two", 0.9), ScriptedAttempt("three", 0.1)])
        _ = try await model.cleanedText()

        var sent: [[String]] = []
        for prompt in model.prompts {
            let scenario = StubScenario(response: .http(status: 200, headers: [:], body: Data()))
            let provider = OpenRouterProvider(
                makeSession: { _ in scenario.makeSession() },
                keyProvider: FakeOpenRouterKeyProvider(.success("synthetic-openrouter-key"))
            )
            _ = try? await provider.reply(to: prompt)
            let body = try #require(scenario.recordedRequests.first?.body)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            let messages = try #require(json["messages"] as? [[String: Any]])
            sent.append(messages.dropFirst().map { "\($0["role"] ?? ""): \($0["content"] ?? "")" })
        }

        let transcript = "user: <transcript>\(ScriptedModel.transcript)</transcript>"
        #expect(sent == [
            [transcript],
            [transcript, "assistant: one", "user: about one"],
            [transcript, "assistant: two", "user: about two"],
        ])
    }

    /// The limit of the transcript is just over 10 s, and one clock covers every attempt and check.
    /// Stated sensitivity: check an answer after the limit -> row 1 RED; start an attempt after
    /// it -> row 2 RED; give each attempt a clock of its own -> row 3 RED.
    @Test(arguments: [
        ([ScriptedAttempt("one", 0.9, seconds: 11)], 0),
        ([ScriptedAttempt("one", 0.9, seconds: 9, checkSeconds: 2)], 1),
        ([ScriptedAttempt("one", 0.9, seconds: 6), ScriptedAttempt("two", 0.9, seconds: 6)], 1),
    ])
    func nothingStartsWhenTheTimeIsUp(steps: [ScriptedAttempt], checks: Int) async throws {
        let model = ScriptedModel(steps)

        #expect(try await model.cleanedText() == steps.last?.answer)
        #expect(model.prompts.count == steps.count)
        #expect(model.reviews.count == checks)
    }

    /// Stated sensitivity: hand the check no target -> RED; hand it the terms as stored, untrimmed ->
    /// RED; give it all the time that is left -> RED; give the repeat the whole limit again -> RED.
    @Test
    func theCheckAndTheRepeatGetWhatTheHoldAndTheClockLeaveThem() async throws {
        let model = ScriptedModel([ScriptedAttempt("one", 0.9, seconds: 6), ScriptedAttempt("two", 0.1)])
        let config = CleanupConfig(writingStyle: .casual, translationTargetLanguage: Language(rawValue: "de"), translate: true)

        _ = try await model.cleanedText(config: config, vocabulary: [Term(term: " Kosecha ", expansion: nil, weight: 1)])

        let limit = CleanupDefaults.deadline(forTranscript: ScriptedModel.transcript)
        #expect(model.prompts.map(\.deadline) == [limit, limit - 6])
        #expect(model.reviews.map(\.target) == ["German", "German"])
        #expect(model.reviews.map(\.vocabulary) == [["Kosecha"], ["Kosecha"]])
        #expect(model.reviews.map(\.timeLimit) == [3, 3])
    }
}

/// One attempt of a script: the answer, the risk its check gives, and how long each takes.
struct ScriptedAttempt: Sendable {
    let answer: String?
    let risk: Double?
    let seconds: Int
    let checkSeconds: Int

    init(_ answer: String?, _ risk: Double?, seconds: Int = 0, checkSeconds: Int = 0) {
        self.answer = answer
        self.risk = risk
        self.seconds = seconds
        self.checkSeconds = checkSeconds
    }
}

/// Plays a script as the cleanup model and as the check of its answers.
private final class ScriptedModel: CleanupProvider, CleanupCheck {
    static let transcript = "we meet on friday"

    /// What the route handed over with one answer.
    struct Review {
        let target: String?
        let vocabulary: [String]
        let timeLimit: TimeInterval
    }

    private struct Seen {
        var prompts: [CleanupPrompt] = []
        var reviews: [Review] = []
    }

    private let steps: [ScriptedAttempt]
    private let clock = FakeTimeSource()
    private let seen = Mutex(Seen())

    var prompts: [CleanupPrompt] { seen.withLock { $0.prompts } }
    var reviews: [Review] { seen.withLock { $0.reviews } }

    init(_ steps: [ScriptedAttempt]) {
        self.steps = steps
    }

    func cleanedText(config: CleanupConfig = CleanupConfig(writingStyle: .casual), vocabulary: [Term] = []) async throws -> String {
        try await CleanupRoute(
            provider: self,
            promptBuilder: PromptBuilder(),
            log: RedactionSafeLog(subsystem: "slovo", category: "cleaner"),
            check: self,
            makeTimer: { [clock] in clock.makeTimer() }
        ).clean(Self.transcript, config: config, context: PersonalizationContext(vocabulary: vocabulary))
    }

    func reply(to prompt: CleanupPrompt) async throws -> CleanupReply {
        let index = seen.withLock { seen in
            seen.prompts.append(prompt)
            return seen.prompts.count - 1
        }
        guard steps.indices.contains(index), let answer = steps[index].answer else { throw CleanupError.timedOut }
        clock.advance(by: .seconds(steps[index].seconds))
        return CleanupReply(text: answer)
    }

    func review(
        rawTranscript: String,
        answer: String,
        target: String?,
        vocabulary: [String],
        timeLimit: TimeInterval
    ) async throws -> CleanupReview {
        seen.withLock { $0.reviews.append(Review(target: target, vocabulary: vocabulary, timeLimit: timeLimit)) }
        guard let step = steps.first(where: { $0.answer == answer }), let risk = step.risk else { throw URLError(.timedOut) }
        clock.advance(by: .seconds(step.checkSeconds))
        return CleanupReview(risk: risk, revisionMessage: risk < 0.7 ? nil : "about \(answer)", model: "jev")
    }
}
