import AVFAudio

// Authoritative value types for the dictation pipeline. These are
// plain data carriers shared across the seam protocols; behavior lives in the
// conforming implementations, not here.

/// The language a transcript or term is in, carried as a bare WhisperKit language
/// code. `auto` passes no language code and turns on WhisperKit's per-utterance
/// detection; any other value pins one specific code (e.g. "ru", "ja").
///
/// String-backed rather than a fixed case list so the full WhisperKit catalog
/// round-trips without this type enumerating languages — the supported set lives in
/// `RecognitionLanguageCatalog`, sourced from WhisperKit itself.
///
/// - Important: `auto` is a SENTINEL, not a WhisperKit language code. Every
///   language-consuming site (the engine's code mapping, config validation) must
///   special-case it. Moving off the former enum traded compile-time exhaustiveness
///   for an open code space, so that special-casing is now a convention this doc
///   pins rather than a guarantee the compiler enforces.
public struct Language: RawRepresentable, Codable, Equatable, Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The bare code, so interpolating a `Language` renders as its wire value
    /// ("en", "auto") rather than a reflected struct description.
    public var description: String { rawValue }

    // Persisted as a single bare string ("auto", "ru", "ja"), matching the former
    // String-enum wire so existing stored configs decode unchanged. Every string is
    // accepted here; whether a value is an offered language is decided by
    // `RecognitionLanguageCatalog`, not the wire decoder.
    public init(from decoder: any Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public extension Language {
    /// Detect the language per utterance instead of pinning one code.
    static let auto = Language(rawValue: "auto")
    static let ru = Language(rawValue: "ru")
    static let en = Language(rawValue: "en")
}

/// One personalization vocabulary row: a term the user dictates, an optional
/// expansion and the weight that orders the vocabulary. The expansion is a gloss for
/// the model — context only, never substituted into the output.
public struct Term: Sendable {
    public let term: String
    public let expansion: String?
    public let weight: Int
    /// How the term is said, in the International Phonetic Alphabet. Only `SoundAlikeSearch` reads it.
    public let pronunciation: String?

    public init(term: String, expansion: String?, weight: Int, pronunciation: String? = nil) {
        self.term = term
        self.expansion = expansion
        self.weight = weight
        self.pronunciation = pronunciation
    }
}

/// One live microphone chunk streamed from an `AudioRecorder` to a `Transcriber`
/// during a hold. It carries the tap's NATIVE `AVAudioPCMBuffer` unchanged;
/// conversion to the analyzer's format happens once inside the transcriber.
///
/// `@unchecked Sendable`: `AVAudioPCMBuffer` is not marked `Sendable` in the SDK,
/// but each chunk wraps a freshly copied buffer that is handed off and never
/// mutated after construction.
public struct AudioChunk: @unchecked Sendable {
    public let buffer: AVAudioPCMBuffer
    /// The capture device's preferred stereo pair, as 1-based channel numbers
    /// (`kAudioDevicePropertyPreferredChannelsForStereo`). nil when unread.
    public let preferredStereoChannels: [Int]?

    public init(buffer: AVAudioPCMBuffer, preferredStereoChannels: [Int]? = nil) {
        self.buffer = buffer
        self.preferredStereoChannels = preferredStereoChannels
    }
}

/// The register of the cleanup answer: its words for formal and casual, its letter case and marks for chat.
public enum WritingStyle: String, Codable, Equatable, Sendable, CaseIterable {
    case formal
    case casual
    case chat
}

public enum CleanupDefaults {
    public static let openRouterModel = "openai/gpt-6-luna"

    /// The longest the cleanup of a transcript may take, its repeats and checks included. A press
    /// is refused until the previous dictation ends, so a request that never answers must end by
    /// itself, and the answer is not streamed, so it must arrive whole inside the deadline.
    /// `CleanupRoute` gives each request what is left of it, and the transport enforces that.
    ///
    /// The base covers what every request costs whatever its length: the connection and the
    /// wait for the model to start. The rate gives a slow but live provider time to write an
    /// answer as long as the transcript. The cap exists because nothing limits a transcript's
    /// length. The unit is UTF-8 bytes, which needs no word splitting and so works for any
    /// script.
    public static func deadline(forTranscript transcript: String) -> TimeInterval {
        let base: TimeInterval = 10
        let secondsPerThousandBytes: TimeInterval = 5
        let cap: TimeInterval = 60
        return min(cap, base + secondsPerThousandBytes * TimeInterval(transcript.utf8.count) / 1_000)
    }
}

/// Tunables for a single cleanup pass.
public struct CleanupConfig: Equatable, Sendable {
    public var model: String
    public var writingStyle: WritingStyle
    /// The persisted target language a translate pass renders into. Read ONLY when
    /// `translate` is on; ignored by a plain cleanup pass.
    public var translationTargetLanguage: Language
    /// Per-call flag (NOT persisted) the Orchestrator sets per session: on requests
    /// a translate pass into `translationTargetLanguage`, off keeps today's
    /// transcription-only cleanup.
    public var translate: Bool
    /// Whether the cleanup step runs, the EFFECTIVE value (stored preference AND
    /// key present), read once per dictation. The app layer derives it, so the
    /// orchestrator never learns about keys. `CleanupConfig` mixes provenance so a
    /// dictation reads its whole cleanup setup as one value: tunables (how),
    /// `translate` (per-call), and this (whether-to-run).
    public var runsCleaner: Bool

    public init(
        model: String = CleanupDefaults.openRouterModel,
        writingStyle: WritingStyle,
        translationTargetLanguage: Language = .en,
        translate: Bool = false,
        runsCleaner: Bool = true
    ) {
        self.model = model
        self.writingStyle = writingStyle
        self.translationTargetLanguage = translationTargetLanguage
        self.translate = translate
        self.runsCleaner = runsCleaner
    }
}

/// The personalization a cleanup pass may draw on. v1 carries only the
/// vocabulary; recent corrections and profile facts arrive in a later version.
public struct PersonalizationContext: Sendable {
    public var vocabulary: [Term]

    public init(vocabulary: [Term]) {
        self.vocabulary = vocabulary
    }
}
