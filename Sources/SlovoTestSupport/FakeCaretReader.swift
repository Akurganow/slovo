import SlovoCore
import Synchronization

/// A `FocusedCaretReader` fake that answers from a script: the first read returns
/// `readings[0]`, the next `readings[1]`, and the last one repeats. A nil entry is
/// a read that finds no caret. `readCount` counts every read, baseline and polls.
/// The baseline records `.baseline` and each poll `.read` into a wired
/// `FakePasteboard`. `onBaseline` and `onPoll` run when that read is answered, for a
/// test that acts at that moment: a quit, or time passing during a slow read.
public final class FakeCaretReader: FocusedCaretReader {
    private let readings: [CaretReading?]
    private let recorder: FakePasteboard?
    private let onBaseline: @Sendable () -> Void
    private let onPoll: @Sendable () -> Void
    private let calls = Mutex<Int>(0)

    @preconcurrency  // the closures are Sendable; Swift 5 callers pass non-Sendable ones
    public init(
        readings: [CaretReading?],
        recordingInto recorder: FakePasteboard? = nil,
        onBaseline: @escaping @Sendable () -> Void = {},
        onPoll: @escaping @Sendable () -> Void = {}
    ) {
        self.readings = readings
        self.recorder = recorder
        self.onBaseline = onBaseline
        self.onPoll = onPoll
    }

    public var readCount: Int {
        calls.withLock { $0 }
    }

    public func baseline() async -> CaretReading? {
        recorder?.recordBaseline()
        onBaseline()
        return next()
    }

    public func poll(of reading: CaretReading) async -> CaretReading? {
        recorder?.recordRead()
        onPoll()
        return next()
    }

    private func next() -> CaretReading? {
        let index = calls.withLock { count in
            defer { count += 1 }
            return min(count, readings.count - 1)
        }
        return readings[index]
    }
}
