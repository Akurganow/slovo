/// The one source of time for a wait: it sleeps, and says how long the wait has run.
/// Injected so tests drive time without the wall clock.
public struct WaitTimer: Sendable {
    public let sleep: @Sendable (Duration) async -> Void
    public let elapsed: @Sendable () -> Duration

    @preconcurrency  // the closures are Sendable; Swift 5 callers pass non-Sendable ones
    public init(sleep: @escaping @Sendable (Duration) async -> Void, elapsed: @escaping @Sendable () -> Duration) {
        self.sleep = sleep
        self.elapsed = elapsed
    }

    /// A timer that starts now.
    public static func live() -> WaitTimer {
        let start = ContinuousClock.now
        return WaitTimer(
            sleep: { try? await Task.sleep(for: $0) },
            elapsed: { ContinuousClock.now - start }
        )
    }
}

/// Decides from the focused field's caret whether pasted text has landed. The
/// injector awaits the returned wait after ⌘V, so the clipboard comes back once
/// the landing is seen or the deadline has passed.
public struct CaretInsertionObserver: Sendable {
    /// How the wait ended. Logged by the injector as one static mark.
    public enum Outcome: Sendable {
        case landed
        case deadline
        case noBaseline
    }

    /// Starts nothing until awaited. Its first action is the first read, or, with no
    /// baseline, the only sleep.
    public typealias Wait = @Sendable () async -> Outcome

    /// The restore is invisible, so its timing does not justify more reads into
    /// another app: a target that never matches gets at most 20 a second.
    private static let sleepInterval: Duration = .milliseconds(50)
    /// The owner chose 3 s after ⌘V. It is longer than the longest measured stall of 1.40 s.
    public static let deadline: Duration = .seconds(3)

    private let reader: any FocusedCaretReader
    private let makeTimer: @Sendable () -> WaitTimer

    @preconcurrency  // the closure is Sendable; Swift 5 callers pass a non-Sendable one
    public init(
        reader: any FocusedCaretReader,
        makeTimer: @escaping @Sendable () -> WaitTimer = WaitTimer.live
    ) {
        self.reader = reader
        self.makeTimer = makeTimer
    }

    /// Reads the baseline of the frontmost app, before the paste can move the caret.
    /// With none, the wait sleeps to the deadline and reads nothing.
    public func observe(inserting text: String) async -> Wait {
        let reader = reader
        let makeTimer = makeTimer
        guard let baseline = await reader.baseline() else {
            return {
                await makeTimer().sleep(Self.deadline)
                return .noBaseline
            }
        }
        let insertedLength = text.utf16.count
        return {
            let timer = makeTimer()
            // The last sleep stops at the deadline, and a read still in flight then finishes,
            // so the restore comes at most one read after the deadline.
            while true {
                if let current = await reader.poll(of: baseline),
                   current.followsInsertion(of: insertedLength, since: baseline) { return .landed }
                let remaining = Self.deadline - timer.elapsed()
                if remaining <= .zero { return .deadline }
                await timer.sleep(min(Self.sleepInterval, remaining))
            }
        }
    }
}
