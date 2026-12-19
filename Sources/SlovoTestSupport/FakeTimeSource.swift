import SlovoCore
import Synchronization

/// The time source of a `CaretInsertionObserver`, driven by a test. Its time starts at
/// zero and moves only when a sleep or `advance(by:)` moves
/// it. A sleep records `.wait` into a wired `FakePasteboard`, advances time by its
/// duration and returns at once, or, when held, only after `release()`, which opens
/// every sleep, now and later.
public final class FakeTimeSource: Sendable {
    private let gate: AsyncStream<Void>
    private let opener: AsyncStream<Void>.Continuation
    private let now = Mutex(Duration.zero)
    private let recorder: FakePasteboard?

    public init(held: Bool = false, recordingInto recorder: FakePasteboard? = nil) {
        self.recorder = recorder
        (gate, opener) = AsyncStream<Void>.makeStream()
        if !held { opener.finish() }
    }

    public var elapsed: Duration { now.withLock { $0 } }

    public func release() {
        opener.finish()
    }

    public func advance(by duration: Duration) {
        now.withLock { $0 += duration }
    }

    public func makeTimer() -> WaitTimer {
        let start = elapsed
        return WaitTimer(
            sleep: { await self.sleep($0) },
            elapsed: { self.elapsed - start }
        )
    }

    private func sleep(_ duration: Duration) async {
        recorder?.recordWait()
        advance(by: duration)
        for await _ in gate {}
    }
}
