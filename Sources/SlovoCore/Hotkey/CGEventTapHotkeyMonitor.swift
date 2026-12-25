import CoreGraphics
import Foundation
import os
import Synchronization

/// The push-to-talk key's `CGEventTap`. Observes `flagsChanged` (trigger edges)
/// and `keyDown` (combo interrupts), reduces each event to a `HotkeyInputEvent`,
/// and lets the tap-free `HotkeyDecisionCore` decide the action — emitting
/// `.down`/`.up`/`.cancel` and suppressing or passing the event through. If macOS
/// disables the tap, a held trigger is released via a synthesized `.up`, the disable
/// is logged, and `onDisable` reports it. The tap then stays disabled and holds no
/// events until `enableIfDisabled()`: only the app knows whether Slovo may still run
/// it (`docs/references/macos-fn-hotkey.md`, "slovo gotchas").
///
/// The tap is active, so every key event in the session waits for its callback.
/// The tap therefore runs on a thread of its own: a busy main thread never holds
/// up typing in other apps. Every field the two threads share sits behind one
/// lock, and the compiler refuses any other: the class is `Sendable`, so it can
/// hold no unguarded mutable state.
///
/// The live tap is exercised by the manual hotkey checks of `docs/development.md`, not
/// in CI; the decision logic is unit-tested through `HotkeyDecisionCore`.
public final class CGEventTapHotkeyMonitor: Sendable {
    public struct HotkeyTapError: Error {
        public let reason: String
    }

    /// An installed tap and the run loop of the thread that serves it. Unchecked
    /// because Core Foundation does not mark these types `Sendable`, yet "the
    /// functions in Core Foundation are generally thread-safe and can be called from
    /// any thread" (archived guide, Threading Programming Guide, "Run Loop
    /// Management", updated 2014-07-15). Only `stop()` and `enableIfDisabled()` use
    /// them off the tap thread.
    private struct InstalledTap: @unchecked Sendable {
        let port: CFMachPort
        let runLoop: CFRunLoop
        /// Signalled once the thread has left its run loop, so no callback follows.
        let ended = DispatchSemaphore(value: 0)
    }

    private struct State {
        var decisionCore: HotkeyDecisionCore
        var onTrigger: (@Sendable (HotkeyPhase) -> Void)?
        var onDisable: (@Sendable () -> Void)?
        var tap: InstalledTap?
    }

    private static let diagnosticLog = Logger(subsystem: "com.slovo.app", category: "hotkey")

    private let state: Mutex<State>

    public init(configuration: HotkeyConfiguration) {
        state = Mutex(State(decisionCore: HotkeyDecisionCore(configuration: configuration)))
    }

    /// Invoked for each hotkey edge, in the order the keys moved; `.down` ⇒ Start,
    /// `.up` ⇒ Stop. It runs on the tap thread, except for the release `stop()` sends
    /// on its caller's thread.
    public var onTrigger: (@Sendable (HotkeyPhase) -> Void)? {
        get { state.withLock { $0.onTrigger } }
        set { state.withLock { $0.onTrigger = newValue } }
    }

    /// Invoked on the tap thread each time macOS disables the tap, after an open hold
    /// was released.
    public var onDisable: (@Sendable () -> Void)? {
        get { state.withLock { $0.onDisable } }
        set { state.withLock { $0.onDisable = newValue } }
    }

    /// Applies a live key change in place. The event mask is key-independent, so
    /// only the decision core changes — no tap teardown, no failure window, no
    /// pipeline rebuild. A change made during a hold applies when that hold closes,
    /// so its release still reaches `onTrigger`.
    public func reconfigure(configuration: HotkeyConfiguration) {
        state.withLock { $0.decisionCore.reconfigure(to: configuration) }
    }

    /// Starts the tap thread and returns once it has installed the tap, or throws
    /// when the tap could not be created. The tap thread keeps the monitor alive
    /// until `stop()`, so a started monitor is removed only by calling `stop()`.
    public func start() throws {
        let installed = DispatchSemaphore(value: 0)
        // The thread's closure holds `self` until its run loop exits, and the
        // callback runs only inside that run loop, so the unretained `refcon` can
        // never outlive the monitor.
        let thread = Thread { [self] in
            serveTap(reportingTo: installed)
        }
        thread.name = "com.slovo.app.hotkey-tap"
        thread.qualityOfService = .userInteractive
        thread.start()
        installed.wait()
        guard state.withLock({ $0.tap != nil }) else {
            throw HotkeyTapError(reason: "CGEvent.tapCreate returned nil (Input Monitoring not granted?)")
        }
    }

    /// Enables the installed tap again after macOS disabled it. The caller has checked
    /// that Slovo may still run it.
    public func enableIfDisabled() {
        guard let tap = state.withLock({ $0.tap }), !CGEvent.tapIsEnabled(tap: tap.port) else { return }
        CGEvent.tapEnable(tap: tap.port, enable: true)
        Self.diagnosticLog.notice("key tap enabled again")
    }

