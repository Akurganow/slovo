import Foundation
import Testing
import WhisperKit

@testable import SlovoCore
import SlovoTestSupport

@Suite("WhisperKit live transcription")
struct WhisperKitLiveTranscriptionTests {
    private struct DecodeFailure: Error {}

    /// Sensitivity: moving sample delivery back into `finish()` leaves this list
    /// empty before key-up, so the first expectation goes RED.
    @Test
    func feedReachesTheLiveSessionBeforeFinish() async throws {
        let engine = FakeSpeechEngine(finalize: .success("ready"))
        let converter = FakeAudioConverter(outcomes: [.samples(TranscriberFixtures.samples(160))])
        let transcriber = TranscriberFixtures.makeTranscriber(engine: engine, converter: converter)

        try await transcriber.begin(language: .auto)
        try await transcriber.feed(TranscriberFixtures.chunk())

        #expect(engine.streamAppendCalls == [160])
        #expect(engine.streamFinishCount == 0)
    }

    /// Sensitivity: starting the native stream lazily from `feed()` or `finish()`
    /// leaves the count at zero immediately after key-down.
    @Test
    func beginStartsTheLiveSession() async throws {
        let engine = FakeSpeechEngine()
        let transcriber = TranscriberFixtures.makeTranscriber(engine: engine)

        try await transcriber.begin(language: .auto)

        #expect(engine.streamStartCount == 1)
    }

    /// Sensitivity: routing cancel through finalization increments finish or returns
    /// a result, while failing to stop the stream leaves cancel at zero.
    @Test
    func cancelStopsWithoutFinalizing() async throws {
        let engine = FakeSpeechEngine(finalize: .success("must not return"))
        let transcriber = try await TranscriberFixtures.transcriberFedOneChunk(engine: engine)

        await transcriber.cancel()

        #expect(engine.streamCancelCount == 1)
        #expect(engine.streamFinishCount == 0)
    }

