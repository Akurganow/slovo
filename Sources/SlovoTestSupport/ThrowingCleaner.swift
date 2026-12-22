import SlovoCore

/// A `Cleaner` that always throws the given error. `FakeCleaner` throws only a
/// `CleanupError`, so this one stands for an error the pipeline does not expect.
public struct ThrowingCleaner: Cleaner {
    private let error: Error

    public init(_ error: Error) {
        self.error = error
    }

    public func clean(
        _ raw: String,
        config: CleanupConfig,
        context: PersonalizationContext,
        hints: CleanupHints
    ) async throws -> String {
        throw error
    }
}
