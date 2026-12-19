import Foundation
import Testing

@testable import SlovoCore
import SlovoTestSupport

// The Mute Audio While Dictating switch, exercised through the REAL running composition
// (`PipelineFactory.makeOrchestrator` over the seam fakes — never a hand-wired
// copy). The switch is a CAPTURE-stage flag: MUTE is gated on the flag the dictation
// read when its recording began, while RESTORE stays gated ONLY on the stashed prior
// audio, so the mute/restore invariant never depends on the switch.
@Suite("Orchestrator mute-while-dictating")
struct OrchestratorMuteWhileDictatingTests {
    private static var vocab: [Term] {
        [Term(term: "ExampleCorp", expansion: nil, lang: .en, weight: 9)]
    }

    /// Builds a running orchestrator via the REAL factory over seam fakes, with the
    /// mute switch starting at `mutingEnabled` and the given audio observer wired in.
    private static func orchestrator(
        mutingEnabled: Bool,
        audio: FakeSystemAudioController
    ) -> Orchestrator {
        let state = AppState(config: Config(mutesSystemAudioWhileDictating: mutingEnabled), isOpenRouterKeyPresent: true)
        return PipelineFactory.makeOrchestrator(
            dependencies: .fakes(
                vocabulary: vocab,
                audio: audio,
                log: RedactionSafeLog(subsystem: "slovo", category: "orch-mute-test"),
                settings: FakeSettingsSource(state.dictationSettings).provider
            )
        )
    }

    /// AC3: with muting OFF, a full session skips BOTH the mute and the restore —
    /// nothing is silenced, so nothing is restored.
    /// Stated sensitivity: drop the flag guard in `execute(.muteSystemOutput)` (mute
    /// unconditionally) → muteCount == 1 → RED.
    @Test
    func mutingDisabledSkipsMuteAndRestore() async {
        let audio = FakeSystemAudioController(muteReturns: .fakeDevice42)
        let orchestrator = Self.orchestrator(mutingEnabled: false, audio: audio)

        await orchestrator.dictatePastReadinessCue()

        #expect(audio.muteCount == 0, "muting disabled must skip the mute; got \(audio.muteCount)")
        #expect(audio.restoredDeviceIDs.isEmpty, "nothing muted → nothing restored; got \(audio.restoredDeviceIDs)")
    }
}
