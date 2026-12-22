import Synchronization
import Testing

import SlovoCore
import SlovoTestSupport

@Suite("Dictation failure sound cues")
struct DictationFailureSoundCueTests {
    private static let failureStatuses: [StatusMessage] = [
        .cleanupUnavailableInsertedAsSpoken,
        .accessibilityDenied,
        .transcriptionFailed,
        .secureFieldActive,
        .injectionFailed,
        .microphoneUnavailable,
        .noSpeechDetected,
        .outputMuteFailed,
        .outputRestoreFailed,
    ]

    /// Sensitivity: wiring Error outside the shared status funnel either misses
    /// cleanup fallback or duplicates a cue; changing the forwarded status breaks
    /// the same-event assertion.
    @Test
    func oneStatusEventReportsItselfAndQueuesExactlyOneError() {
        for status in Self.failureStatuses {
            let reported = Mutex<[StatusMessage]>([])
            let cues = FakeDictationCueController()
            cues.beginSession()
            let dependencies = Self.dependencies(cues: cues) { value in
                reported.withLock { $0.append(value) }
            }

            dependencies.reportStatus(status)

            #expect(reported.withLock { $0 } == [status], "the glyph/status surface must receive the same event")
            #expect(cues.playedCues == [.error], "\(status) must enqueue exactly one Error cue")
        }
    }

    private static func dependencies(
        cues: FakeDictationCueController,
        statusReporter: @escaping @Sendable (StatusMessage) -> Void = { _ in }
    ) -> Dependencies {
        .fakes(
            cues: cues,
            log: RedactionSafeLog(subsystem: "slovo", category: "failure-cue-test"),
            statusReporter: statusReporter
        )
    }
}
