import Foundation
import WhisperKit
import os

/// The on-device WhisperKit SDK behind model loading and live-session creation,
/// so no WhisperKit type reaches the streaming transcriber.
///
/// Intentionally thin. The model cache is pinned to an app-owned Application
/// Support location via an explicit `downloadBase`: the WhisperKit SDK otherwise
/// downloads under `Documents/huggingface`, which on this un-sandboxed app is a
/// real, possibly iCloud-synced user folder. `@unchecked Sendable` is backed by a
/// lock around the loaded-model pointer, so the transcriber actor can hold it as a
/// `Sendable` engine.
public final class WhisperKitEngine: ModelLoading, SpeechStreamingSessionCreating, @unchecked Sendable {
    private static let diagnosticLog = Logger(subsystem: "com.slovo.app", category: "dictation")

    private let model: String
    private let lock = NSLock()
    private var loadedEngine: WhisperKit?

    public init(model: String) {
        self.model = model
    }

    /// Removes the user's Hugging Face token from this process's environment, so no
    /// model or tokenizer request carries it. Those repositories need none (`docs/privacy.md`, "Speech Model").
    ///
    /// `WhisperKitConfig.modelToken` cannot do this alone: the tokenizer fetch builds its
    /// Hub client without that value (`Sources/WhisperKit/Utilities/ModelUtilities.swift:24`),
    /// and a client given no token looks for one in these two variables and nowhere else
    /// (`Sources/ArgmaxCore/External/Hub/HubApi.swift:99,132-142`). Both citations are
    /// source of argmax-oss-swift 1.2.0 at `a2e6e622`.
    ///
    /// Call it before any other code of the app runs, so nothing reads the environment
    /// while it changes and no Hub client is built before.
    public static func removeHubTokensFromEnvironment() {
        unsetenv("HF_TOKEN")
        unsetenv("HUGGING_FACE_HUB_TOKEN")
    }

    public var isLoaded: Bool {
        lock.withLock { loadedEngine != nil }
    }

    /// Loads the model from the app cache first. That load requests no model file; the
    /// SDK still fetches the tokenizer inside it when the cached one is missing or does
    /// not load (`Sources/WhisperKit/Utilities/ModelUtilities.swift:17-77`). The
    /// download path runs only when that load fails. It downloads the files that are
    /// missing or whose upstream version changed; a file damaged in place is kept while
    /// the commit or etag stored for it at download still matches the server's
    /// (`Sources/ArgmaxCore/External/Hub/HubApi.swift:469-526`). Both citations are
    /// source of argmax-oss-swift 1.2.0 at `a2e6e622`.
    ///
    /// Logged HERE rather than at the transcriber's single flight: this is the one
    /// place a model is really constructed (and, on a cold cache, downloaded), so a
    /// caller that joins a load in flight — or finds the model resident — emits no
    /// start line, and one start line means one load.
    public func load() async throws {
        guard !isLoaded else { return }
        Self.diagnosticLog.info("asr.modelLoad state=started")
        let loadStartUptime = ProcessInfo.processInfo.systemUptime
        do {
            let base = try Self.modelDownloadBase()
            do {
                let engine = try await WhisperKit(Self.cachedLoadConfig(model: model, base: base))
                let loadMs = Self.elapsedMs(since: loadStartUptime)
                lock.withLock { loadedEngine = engine }
                // Two literal lines: the redaction gate admits no `.public` payload beyond its metric allowlist.
                Self.diagnosticLog.info("asr.modelLoad state=finished ms=\(loadMs, privacy: .public) source=cache")
            } catch {
                let engine = try await WhisperKit(Self.downloadLoadConfig(model: model, base: base))
                let loadMs = Self.elapsedMs(since: loadStartUptime)
                lock.withLock { loadedEngine = engine }
                Self.diagnosticLog.info("asr.modelLoad state=finished ms=\(loadMs, privacy: .public) source=download")
            }
        } catch {
            let loadMs = Self.elapsedMs(since: loadStartUptime)
            Self.diagnosticLog.error(
                """
                asr.modelLoad state=failed ms=\(loadMs, privacy: .public) \
                error=\(error.localizedDescription, privacy: .private)
                """
            )
            throw error
        }
    }

