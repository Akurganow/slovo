import AppKit
import ApplicationServices

/// Real `FocusedCaretReader`: an app's focused element and its selected text range,
/// read through the public Accessibility API, plus the application's role when the
/// baseline gets no reading. It reads those three attributes only, never the
/// text, and sets nothing in the other app but its own messaging timeout, a value
/// kept in this process.
///
/// The app's application element is asked, because the system-wide element does not
/// answer for the focused element (a run on macOS 27.0: `kAXErrorCannotComplete`).
/// Every call is synchronous messaging that an unresponsive app holds up to the
/// timeout (`AXUIElement.h`, macOS 27.0 SDK, `kAXErrorCannotComplete`), so all calls
/// run on one serial queue of this reader, never on the main actor or the
/// cooperative pool.
///
/// Build-only: compiles in CI, behavior validated by the manual runbook.
public final class AXFocusedCaretReader: FocusedCaretReader, Sendable {
    /// Wraps an `AXUIElement`, which compares with `CFEqual` and hashes with `CFHash`.
    /// Passing an immutable CF object between threads is safe (Apple documentation,
    /// Threading Programming Guide, "Thread Safety Summary", updated 2014-07-15), which
    /// the compiler cannot see.
    private struct Element: Hashable, @unchecked Sendable {
        let axElement: AXUIElement
    }

    /// The timeout the busy-target probe used. It bounds one message, so a read of the
    /// application and its focused element, and the baseline with it, takes at most 100 ms.
    /// Set on one element, it applies to that element only, in this process
    /// (`AXUIElement.h`, macOS 27.0 SDK, `AXUIElementSetMessagingTimeout`).
    private static let messagingTimeout: Float = 0.05

    private let queue = DispatchQueue(label: "com.slovo.accessibility-caret-reader")

    public init() {}

    public func baseline() async -> CaretReading? {
        await withCheckedContinuation { continuation in
            queue.async {
                guard let processID = NSWorkspace.shared.frontmostApplication?.processIdentifier else {
                    continuation.resume(returning: nil)
                    return
                }
                let application = Self.applicationElement(processID)
                let reading = Self.readFocused(of: application, processID: processID)
                // ⌘V does not wait for the role read below.
                continuation.resume(returning: reading)
                if reading == nil { Self.readRole(of: application) }
            }
        }
    }

    public func poll(of reading: CaretReading) async -> CaretReading? {
        await withCheckedContinuation { continuation in
            queue.async {
                let application = Self.applicationElement(reading.processID)
                continuation.resume(returning: Self.readFocused(of: application, processID: reading.processID))
            }
        }
    }

    private static func applicationElement(_ processID: Int32) -> AXUIElement {
        let application = AXUIElementCreateApplication(processID)
        AXUIElementSetMessagingTimeout(application, messagingTimeout)
        return application
    }

    /// A Chromium or Electron app exposes its field only after something reads its role;
    /// the app then switches its own basic accessibility mode on (a run of Chrome
    /// 159.0.8154.110 on macOS 27.0). The answer is not used.
    private static func readRole(of application: AXUIElement) {
        var role: CFTypeRef?
        _ = AXUIElementCopyAttributeValue(application, kAXRoleAttribute as CFString, &role)
    }

    private static func readFocused(of application: AXUIElement, processID: Int32) -> CaretReading? {
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID()
        else { return nil }
        let element = unsafeDowncast(focused, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, messagingTimeout)

        var selection: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &selection) == .success,
              let selection, CFGetTypeID(selection) == AXValueGetTypeID()
        else { return nil }
        var range = CFRange()
        guard AXValueGetValue(unsafeDowncast(selection, to: AXValue.self), .cfRange, &range) else { return nil }
        return CaretReading(
            element: ElementIdentity(Element(axElement: element)),
            processID: processID,
            location: range.location,
            length: range.length
        )
    }
}
