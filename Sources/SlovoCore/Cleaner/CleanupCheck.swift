import Foundation

/// Compares a cleanup answer with the raw transcript it came from.
public protocol CleanupCheck: Sendable {
    /// `target` is the language a translate hold asked for, nil in a plain hold. Throws when the
    /// check gave no result, whatever the reason.
    func review(
        rawTranscript: String,
        answer: String,
        target: String?,
        vocabulary: [String],
        timeLimit: TimeInterval
    ) async throws -> CleanupReview
}

/// What a check found in one cleanup answer.
public struct CleanupReview: Sendable {
    /// From 0, a good answer, to 1.
    let risk: Double
    /// What the cleanup model is told about the answer; nil when the answer is accepted.
    let revisionMessage: String?
    /// The model version that answered, for the log.
    let model: String
}

/// Every way a check ends without a result: the caller does the same after each.
struct CleanupCheckError: Error {}