    /// Removes the tap, waits for its thread to end and releases a hold still open: its
    /// key-up will never arrive. No edge follows the return. Never call it from
    /// `onTrigger` or `onDisable`, which run on the thread it waits for.
    ///
    /// Invalidating the port invalidates its run-loop source, and `CFRunLoopRun`
    /// returns once every source is gone from the run loop or `CFRunLoopStop` is
    /// called (documentation, the reference pages `CFMachPortInvalidate(_:)` and
    /// `CFRunLoopRun()`; the pages carry no revision). So the thread ends whether or
    /// not it has reached `CFRunLoopRun`.
    public func stop() {
        // The calls run outside the lock, so a callback waiting on it never waits on
        // the window server as well.
        if let tap = state.withLock({ $0.tap.take() }) {
            CGEvent.tapEnable(tap: tap.port, enable: false)
            CFMachPortInvalidate(tap.port)
            CFRunLoopStop(tap.runLoop)
            tap.ended.wait()
            Self.diagnosticLog.notice("key tap removed")
        }
        // Only now: a release sent while a callback still ran could overtake the press
        // that callback was sending, and leave the microphone open.
        let (decision, onTrigger) = state.withLock { ($0.decisionCore.handle(.tapDisabled), $0.onTrigger) }
        if case .resync(let mode?) = decision {
            onTrigger?(.up(mode))
        }
    }

    /// Creates the tap on the thread that serves it. The header documents only that
    /// the callback runs from the run loop the tap's source is added to
    /// (`CGEvent.h`, macOS 27.2 SDK), and nothing of a tap created on one thread and
    /// served on another.
    private func serveTap(reportingTo installed: DispatchSemaphore) {
        // keyDown joins flagsChanged so the tap can observe an interrupting key
        // press and cancel a passthrough-modifier hold.
        let eventMask = CGEventMask(
            (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
        )
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: hotkeyEventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            installed.signal()
            return
        }
        let runLoop: CFRunLoop = CFRunLoopGetCurrent()
        CFRunLoopAddSource(runLoop, CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0), .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        let tap = InstalledTap(port: port, runLoop: runLoop)
        state.withLock { $0.tap = tap }
        installed.signal()
        CFRunLoopRun()
        tap.ended.signal()
    }

    // MARK: - Tap callback

    /// Dispatched to from the top-level C callback via the `refcon` pointer. Internal
    /// so `CGEventTapHotkeyMonitorTests` can open a hold without a tap.
    func process(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let inputEvent: HotkeyInputEvent
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            inputEvent = .tapDisabled
        case .flagsChanged:
            inputEvent = .flagsChanged(
                keyCode: event.getIntegerValueField(.keyboardEventKeycode),
                flags: Self.modifierFlags(from: event.flags)
            )
        case .keyDown:
            // Privacy invariant: a non-trigger key press contributes ONLY the fact
            // that a key went down. Its key code and typed character are never read
            // here, so keystroke content cannot be logged or retained.
            inputEvent = .keyDown
        default:
            return Unmanaged.passUnretained(event)
        }

        // The edge is sent outside the lock, so the receiver never runs under it.
        let (decision, onTrigger, onDisable, isInstalled) = state.withLock { state in
            (state.decisionCore.handle(inputEvent), state.onTrigger, state.onDisable, state.tap != nil)
        }

        switch decision {
        case .start(let suppress, let mode):
            onTrigger?(.down(mode))
            return suppress ? nil : Unmanaged.passUnretained(event)
        case .stop(let suppress, let mode):
            onTrigger?(.up(mode))
            return suppress ? nil : Unmanaged.passUnretained(event)
        case .translateLatched:
            // Live mid-hold latch: report it so the glyph can switch, and pass the
            // translate key through so it keeps working as a normal modifier.
            onTrigger?(.translateLatched)
            return Unmanaged.passUnretained(event)
        case .interruptCancel:
            onTrigger?(.cancel)
            // The real combo (e.g. Right ⌘ + C) must proceed untouched.
            return Unmanaged.passUnretained(event)
        case .resync(let synthesizedStop):
            if let synthesizedStop {
                // The emergency stop keeps the dead hold's mode, so a translate
                // dictation is not silently downgraded on the way out.
                onTrigger?(.up(synthesizedStop))
            }
            // `stop()` takes the tap before it disables it. That disable reaches this
            // callback too (source code, `check_access` in handy-computer/handy-keys at
            // `00e49cc0`) and is not reported.
            if isInstalled {
                // The unified log collects numbers automatically and treats dynamic
                // strings as private (man page `os_log(3)`, revision "June 2, 2016").
                // `Logger` passes a Bool as an `Int32` (source: the `os` module
                // interface, macOS 27.2 SDK), so the flag is a number; the cause is a
                // literal of its own arm.
                let releasedHold = synthesizedStop != nil
                if type == .tapDisabledByTimeout {
                    Self.diagnosticLog.notice("key tap disabled by timeout; open hold released: \(releasedHold)")
                } else {
                    Self.diagnosticLog.notice("key tap disabled by user input; open hold released: \(releasedHold)")
                }
                onDisable?()
            }
            return Unmanaged.passUnretained(event)
        case .passThrough:
            return Unmanaged.passUnretained(event)
        }
    }

    /// Reduces the live `CGEventFlags` to just the five bits the decision reads.
    private static func modifierFlags(from flags: CGEventFlags) -> HotkeyModifierFlags {
        var result: HotkeyModifierFlags = []
        if flags.contains(.maskSecondaryFn) { result.insert(.secondaryFn) }
        if flags.contains(.maskCommand) { result.insert(.command) }
        if flags.contains(.maskAlternate) { result.insert(.option) }
        if flags.contains(.maskControl) { result.insert(.control) }
        if flags.contains(.maskShift) { result.insert(.shift) }
        return result
    }
}

/// Top-level C callback for the event tap. A `CGEventTap` callback cannot capture
/// context, so it recovers the owning monitor from the `refcon` pointer and
/// dispatches into it. Kept top-level (not a closure literal at the `tapCreate`
/// call site) to avoid a Swift 6 region-isolation analysis crash on the closure.
private func hotkeyEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<CGEventTapHotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
    return monitor.process(type: type, event: event)
}
