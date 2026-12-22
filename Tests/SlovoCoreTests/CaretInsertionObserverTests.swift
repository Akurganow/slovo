import Testing

import SlovoCore
import SlovoTestSupport

// The clipboard may come back only once the pasted text has landed. The
// observer decides that from the focused field's caret, never from its text.
@Suite("Injection — CaretInsertionObserver")
struct CaretInsertionObserverTests {
    private static let field = ElementIdentity("field-A")
    /// Seven UTF-16 units but four `Character`s: the thumbs-up with a skin tone is one
    /// `Character` of two code points, four units.
    private static let text = "ok 👍🏽"
    private static let length = 7

    private static func reading(_ element: ElementIdentity = field, at location: Int, length: Int = 0) -> CaretReading {
        CaretReading(element: element, processID: 7, location: location, length: length)
    }

    private static let baseline = reading(at: 10)
    private static let landed = reading(at: 10 + length)

    private struct Result {
        let outcome: CaretInsertionObserver.Outcome
        let reads: Int
        let elapsed: Duration
    }

    /// Waits out `text` on fake time. Each poll takes `pollTakes` of it.
    private static func wait(readings: [CaretReading?], pollTakes: Duration = .zero) async -> Result {
        let time = FakeTimeSource()
        let reader = FakeCaretReader(readings: readings, onPoll: { time.advance(by: pollTakes) })
        let observer = CaretInsertionObserver(reader: reader, makeTimer: { time.makeTimer() })
        let outcome = await observer.observe(inserting: text)()
        return Result(outcome: outcome, reads: reader.readCount, elapsed: time.elapsed)
    }

    /// Stated sensitivity: compare the caret with `baseline.location` instead of `baseline.location + n` → RED.
    /// Stated sensitivity: drop the empty-selection check → a selection starting after the text is accepted → RED.
    /// Stated sensitivity: drop the element comparison → another field is accepted → RED.
    /// Stated sensitivity: compare with `baseline.location + baseline.length + n` → the replaced-selection row is rejected → RED.
    /// Stated sensitivity: count `Character`s instead of UTF-16 units → the emoji text never lands → RED.
    /// Stated sensitivity: add the length with a trapping `+` → the largest-number row ends the process → RED.
    @Test
    func caretRightAfterTheInsertedTextIsTheOnlyLanding() async {
        let inserted = Self.length
        let rows: [(String, CaretReading, CaretReading, Bool)] = [
            ("caret after the text", Self.baseline, Self.landed, true),
            ("paste replaced a selection", Self.reading(at: 10, length: 4), Self.landed, true),
            ("caret unchanged", Self.baseline, Self.baseline, false),
            ("caret short of the text", Self.baseline, Self.reading(at: 10 + inserted - 1), false),
            ("caret past the text", Self.baseline, Self.reading(at: 10 + inserted + 1), false),
            ("selection starts after the text", Self.baseline, Self.reading(at: 10 + inserted, length: 1), false),
            ("another element", Self.baseline, Self.reading(ElementIdentity("field-B"), at: 10 + inserted), false),
            ("baseline at the largest number", Self.reading(at: .max), Self.landed, false),
        ]
        for (name, baseline, current, expected) in rows {
            #expect(current.followsInsertion(of: inserted, since: baseline) == expected, "\(name)")
        }
        let result = await Self.wait(readings: [Self.baseline, Self.landed])
        #expect(result.outcome == .landed, "the observer must count UTF-16 units of the text")
    }

    /// Stated sensitivity: always wait for the deadline → the outcome is `.deadline` → RED.
    @Test
    func aLandingEndsTheWaitBeforeTheDeadline() async {
        let result = await Self.wait(readings: [Self.baseline, Self.baseline, Self.landed])

        #expect(result.outcome == .landed)
        #expect(result.elapsed < CaretInsertionObserver.deadline)
    }

    /// Stated sensitivity: end the wait at the first miss → it ends before the deadline → RED.
    /// Stated sensitivity: end the wait at once without a baseline → it ends before the deadline → RED.
    /// Stated sensitivity: count reads instead of elapsed time → the slow case makes far more reads → RED.
    @Test(arguments: [
        ([nil], Duration.zero, CaretInsertionObserver.Outcome.noBaseline, 1),
        ([Self.baseline, nil, Self.baseline, Self.reading(at: 12)], Duration.zero, CaretInsertionObserver.Outcome.deadline, nil),
        ([Self.baseline, Self.baseline], Duration.seconds(1), CaretInsertionObserver.Outcome.deadline, 4),
    ] as [([CaretReading?], Duration, CaretInsertionObserver.Outcome, Int?)])
    func withoutALandingTheWaitEndsOnlyAtTheDeadline(
        readings: [CaretReading?],
        pollTakes: Duration,
        outcome: CaretInsertionObserver.Outcome,
        reads: Int?
    ) async {
        let result = await Self.wait(readings: readings, pollTakes: pollTakes)

        #expect(result.outcome == outcome)
        #expect(result.elapsed >= CaretInsertionObserver.deadline)
        if let reads { #expect(result.reads == reads, "no poll without a baseline; a slow read ends the wait late, not more reads") }
    }
}
