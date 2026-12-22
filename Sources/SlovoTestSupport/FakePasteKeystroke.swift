import CoreGraphics
import SlovoCore
import Synchronization

/// A `PasteKeystroke` fake that evaluates `keyCode` for each lookup, records the key code
/// of each paste attempt and optionally throws a programmed `InjectionError`.
///
/// When wired to a `FakePasteboard` via `recordingInto:`, each paste also
/// appends a `.paste` op to that pasteboard's ordered timeline (BEFORE throwing,
/// so an attempted-then-failed paste still marks its position). This lets a test
/// pin the paste's position relative to write/restore, not just count attempts.
///
/// The attempts are `Mutex`-guarded so the fake is genuinely race-free.
public final class FakePasteKeystroke: PasteKeystroke {
    public enum Outcome: Sendable {
        case success
        case failure(InjectionError)
    }

    private let attempts = Mutex<[CGKeyCode]>([])
    private let outcome: Outcome
    private let keyCode: @Sendable () -> CGKeyCode
    private let recorder: FakePasteboard?

    @preconcurrency  // the closure is Sendable; Swift 5 callers pass a non-Sendable one
    public init(
        outcome: Outcome,
        keyCode: @autoclosure @escaping @Sendable () -> CGKeyCode = 9,
        recordingInto recorder: FakePasteboard? = nil
    ) {
        self.outcome = outcome
        self.keyCode = keyCode
        self.recorder = recorder
    }

    public var pastedKeyCodes: [CGKeyCode] {
        attempts.withLock { $0 }
    }

    public var pasteAttempts: Int { pastedKeyCodes.count }

    public func currentKeyCode() -> CGKeyCode { keyCode() }

    public func paste(keyCode: CGKeyCode) throws {
        attempts.withLock { $0.append(keyCode) }
        recorder?.recordPaste()
        if case .failure(let error) = outcome {
            throw error
        }
    }
}
