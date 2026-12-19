@testable import SlovoCore
import SlovoTestSupport

extension PriorAudioState {
    /// Device 42, muted through its mute switch and not muted before, so a restore writes to the device.
    static let fakeDevice42 = Self(deviceID: 42, method: .mute, wasAlreadyMuted: false, priorVolumeScalar: nil)
}

extension Dependencies {
    /// Two public anchor terms, the vocabulary the pipeline suites dictate with.
    static var anchorVocabulary: [Term] {
        [
            Term(term: "ExampleCorp", expansion: nil, lang: .en, weight: 9),
            Term(term: "GitHub", expansion: nil, lang: .en, weight: 7),
        ]
    }

    /// The seam fakes an orchestrator suite drives. By default the transcriber hears
    /// "hi", the cleaner returns "HI", insertion succeeds, the vocabulary is empty,
    /// the microphone is authorized and a mute returns `PriorAudioState.fakeDevice42`.
    /// A test passes the seams its scenario controls.
    static func fakes(
        transcriber: any Transcriber = FakeTranscriber(outcome: .success("hi")),
        cleaner: any Cleaner = FakeCleaner(outcome: .success("HI")),
        injector: any Injector = FakeInjector(outcome: .success),
        vocabulary: [Term] = [],
        audio: any SystemAudioController = FakeSystemAudioController(muteReturns: .fakeDevice42),
        recorder: any AudioRecorder = FakeAudioRecorder(authorizer: FakeMicrophoneAuthorizer(authorized: true)),
        cues: any DictationCueController = FakeDictationCueController(),
        log: RedactionSafeLog,
        settings: @escaping @Sendable () async -> DictationSettings = FakeSettingsSource().provider,
        statusReporter: @escaping @Sendable (StatusMessage) -> Void = { _ in },
        inputSourceLanguage: (any InputSourceLanguageReading)? = nil,
        termMissRecorder: (any TermMissRecording)? = nil
    ) -> Self {
        Self(
            transcriber: transcriber,
            cleaner: cleaner,
            injector: injector,
            personalization: FakePersonalizationSource(terms: vocabulary),
            audio: audio,
            recorder: recorder,
            cueController: cues,
            log: log,
            settings: settings,
            statusReporter: statusReporter,
            inputSourceLanguage: inputSourceLanguage,
            termMissRecorder: termMissRecorder
        )
    }
}

// Nonisolated, so each key edge is its own call into the actor, as a key monitor makes it.
extension Orchestrator {
    /// One dictation whose key-up follows key-down with no wait for the readiness cue.
    nonisolated func dictate(_ mode: DictationMode = .plain) async {
        await handle(.startRequested)
        await releaseHold(mode)
    }

    /// One dictation held past the readiness cue, which is when the mute lands. A
    /// release that beats the cue leaves audio untouched.
    nonisolated func dictatePastReadinessCue() async {
        await startHold()
        await releaseHold()
    }

    /// Key-down, then waits for the readiness cue.
    nonisolated func startHold() async {
        await handle(.startRequested)
        await awaitReadinessCue()
    }

    /// Key-up, then waits until the pipeline drains.
    nonisolated func releaseHold(_ mode: DictationMode = .plain) async {
        await handle(.stopRequested(mode))
        await awaitPipelineDrain()
    }
}
