import Foundation
import Testing

@testable import SlovoCore
import SlovoTestSupport

@Suite("Orchestrator cleanup hints")
struct OrchestratorCleanupHintsTests {
    private static func deps(
        cleaner: FakeCleaner,
        inputSource: (any InputSourceLanguageReading)?
    ) -> Dependencies {
        Dependencies(
            transcriber: FakeTranscriber(outcome: .success("hi")),
            cleaner: cleaner,
            injector: FakeInjector(outcome: .success),
            personalization: FakePersonalizationSource(terms: []),
            audio: FakeSystemAudioController(
                muteReturns: PriorAudioState(deviceID: 42, method: .mute, wasAlreadyMuted: false, priorVolumeScalar: nil)
            ),
            recorder: FakeAudioRecorder(authorizer: FakeMicrophoneAuthorizer(authorized: true)),
            cueController: FakeDictationCueController(),
            log: RedactionSafeLog(subsystem: "slovo", category: "orch-hints-test"),
            settings: FakeSettingsSource(
                AppState(config: Config(), isOpenRouterKeyPresent: true).dictationSettings
            ).provider,
            inputSourceLanguage: inputSource
        )
    }

    private static func runSession(_ orchestrator: Orchestrator) async {
        await orchestrator.handle(.startRequested)
        await orchestrator.handle(.stopRequested(.plain))
        await orchestrator.awaitPipelineDrain()
    }

    /// Stated sensitivity: an orchestrator that never gathers/forwards hints passes
    /// empty hints to the cleaner — the recorded locale is nil → RED.
    @Test
    func inputLocaleReadAtKeyUpReachesTheCleaner() async {
        let cleaner = FakeCleaner(outcome: .success("HI"))
        let orchestrator = PipelineFactory.makeOrchestrator(
            dependencies: Self.deps(
                cleaner: cleaner,
                inputSource: FakeInputSourceLanguageReader(language: "ru")
            )
        )

        await Self.runSession(orchestrator)

        #expect(cleaner.calls.last?.hints.inputLocale == "ru")
    }
}
