import CoreGraphics
import Synchronization
import Testing

@testable import SlovoCore

// The monitor without its tap: no test here calls `start()`, so nothing is installed
// in the session and no permission is needed. `HotkeyDecisionCore`'s own suites hold
// what a disabled tap decides; this one holds that `stop()` acts on it.
@Suite("Hotkey monitor teardown")
struct CGEventTapHotkeyMonitorTests {
    /// The tap can go while the key is held, when the permission is switched off during
    /// a dictation. No release will arrive for that hold, so `stop()` sends it, in the
    /// hold's mode, or the microphone stays open.
    /// Stated sensitivity: `stop()` leaves the open hold alone, or releases it as
    /// `.plain` → RED.
    @Test
    func stopDuringATranslateHoldReleasesItInTranslate() throws {
        let phases = Mutex<[HotkeyPhase]>([])
        let monitor = CGEventTapHotkeyMonitor(
            configuration: HotkeyConfiguration(main: .fn, translate: .control, translateIsAdditional: true)
        )
        monitor.onTrigger = { phase in phases.withLock { $0.append(phase) } }
        let press = try #require(CGEvent(source: nil))
        press.type = .flagsChanged
        press.flags = [.maskSecondaryFn, .maskControl]
        press.setIntegerValueField(.keyboardEventKeycode, value: 63)

        _ = monitor.process(type: press.type, event: press)
        monitor.stop()

        #expect(phases.withLock { $0 } == [.down(.translate), .up(.translate)],
                "stop() during an open hold must release it, once and in the hold's mode")
    }
}
