import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// Real `PasteKeystroke` that synthesizes ⌘V via `CGEvent` (ref
/// `text-injection.md`).
///
/// Posting synthetic events requires the Accessibility grant, so this preflights
/// `AXIsProcessTrusted()` and surfaces `.accessibilityDenied` rather than letting
/// the OS silently drop the events. Event-creation failure maps to
/// `.pasteFailed`. It POSTS events (no `CGEventTap` callback), so the
/// closure-isolation crash that affects taps does not apply here.
///
/// Posting and reading the current layout are build-only: they compile in CI, behavior
/// validated by the manual runbook.
/// Stateless, so `Sendable` is safe.
public struct CGEventPasteKeystroke: PasteKeystroke, Sendable {
    public init() {}

    /// On the main actor: `TextInputSources.h` (macOS 27.0 SDK) requires the main thread
    /// of a UI application, and `Events.h` calls `LMGetKbdType` not thread safe.
    @preconcurrency // required by the strict SwiftLint rule incompatible_concurrency_annotation
    @MainActor
    public func currentKeyCode() -> CGKeyCode {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let value = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else {
            return Self.keyCode(inLayout: nil)
        }
        return Self.keyCode(inLayout: Unmanaged<CFData>.fromOpaque(value).takeUnretainedValue() as Data)
    }

    /// The key that gives "v" with Command in `layout`, a layout's
    /// `kTISPropertyUnicodeKeyLayoutData`. `kVK_ANSI_V` is tried first, and is the answer
    /// when no key gives "v" or there is no data.
    ///
    /// Hand-rolled because Sauce 2.5.2 maps every key of every enabled layout and observes
    /// layout changes
    /// (https://github.com/Clipy/Sauce/blob/v2.5.2/Sources/Sauce/Internal/KeyboardLayout.swift),
    /// while Slovo needs one key at one moment.
    @preconcurrency // required by the strict SwiftLint rule incompatible_concurrency_annotation
    @MainActor
    public static func keyCode(inLayout layout: Data?) -> CGKeyCode {
        let ansiV = CGKeyCode(kVK_ANSI_V)
        guard let layout else { return ansiV }
        return ([ansiV] + (0..<128)).first { givesV($0, inLayout: layout) } ?? ansiV
    }

    /// Translates with Command held: "Dvorak – QWERTY ⌘" moves its letters only then.
    @MainActor
    private static func givesV(_ keyCode: CGKeyCode, inLayout layout: Data) -> Bool {
        layout.withUnsafeBytes { bytes in
            var deadKeyState: UInt32 = 0
            var length = 0
            var character: UniChar = 0
            let status = UCKeyTranslate(
                bytes.assumingMemoryBound(to: UCKeyboardLayout.self).baseAddress,
                keyCode, UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8), UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeyState, 1, &length, &character
            )
            return status == noErr && character == UniChar(UInt8(ascii: "v"))
        }
    }

    public func paste(keyCode: CGKeyCode) throws {
        // Preflight: without the Accessibility grant, posted events are dropped
        // without error — refuse loudly instead.
        guard AXIsProcessTrusted() else {
            throw InjectionError.accessibilityDenied
        }

        guard let source = CGEventSource(stateID: .combinedSessionState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else {
            throw InjectionError.pasteFailed
        }

        // Both edges carry ⌘ so the receiving app sees a Command-V chord.
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cgSessionEventTap)
        keyUp.post(tap: .cgSessionEventTap)
    }
}
