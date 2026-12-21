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
        .fakes(
            cleaner: cleaner,
            log: RedactionSafeLog(subsystem: "slovo", category: "orch-hints-test"),
            settings: FakeSettingsSource(
                AppState(config: Config(), isOpenRouterKeyPresent: true).dictationSettings
            ).provider,
            inputSourceLanguage: inputSource
        )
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

        await orchestrator.dictate()

        #expect(cleaner.calls.last?.hints.inputLocale == "ru")
    }
}
