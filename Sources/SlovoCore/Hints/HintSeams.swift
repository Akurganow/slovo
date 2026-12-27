/// On-device language hint gathered at key-up for a single cleanup pass: the active
/// keyboard input language. It is advisory context for the cleanup model, never a
/// forced rewrite. Empty is the neutral value, in which case no language lines are
/// emitted.
public struct CleanupHints: Equatable, Sendable {
    /// First BCP-47 code of the active keyboard input source (e.g. "ru", "en"), or
    /// nil when the source is for no language or its language cannot be read.
    public var inputLocale: String?

    public init(inputLocale: String? = nil) {
        self.inputLocale = inputLocale
    }
}

/// Reads the active keyboard input source's primary language on demand.
/// `Sendable` so the `actor Orchestrator` can hold it and read it via a main-actor
/// hop at key-up.
public protocol InputSourceLanguageReading: Sendable {
    /// The first BCP-47 language of the active keyboard input source, or nil when the
    /// source is for no language or its language cannot be read. Read fresh per
    /// dictation — no cached state to go stale.
    func currentPrimaryLanguage() -> String?
}
