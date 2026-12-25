import Foundation
import os

/// Asks Jev, TypeSafe's decision model on OpenRouter, about each cleanup answer: one request, never repeated.
public struct JevCleanupCheck: CleanupCheck {
    private let makeSession: @Sendable (TimeInterval) -> URLSession
    private let keyProvider: any OpenRouterKeyProvider

    private static let diagnosticLog = Logger(subsystem: "com.slovo.app", category: "dictation")
    private static let endpoint = URL(string: "https://openrouter.ai/api/v1/decisions")!

    /// What Slovo reads of a reply. An error reply holds no `answers`, and a question that Jev
    /// refuses has no `noul`, so neither decodes. Source: OpenRouter documentation, "Decisions API",
    /// "Capability errors" and "Handling provider refusals"
    /// (https://openrouter.ai/docs/guides/features/decisions.md; no published revision).
    private struct Reply: Decodable {
        struct Answer: Decodable {
            let noul: Double
        }

        let model: String
        let answers: [String: Answer]
    }

    public init(openRouterKeys: any OpenRouterKeyProvider) {
        self.init(makeSession: OpenRouterTransport.session(timeLimit:), keyProvider: openRouterKeys)
    }

    // Internal so tests can pass a stub session factory.
    init(makeSession: @escaping @Sendable (TimeInterval) -> URLSession, keyProvider: any OpenRouterKeyProvider) {
        self.makeSession = makeSession
        self.keyProvider = keyProvider
    }

    public func review(
        rawTranscript: String,
        answer: String,
        target: String?,
        vocabulary: [String],
        timeLimit: TimeInterval
    ) async throws -> CleanupReview {
        let startUptime = ProcessInfo.processInfo.systemUptime
        var failureStatus = "none"
        do {
            let questions = CleanupCheckQuestions(rawTranscript: rawTranscript, answer: answer, target: target)
            let (data, response) = try await OpenRouterTransport.post(
                questions.requestBody(vocabulary: vocabulary),
                to: Self.endpoint,
                key: keyProvider.apiKey(),
                over: makeSession(timeLimit)
            )
            failureStatus = (response as? HTTPURLResponse).map { "\($0.statusCode)" } ?? "none"
            let reply = try JSONDecoder().decode(Reply.self, from: data)
            return try questions.review(probabilitiesOfYes: reply.answers.mapValues(\.noul), model: reply.model)
        } catch {
            let failureMs = Int((ProcessInfo.processInfo.systemUptime - startUptime) * 1_000)
            Self.diagnosticLog.error(
                "cleanup.checkFailure status=\(failureStatus, privacy: .public) ms=\(failureMs, privacy: .public)"
            )
            throw CleanupCheckError()
        }
    }
}