    /// The configuration of the load from the app cache: the model folder is given and
    /// `download` is off, so the load requests no model file.
    static func cachedLoadConfig(model: String, base: URL) -> WhisperKitConfig {
        WhisperKitConfig(
            model: model,
            downloadBase: base,
            modelFolder: cachedModelFolder(model: model, base: base).path(percentEncoded: false),
            verbose: false,
            logLevel: .error,
            load: true,
            download: false
        )
    }

    /// The configuration of the load that fetches the model: no model folder and
    /// `download` on, writing under `base`.
    static func downloadLoadConfig(model: String, base: URL) -> WhisperKitConfig {
        WhisperKitConfig(
            model: model,
            downloadBase: base,
            verbose: false,
            logLevel: .error,
            load: true,
            download: true
        )
    }

    private static func elapsedMs(since startUptime: TimeInterval) -> Int {
        Int((ProcessInfo.processInfo.systemUptime - startUptime) * 1_000)
    }

    /// App-owned model cache under Application Support, overriding the WhisperKit
    /// SDK default (`Documents/huggingface` — a real, un-sandboxed, possibly
    /// iCloud-synced user folder). Throws when Application Support cannot be
    /// created, so a failure fails the load instead of moving the cache to the SDK
    /// default.
    private static func modelDownloadBase() throws -> URL {
        try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appending(path: "slovo/models", directoryHint: .isDirectory)
    }

    /// The folder WhisperKit's download writes `model` into under `base`: the repository
    /// folder plus the variant folder. Each citation is a source file of argmax-oss-swift 1.2.0
    /// at `a2e6e622cb6d26dda8df9f3182bd72575432e655` (`Package.resolved`) unless marked.
    /// - The default repository is the literal `argmaxinc/whisperkit-coreml`
    ///   (`Sources/WhisperKit/Core/WhisperKit.swift:327`).
    /// - The repository folder is `<base>/models/<repository id>`
    ///   (`Sources/ArgmaxCore/External/Hub/HubApi.swift:333-335`), the folder
    ///   `snapshot` returns (same file, `564-566`, `637`, `671`).
    /// - The download appends the variant folder it takes from the Hub listing
    ///   (`Sources/WhisperKit/Core/WhisperKit.swift:267-273`, `296-303`). The SDK
    ///   README names that folder `openai_whisper-{MODEL}` (`README.md:247`,
    ///   documentation), so a model id under another prefix, which only a hand edit can
    ///   produce, misses the cache and loads through the download path.
    static func cachedModelFolder(model: String, base: URL) -> URL {
        HubApiWrapper(downloadBase: base)
            .localRepoLocation(HubApiWrapper.Repo(id: "argmaxinc/whisperkit-coreml"))
            .appending(path: "openai_whisper-\(model)", directoryHint: .isDirectory)
    }

    public func makeSpeechStreamingSession(language: Language) throws -> any SpeechStreamingSession {
        guard let engine = currentEngine else {
            throw TranscriptionError.backendUnavailable
        }
        return try WhisperKitLiveSession(engine: engine, decodingOptions: Self.decodingOptions(language: language))
    }

    /// The streaming decoder options for `language`. Pure and internal (not private)
    /// so a `@testable` unit test pins the token-clean contract's first-line layer —
    /// `skipSpecialTokens` — without widening the public API or loading a model.
    ///
    /// `skipSpecialTokens: true` is the FIRST-LINE optimization for the
    /// token-clean text domain: SDK-owned and token-ID-exact, but version-
    /// dependent. The AUTHORITATIVE guarantor is the compose-site sanitizer
    /// (`WhisperKitTranscriptText.strippingSpecialTokens`). `detectLanguage`
    /// pairs with the `.auto` sentinel so mixed speech keeps auto-detecting.
    static func decodingOptions(language: Language) -> DecodingOptions {
        DecodingOptions(
            task: .transcribe,
            language: language.whisperKitLanguageCode,
            detectLanguage: language == .auto,
            skipSpecialTokens: true
        )
    }

    private var currentEngine: WhisperKit? {
        lock.withLock { loadedEngine }
    }
}

extension Language {
    /// The language code passed to WhisperKit, or `nil` for the `.auto` sentinel
    /// (which pairs with `detectLanguage` so mixed speech keeps auto-detecting). Any
    /// non-auto value is already a WhisperKit code. Internal, not private, so the
    /// mapping is pinned by a `@testable` unit test without widening the public API.
    var whisperKitLanguageCode: String? {
        self == .auto ? nil : rawValue
    }
}
