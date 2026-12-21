import Carbon.HIToolbox
import Foundation
import Testing

import SlovoCore

// The key that means ⌘V in a keyboard layout, on the layout data macOS ships, because a
// broken lookup loses every dictation there. Not gated: macOS 27.0.1 installs both layouts,
// enabled or not (a run of `TISCreateInputSourceList`). The test selects neither.
@Suite("Injection — key code of ⌘V by layout")
@MainActor
struct PasteKeyCodeTests {
    /// Stated sensitivity: answer key code 9 without reading the layout → Dvorak RED.
    /// Stated sensitivity: translate without the Command modifier → Dvorak – QWERTY ⌘ RED.
    @Test(arguments: [
        ("com.apple.keylayout.Dvorak", 47),
        ("com.apple.keylayout.DVORAK-QWERTYCMD", 9),
    ])
    func keyCodeFollowsTheLayout(layoutID: String, keyCode: CGKeyCode) throws {
        let filter = [kTISPropertyInputSourceID as String: layoutID] as CFDictionary
        let sources = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]
        let source = try #require(sources?.first)
        let value = try #require(TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData))
        let layout = Unmanaged<CFData>.fromOpaque(value).takeUnretainedValue() as Data

        #expect(CGEventPasteKeystroke.keyCode(inLayout: layout) == keyCode)
    }
}
