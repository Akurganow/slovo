import Foundation
import os

/// The cleaner the app and the benchmark build: sends the provider the prompt and
/// logs the outcome. Fallback to the raw transcript is the orchestrator's job, so the
/// benchmark sees every failure.
public struct CleanupRoute: Cleaner {
    private let provider: any CleanupProvider
    private let promptBuilder: PromptBuilder
    private let log: RedactionSafeLog
    private let check: (any CleanupCheck)?
    private let makeTimer: @Sendable () -> WaitTimer

    /// With a `check`, `clean` compares every answer with the raw transcript and cleans the transcript again
    /// after a doubtful one.
    public init(
        openRouterKeys: any OpenRouterKeyProvider,
        promptBuilder: PromptBuilder,
        log: RedactionSafeLog = RedactionSafeLog(subsystem: "slovo", category: "cleaner"),
        check: (any CleanupCheck)?
    ) {
        self.init(provider: OpenRouterProvider(keyProvider: openRouterKeys), promptBuilder: promptBuilder, log: log, check: check)
    }

    // Internal so tests can pass a stub provider and drive the time.
    init(
        provider: any CleanupProvider,
        promptBuilder: PromptBuilder,
        log: RedactionSafeLog,
        check: (any CleanupCheck)? = nil,
        makeTimer: @escaping @Sendable () -> WaitTimer = WaitTimer.live
    ) {
        self.provider = provider
        self.promptBuilder = promptBuilder
        self.log = log
        self.check = check
        self.makeTimer = makeTimer
    }

    public func clean(
        _ raw: String,
        config: CleanupConfig,
        context: PersonalizationContext,
        hints: CleanupHints
    ) async throws -> String {
        guard let check else {
            return try await cleanReportingCost(raw, config: config, context: context, hints: hints).text
        }
        let timer = makeTimer()
        let prompt = promptBuilder.buildPrompt(raw: raw, config: config, context: context, hints: hints)
        let outcome = try await bestAnswer(to: prompt, timer: timer) { answer, timeLimit in
            try await check.review(
                rawTranscript: raw,
                answer: answer,
                target: config.translate ? PromptBuilder.translationTargetName(for: config.translationTargetLanguage.rawValue) : nil,
                vocabulary: context.vocabulary.map(\.trimmedTerm).filter { !$0.isEmpty },
                timeLimit: timeLimit
            )
        }
        logOutcome(outcome, transcript: raw, elapsedMs: Int(timer.elapsed() / .milliseconds(1)))
        return outcome.inserted.text
    }

    /// One answer to a prompt, without a check, plus the cost the provider charged, nil when it names none.
    /// Its one caller outside the app is the cleanup benchmark, which measures the model alone.
    public func cleanReportingCost(
        _ raw: String,
        config: CleanupConfig,
        context: PersonalizationContext,
        hints: CleanupHints
    ) async throws -> CleanupReply {
        try await reply(to: promptBuilder.buildPrompt(raw: raw, config: config, context: context, hints: hints))
    }

    private func reply(to prompt: CleanupPrompt) async throws -> CleanupReply {
        let reply: CleanupReply
        do {
            let answer = try await provider.reply(to: prompt)
            // The trim and the guard are the route's, so the app and the benchmark share
            // them. The trim is the one edit of the model's text (the owner's decision): whitespace and
            // line breaks at its edges go, and its words and marks stay as the model wrote them.
            reply = CleanupReply(text: answer.text.trimmingCharacters(in: .whitespacesAndNewlines), costUSD: answer.costUSD)
            guard reply.text.hasVisibleCharacter else { throw CleanupError.noText }
        } catch let error as CleanupError {
            // A missing key writes no outcome line: the readable `cleanup.failure` line names it.
            if case .missingKey = error { throw error }
            log.event("cleanup failed: \(error.logToken)")
            throw error
        }
        log.event("cleanup ok")
        log.logLength(of: reply.text)
        return reply
    }
}

// The attempts of a cleanup whose answers are checked.
extension CleanupRoute {
    private static let maximumAttempts = 3
    /// A check that hangs holds a finished answer no longer than this.
    private static let longestCheck: TimeInterval = 3
    private static let diagnosticLog = Logger(subsystem: "com.slovo.app", category: "dictation")

    private struct Answer {
        let attempt: Int
        let text: String
        /// Nil when the answer goes in unchecked.
        let review: CleanupReview?
    }

    private struct Outcome {
        let inserted: Answer
        let attempts: Int
        let ending: Ending
    }

    /// Why no further attempt followed. The log line carries the name of the case.
    private enum Ending: String {
        case accepted, unchecked, timeUp, attemptFailed, attemptsUsed
    }

    /// Cleans the transcript again after a doubtful answer, while attempts and time are left. One clock covers every attempt and
    /// every check, so all of them together take no longer than one cleanup may.
    private func bestAnswer(
        to firstPrompt: CleanupPrompt,
        timer: WaitTimer,
        review: (_ answer: String, _ timeLimit: TimeInterval) async throws -> CleanupReview
    ) async throws -> Outcome {
        let secondsLeft = { firstPrompt.deadline - timer.elapsed() / .seconds(1) }
        var prompt = firstPrompt
        var best: Answer?
        var attempt = 1
        while true {
            let text: String
            do {
                text = try await reply(to: prompt).text
            } catch {
                guard let best else { throw error }
                return Outcome(inserted: best, attempts: attempt, ending: .attemptFailed)
            }
            let unchecked = Answer(attempt: attempt, text: text, review: nil)
            let checkLimit = min(secondsLeft(), Self.longestCheck)
            guard checkLimit > 0 else {
                return Outcome(inserted: unchecked, attempts: attempt, ending: .timeUp)
            }
            guard let review = try? await review(text, checkLimit) else {
                return Outcome(inserted: unchecked, attempts: attempt, ending: .unchecked)
            }
            let answer = Answer(attempt: attempt, text: text, review: review)
            guard let message = review.revisionMessage else {
                return Outcome(inserted: answer, attempts: attempt, ending: .accepted)
            }
            // Of equal risks the earliest stays.
            if review.risk < best?.review?.risk ?? .infinity { best = answer }
            let limit = secondsLeft()
            guard attempt < Self.maximumAttempts, limit > 0 else {
                return Outcome(inserted: best ?? answer, attempts: attempt, ending: limit > 0 ? .attemptsUsed : .timeUp)
            }
            attempt += 1
            prompt.revision = CleanupPrompt.Revision(previousAnswer: text, message: message)
            prompt.deadline = limit
        }
    }

    /// The one readable line of a checked cleanup: numbers, one fixed word and the version of the
    /// check model. With both lengths, a loss of text shows whether recognition or cleanup lost it.
    private func logOutcome(_ outcome: Outcome, transcript: String, elapsedMs: Int) {
        let review = outcome.inserted.review
        let checkRisk = review.map { String(format: "%.2f", $0.risk) } ?? "none"
        let checkModel = review?.model ?? "none"
        let text = outcome.inserted.text
        Self.diagnosticLog.log(
            """
            cleanup.checked attempts=\(outcome.attempts) inserted=\(outcome.inserted.attempt) \
            risk=\(checkRisk, privacy: .public) end=\(outcome.ending.rawValue, privacy: .public) ms=\(elapsedMs, privacy: .public) \
            transcript=\(transcript.count, privacy: .public) text=\(text.count, privacy: .public) \
            check=\(checkModel, privacy: .public)
            """
        )
    }
}