    /// Sensitivity: decoding the entire recording after a live pass changes the
    /// boundary from 1.25 to zero and duplicates already-confirmed text.
    @Test
    func unfinishedTailStartsAtTheConfirmedBoundary() {
        let state = WhisperKitStreamState(
            confirmedText: "confirmed ",
            unconfirmedText: "old tail",
            confirmedEndSeconds: 1.25
        )

        #expect(
            WhisperKitTailFinalization.plan(
                totalSampleCount: 36_000,
                tailSampleCount: 16_000,
                minimumDecodableTailSampleCount: 16_000,
                relativeEnergy: [0.5, 0.5],
                state: state
            ) == .decode(confirmedPrefix: "confirmed ", liveTail: "old tail", fromSeconds: 1.25)
        )
    }

    /// Sensitivity: populating the fallback for a tail above the minimum lets an
    /// EMPTY final decode resurrect stale unconfirmed streaming text, weakening
    /// the empty-result invariant (an empty decode of such a tail is the
    /// decoder's verdict and must stay empty).
    @Test
    func decodableTailCarriesNoFallbackText() {
        let state = WhisperKitStreamState(
            confirmedText: "confirmed ",
            unconfirmedText: "stale guess",
            confirmedEndSeconds: 1.25
        )

        #expect(
            WhisperKitTailFinalization.plan(
                totalSampleCount: 100_000,
                tailSampleCount: 80_000,
                minimumDecodableTailSampleCount: 16_000,
                relativeEnergy: [0.5, 0.5],
                state: state
            ) == .decode(confirmedPrefix: "confirmed ", liveTail: "", fromSeconds: 1.25)
        )
    }

    /// Sensitivity: dropping the boundary subtraction (whole recording as the
    /// tail) or composing the confirmed text into the live tail silently
    /// re-widens the hallucination guard — the two wiring regressions the
    /// source anchors alone cannot catch.
    @Test
    func tailSpanIsTheSpanAfterTheConfirmedBoundary() {
        let state = WhisperKitStreamState(
            confirmedText: "confirmed ",
            unconfirmedText: "tail words",
            confirmedEndSeconds: 1.25
        )

        let span = state.tailSpan(totalSampleCount: 36_000, sampleRate: 16_000)

        #expect(span.sampleCount == 16_000)
        #expect(span.liveText == "tail words")
    }

    /// Sensitivity: an early exit in `plan` for a recording shorter than one
    /// second (returning `.noAudio` or `.silent` for it) skips its one required
    /// final decode.
    @Test
    func subsecondUtteranceIsFinalizedFromTheBeginning() {
        #expect(
            WhisperKitTailFinalization.plan(
                totalSampleCount: 8_000,
                tailSampleCount: 8_000,
                minimumDecodableTailSampleCount: 16_000,
                relativeEnergy: [0.4, 0.4],
                state: WhisperKitStreamState()
            ) == .decode(confirmedPrefix: "", liveTail: "", fromSeconds: 0)
        )
    }

    /// Sensitivity: delegating `startRecordingLive` to WhisperKit's AudioProcessor
    /// would open hardware; this direct call is intentionally a synchronous reset,
    /// and replacing it makes the test require mic permission or throw.
    @Test
    func externalStreamInputOwnsSamplesButNoMicrophone() throws {
        let input = WhisperKitStreamInput()

        try input.startRecordingLive(inputDeviceID: nil, callback: nil)
        input.append([0.1, 0.2])
        input.append([0.3])
        #expect(Array(input.audioSamples) == [0.1, 0.2, 0.3])

        try input.startRecordingLive(inputDeviceID: nil, callback: nil)
        #expect(input.audioSamples.isEmpty)
    }

    /// Sensitivity: omitting energy updates leaves VAD with an empty or silent
    /// history, so the loud buffer never crosses WhisperKit's default threshold.
    @Test
    func externalStreamInputFeedsVoiceEnergyToVad() throws {
        let input = WhisperKitStreamInput()
        try input.startRecordingLive(inputDeviceID: nil, callback: nil)

        input.append(Array(repeating: 0, count: 1_600))
        input.append(Array(repeating: 0.5, count: 1_600))

        #expect(input.relativeEnergy.count == 2)
        #expect(input.relativeEnergy.last ?? 0 > 0.3)
    }

    /// Sensitivity: raw concatenation yields `confirmedtail`; joining every part
    /// with its original whitespace can yield doubled spaces.
    @Test
    func transcriptPartsHaveOneStableBoundary() {
        #expect(WhisperKitTranscriptText.compose(["confirmed", "tail"]) == "confirmed tail")
        #expect(WhisperKitTranscriptText.compose([" confirmed ", " tail "]) == "confirmed tail")
    }

    /// Sensitivity: treating every native-loop exit as a normal stop makes the
    /// first assertion fail; treating an explicit recording stop as an error makes
    /// the second assertion throw.
    @Test
    func nativeLoopExitIsAnErrorUnlessRecordingWasExplicitlyStopped() throws {
        let unexpected = WhisperKitStreamStatus()
        unexpected.markStarted()
        unexpected.markLoopEnded()
        #expect(throws: (any Error).self) {
            try unexpected.throwIfUnexpectedExit()
        }

        let expected = WhisperKitStreamStatus()
        expected.markRecording(true)
        expected.markRecording(false)
        expected.markLoopEnded()
        try expected.throwIfUnexpectedExit()
    }

    /// Sensitivity: replacing the supplied boundary with zero, skipping decode, or
    /// dropping either transcript part changes the result or recorded boundary.
    @Test
    func tailPlanExecutorUsesTheBoundaryAndCombinesTheResult() async {
        var decodedFrom: Float?
        let result = await WhisperKitTailFinalization.resolve(
            plan: .decode(confirmedPrefix: "confirmed", liveTail: "live", fromSeconds: 1.25)
        ) { boundary in
            decodedFrom = boundary
            return "tail"
        }

        #expect(decodedFrom == 1.25)
        #expect(result == "confirmed tail")
    }

    /// Sensitivity: dropping the empty-tail fallback silently loses the final
    /// unconfirmed words whenever the post-boundary tail is no longer than
    /// `minimumDecodableTailSampleCount` and the tail decode returns nothing.
    @Test
    func emptyTailDecodeFallsBackToTheLiveUnconfirmedText() async {
        let result = await WhisperKitTailFinalization.resolve(
            plan: .decode(confirmedPrefix: "привет мир", liveTail: "и точка", fromSeconds: 4.2)
        ) { _ in "" }

        #expect(result == "привет мир и точка")
    }

    /// Sensitivity: catching the decode's error in `resolve` returns the confirmed text
    /// without its tail, so no error is thrown and the user loses words with no failure
    /// shown.
    @Test
    func aFailedTailDecodeSurfaces() async {
        await #expect(throws: DecodeFailure.self) {
            _ = try await WhisperKitTailFinalization.resolve(
                plan: .decode(confirmedPrefix: "confirmed", liveTail: "", fromSeconds: 1.25)
            ) { _ in throw DecodeFailure() }
        }
    }

    /// Sensitivity: starting from fresh options instead of the session's loses its
    /// language, so the end of a dictation decodes in another one; dropping the clip
    /// re-decodes confirmed audio; dropping the `if wordTimestamps` condition makes
    /// every key-up decode compute word alignment; dropping the assignment silently
    /// disarms the terminal-hallucination guard.
    @Test(arguments: [true, false])
    func tailOptionsAddTheBoundaryAndTheWordTimingsToTheSessionsOwn(wordTimestamps: Bool) {
        let options = WhisperKitLiveSession.tailDecodingOptions(
            base: DecodingOptions(language: "ru"), fromSeconds: 1.25, wordTimestamps: wordTimestamps
        )

        #expect(options.language == "ru")
        #expect(options.clipTimestamps == [1.25])
        #expect(options.wordTimestamps == wordTimestamps)
    }

    /// A decode whose terminal suffix is both anomalous and timed past the end of
    /// the audio — the shape the terminal-hallucination guard exists to trim.
    private static let trimmableDecode = WhisperKitTailDecode(
        text: "alpha-term beta-term gamma-term delta-term",
        words: [
            WhisperKitDecodedWord(text: "alpha-term", probability: 0.99, startSeconds: 0.1, endSeconds: 0.4),
            WhisperKitDecodedWord(text: "beta-term", probability: 0.99, startSeconds: 0.5, endSeconds: 0.8),
            WhisperKitDecodedWord(text: "gamma-term", probability: 0.05, startSeconds: 1.01, endSeconds: 1.21),
            WhisperKitDecodedWord(text: "delta-term", probability: 0.05, startSeconds: 1.21, endSeconds: 1.41),
        ]
    )

    /// Sensitivity: emptying the non-guarded return discards every tail decode that
    /// does not qualify for guarding — the common path for ordinary-length
    /// dictations. The fixture WOULD be trimmed if the guard ran, so a body that
    /// ignores `shouldGuard` and guards anyway also goes RED here.
    @Test
    func nonGuardedFinalizeReturnsTheDecodedTextVerbatim() {
        let resolution = WhisperKitTailFinalization.finalizeTail(
            Self.trimmableDecode,
            shouldGuard: false,
            liveTailText: "alpha-term beta-term",
            audioDurationSeconds: 1
        )

        #expect(resolution.text == Self.trimmableDecode.text)
        #expect(!resolution.guardTrimmed)
    }

    /// Sensitivity: discarding the guard's result returns the hallucinated decode,
    /// and handing the guard `words: []` makes `resolve` an unconditional no-op that
    /// returns that same decode — both break the `liveTailText` expectation and the
    /// raised `guardTrimmed` flag.
    @Test
    func guardedFinalizeTrimsTheAnomalousTerminalSuffix() {
        let liveTailText = "alpha-term beta-term"

        let resolution = WhisperKitTailFinalization.finalizeTail(
            Self.trimmableDecode,
            shouldGuard: true,
            liveTailText: liveTailText,
            audioDurationSeconds: 1
        )

        #expect(resolution.text == liveTailText)
        #expect(resolution.guardTrimmed)
    }

    /// Sensitivity: zeroing `audioDurationSeconds` puts every word past the end of
    /// the audio, so this benign trailing word scores as a hallucination and is
    /// trimmed out of a correct transcript — silent data loss, caught here as a
    /// shortened text and a raised flag.
    @Test
    func guardedFinalizeKeepsABenignSuffixInsideTheAudio() {
        let decode = WhisperKitTailDecode(
            text: "alpha-term omega-term",
            words: [
                WhisperKitDecodedWord(text: "alpha-term", probability: 0.99, startSeconds: 0.1, endSeconds: 0.5),
                WhisperKitDecodedWord(text: "omega-term", probability: 0.05, startSeconds: 0.94, endSeconds: 0.99),
            ]
        )

        let resolution = WhisperKitTailFinalization.finalizeTail(
            decode,
            shouldGuard: true,
            liveTailText: "alpha-term",
            audioDurationSeconds: 1
        )

        #expect(resolution.text == decode.text)
        #expect(!resolution.guardTrimmed)
    }
}
