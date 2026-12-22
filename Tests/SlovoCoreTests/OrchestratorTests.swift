import Foundation
import Testing
import Synchronization

@testable import SlovoCore
import SlovoTestSupport

// Running pipeline + degradation + the FOLDED vocab→biasTerms, single-flight (no
// second mute/capture).
//
// Drives the REAL `Orchestrator` over the existing seam FAKES.
// The suite asserts the transcriber received the resolved vocab as `biasTerms`.
// The fold sits in the actor's `.beginCapture` path.
//
// SEED-LEAK RULE: synthetic neutral public anchors only.
@Suite("Orchestrator pipeline")
struct OrchestratorTests {
    private static func deps(
        transcriber: any Transcriber,
        cleaner: FakeCleaner,
        injector: FakeInjector,
        vocabulary: [Term] = Dependencies.anchorVocabulary,
        settings: FakeSettingsSource = FakeSettingsSource()
    ) -> Dependencies {
        .fakes(
            transcriber: transcriber, cleaner: cleaner, injector: injector, vocabulary: vocabulary,
            log: RedactionSafeLog(subsystem: "slovo", category: "orch-test"), settings: settings.provider
        )
    }

    /// One uncapped read feeds both consumers: the orchestrator hands the WHOLE
    /// vocabulary to ASR bias and to cleanup context alike, and each budgets it
    /// downstream (bias switch on, so both consumers are observable). The fixture is
    /// 65 terms so it outgrows every plausible cap; the earlier 3-term version let a
    /// reintroduced `prefix(50)` pass unnoticed.
    /// Stated sensitivity: reintroduce `prefix(50)` inside the actor → both arrays hold
    /// 50 terms instead of 65 → RED; `prefix(25)` and `prefix(10)` redden identically.
    /// Cap only one consumer → that array alone shortens and the two diverge → RED.
    @Test
    func fullVocabularyFeedsBothTranscriberBiasAndCleanerContext() async {
        // Weights descend with the index, so the expected order is the seeded order.
        let vocabulary = (1...65).map { index in
            Term(term: String(format: "term-%03d", index), expansion: nil, lang: .en, weight: 100 - index)
        }
        let expected = vocabulary.map(\.term)
        let transcriber = FakeTranscriber(outcome: .success("hi"))
        let cleaner = FakeCleaner(outcome: .success("HI"))
        let injector = FakeInjector(outcome: .success)
        let biased = AppState(config: Config(usesVocabularyBias: true), isOpenRouterKeyPresent: true).dictationSettings
        let orchestrator = Orchestrator(
            dependencies: Self.deps(
                transcriber: transcriber,
                cleaner: cleaner,
                injector: injector,
                vocabulary: vocabulary,
                settings: FakeSettingsSource(biased)
            )
        )

        await orchestrator.dictate()

        #expect(transcriber.calls.last?.biasTerms.map(\.term) == expected,
                "ASR biasTerms must carry all 65 terms, uncapped; got \(transcriber.calls.last?.biasTerms.count ?? 0)")
        #expect(cleaner.calls.last?.context.vocabulary.map(\.term) == expected,
                "cleaner context must carry the same 65 terms; got \(cleaner.calls.last?.context.vocabulary.count ?? 0)")
    }

    /// Every cleanup failure ends the same way: the raw transcript is inserted once, one
    /// notice is reported, and the failure observer receives the error itself.
    /// Stated sensitivity: feed `.cleaned` an empty string in the actor's catch → RED; drop
    /// the notice, or report it twice → RED; drop the `onCleanupFailure` call, or skip one
    /// of the eleven errors → RED.
    @Test(arguments: [
        CleanupError.missingKey, .timedOut, .offline, .tls, .transport, .badResponse,
        .rateLimited(retryAfter: 1), .modelUnavailable, .refused, .noText, .incomplete,
    ])
    func everyCleanupFailureInsertsTheRawTranscriptWithOneNotice(failure: CleanupError) async {
        let notices = Mutex<[StatusMessage]>([])
        let observed = Mutex<[CleanupError]>([])
        let injector = FakeInjector(outcome: .success)
        var dependencies = Dependencies.fakes(
            cleaner: FakeCleaner(outcome: .failure(failure)),
            injector: injector,
            log: RedactionSafeLog(subsystem: "slovo", category: "orch-test"),
            statusReporter: { status in notices.withLock { $0.append(status) } }
        )
        dependencies.onCleanupFailure = { error in observed.withLock { $0.append(error) } }

        await Orchestrator(dependencies: dependencies).dictate()

        #expect(injector.calls == ["hi"])
        #expect(notices.withLock { $0 } == [.cleanupUnavailableInsertedAsSpoken])
        // `CleanupError` is not Equatable, so the errors compare by their description.
        #expect(observed.withLock { $0.map { "\($0)" } } == ["\(failure)"])
    }

    /// A persisted `cleanup.enabled=false` is a first-class user-off mode, not a
    /// degradation: loaded end-to-end from the stored blob, the dictation reads
    /// `runsCleaner` false, skips the cleaner and injects the RAW transcript. A
    /// settings value with `runsCleaner` true then cleans again, so the skip is
    /// decided per dictation. This is the only test covering the full path (stored
    /// blob → `ConfigStore.load` → `AppState.dictationSettings` → the dictation's
    /// read); the override-based `OrchestratorCleanupToggleTests` bypass that mapping.
    /// Stated sensitivity: restore the discard-decode (`cleanup.enabled` read as
    /// its default), or drop both `runsCleaner` derivations (`Config.cleanupConfig`
    /// and the availability override in `AppState.effectiveCleanupConfig`), or
    /// remove the `sessionSettings.cleanup.runsCleaner` guard -> `runsCleaner` reads
    /// `true`, the cleaner is called, and "HI" is injected -> RED. Keep the first
    /// dictation's settings for the next one -> the second dictation injects "hi"
    /// -> RED.
    @Test
    func persistedDisabledConfigSkipsCleanerEndToEnd() async throws {
        let transcriber = FakeTranscriber(outcome: .success("hi"))
        let cleaner = FakeCleaner(outcome: .success("HI"))
        let injector = FakeInjector(outcome: .success)
        let config = ConfigStore.load(from: FakeUserDefaults(dataByKey: [
            ConfigStore.defaultKey: Data("""
            {
              "language": "ru",
              "keepWarmSeconds": 45,
              "trigger": "fn",
              "mode": "hold",
              "asr": { "backend": "speechtranscriber", "model": "system-dictation" },
              "cleanup": {
                "enabled": false,
                "provider": "openrouter",
                "openRouterModel": "openai/gpt-6-luna",
                "writingStyle": "formal"
              }
            }
            """.utf8),
        ]))
        let settings = FakeSettingsSource(AppState(config: config, isOpenRouterKeyPresent: true).dictationSettings)
        let dependencies = Self.deps(transcriber: transcriber, cleaner: cleaner, injector: injector, settings: settings)
        let orchestrator = Orchestrator(dependencies: dependencies)

        await orchestrator.dictate()

        #expect(cleaner.calls.isEmpty,
                "a persisted enabled=false must skip the cleaner, not attempt it; got \(cleaner.calls.count) calls")
        #expect(injector.calls.last == "hi",
                "cleanup-off injects the raw transcript, not a cleaned result; got \(String(describing: injector.calls.last))")

        var turnedOn = AppState(config: config, isOpenRouterKeyPresent: true).dictationSettings
        turnedOn.cleanup.runsCleaner = true
        settings.replace(with: turnedOn)
        await orchestrator.dictate()

        #expect(injector.calls.last == "HI",
                "turning cleanup back on must reach the cleaner; got \(String(describing: injector.calls.last))")
    }

    /// An unexpected cleaner error (not a `CleanupError`, here a cancellation)
    /// keeps the user's words: the raw transcript is inserted, reported once as
    /// `.cleanupUnavailableInsertedAsSpoken` with the Error cue after End, and the
    /// session returns to idle. The owner decided this, so an unexpected error ends
    /// like an expected cleanup failure.
    /// Stated sensitivity: feed `.cleaned` an empty string in the catch → RED; report
    /// through `deps.statusReporter` instead of `deps.reportStatus` → no Error cue → RED.
    @Test
    func unexpectedCleanerFailureInsertsTheSpokenText() async {
        let reported = Mutex<[StatusMessage]>([])
        let injector = FakeInjector(outcome: .success)
        let cues = FakeDictationCueController()
        let orchestrator = Orchestrator(
            dependencies: .fakes(
                transcriber: FakeTranscriber(outcome: .success("hi")),
                cleaner: ThrowingCleaner(CancellationError()),
                injector: injector,
                vocabulary: Dependencies.anchorVocabulary,
                cues: cues,
                log: RedactionSafeLog(subsystem: "slovo", category: "orch-test"),
                statusReporter: { status in reported.withLock { $0.append(status) } }
            )
        )

        await orchestrator.dictate()

        #expect(injector.calls == ["hi"],
                "an unexpected cleaner error must insert the spoken text; got \(injector.calls)")
        let statuses = reported.withLock { $0 }
        #expect(statuses.filter { $0 == .cleanupUnavailableInsertedAsSpoken }.count == 1,
                "the spoken-text status must be reported exactly once; got \(statuses)")
        #expect(cues.events.filter { $0 == .enqueue(.end) || $0 == .enqueue(.error) } == [.enqueue(.end), .enqueue(.error)],
                "the Error cue must follow End; got \(cues.events)")
        #expect(await orchestrator.currentState() == .idle,
                "the session must return to idle after the spoken text is inserted")
    }

    /// A transcription failure yields no text, so nothing is injected and the
    /// FSM contains the failure back to idle.
    /// Stated sensitivity: swallowing transcription failure in `finishAndContinue`
    /// without feeding `.failed` leaves the actor stuck in `.processing` → RED.
    @Test
    func transcriptionFailureDoesNotInjectAndReturnsToIdle() async {
        let injector = FakeInjector(outcome: .success)
        let orchestrator = Orchestrator(
            dependencies: Self.deps(
                transcriber: FakeTranscriber(outcome: .failure(.backendUnavailable)),
                cleaner: FakeCleaner(outcome: .success("HI")),
                injector: injector
            )
        )

        await orchestrator.dictate()

        #expect(injector.calls.isEmpty,
                "a transcription failure must not inject text; got \(injector.calls)")
        #expect(await orchestrator.currentState() == .idle,
                "a contained transcription failure must return the session to idle")
    }

    /// Single-flight: a second Start while processing is IGNORED — no second
    /// capture. The no-second-mute half is pinned in `DictationFsmMuteTests`.
    /// Stated sensitivity: allow re-entry → the recorder starts a second capture,
    /// or the state leaves processing → RED.
    @Test
    func secondStartWhileProcessingDoesNotReCapture() async {
        let transcriber = BlockingTranscriber(outcome: .success("hi"))
        let cleaner = FakeCleaner(outcome: .success("HI"))
        let injector = FakeInjector(outcome: .success)
        let recorder = FakeAudioRecorder(authorizer: FakeMicrophoneAuthorizer(authorized: true))
        let orchestrator = Orchestrator(
            dependencies: .fakes(
                transcriber: transcriber,
                cleaner: cleaner,
                injector: injector,
                vocabulary: Dependencies.anchorVocabulary,
                recorder: recorder,
                log: RedactionSafeLog(subsystem: "slovo", category: "orch-test")
            )
        )

        // Drive into processing: Start (capture) then Stop (→ processing).
        await orchestrator.handle(.startRequested)
        await orchestrator.handle(.stopRequested(.plain))
        await transcriber.waitUntilCalled()
        let captureAfterFirst = recorder.engineStartCount

        // A second Start while processing must be single-flight-ignored.
        await orchestrator.handle(.startRequested)

        #expect(await orchestrator.currentState() == .processing,
                "single-flight: state must stay processing while the pipeline is in flight")
        #expect(recorder.engineStartCount == captureAfterFirst,
                "single-flight: a second Start must NOT re-capture; engineStartCount went \(captureAfterFirst)→\(recorder.engineStartCount)")

        await transcriber.release()
        await orchestrator.awaitPipelineDrain()
    }
}
