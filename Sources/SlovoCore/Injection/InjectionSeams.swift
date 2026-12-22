import CoreGraphics
import Foundation

/// A snapshot of one pasteboard item: every readable type, in its order, with its
/// data, so the original clipboard can be put back.
public struct PasteboardSnapshotItem: Equatable, Sendable {
    public let representations: [Representation]

    public struct Representation: Equatable, Sendable {
        public let type: String
        public let data: Data

        public init(type: String, data: Data) {
            self.type = type
            self.data = data
        }
    }

    public init(representations: [Representation]) {
        self.representations = representations
    }
}

/// The text slovo writes to the pasteboard for the paste, plus the marker UTIs
/// that tell clipboard managers not to persist it.
public struct PasteboardWriteItem: Equatable, Sendable {
    public let string: String
    public let markerTypes: [String]

    public init(string: String, markerTypes: [String]) {
        self.string = string
        self.markerTypes = markerTypes
    }
}

/// The pasteboard operations the injector needs, behind a seam so the
/// save→clear→write→restore sequence is testable without `NSPasteboard`.
public protocol Pasteboard: Sendable {
    /// Captures the current contents so they can be restored later.
    func snapshot() -> [PasteboardSnapshotItem]
    func clearContents()
    /// Replaces the pasteboard contents. `changeCount` may move even when it fails.
    /// Returns true only when the string and the item reached the pasteboard.
    func write(_ item: PasteboardWriteItem) -> Bool
    /// The ownership token the injector compares before restoring; see `docs/references/text-injection.md`.
    var changeCount: Int { get }
    /// Restores a previously captured snapshot.
    func restore(_ items: [PasteboardSnapshotItem])
}

/// Reports whether a secure-input field (password, etc.) is focused. Behind a
/// seam so the fail-closed ordering is testable without the process-global
/// `IsSecureEventInputEnabled`.
public protocol SecureInput: Sendable {
    func isSecureInputActive() -> Bool
}

/// Synthesizes the paste keystroke (⌘V). Behind a seam so the
/// accessibility/paste failure mapping is testable without `CGEvent`.
public protocol PasteKeystroke: Sendable {
    /// The key that means ⌘V in the keyboard layout in use now. Async, so the real one
    /// can read the layout on the main actor.
    func currentKeyCode() async -> CGKeyCode
    /// Presses `keyCode` with Command.
    func paste(keyCode: CGKeyCode) throws
}

/// Which element a reading came from: any `Hashable` value the reader can compare.
public struct ElementIdentity: Hashable, @unchecked Sendable {
    // `@unchecked`: `AnyHashable` is not `Sendable`, but the initializer only accepts
    // `Sendable` values, so its payload always is.
    private let base: AnyHashable

    public init(_ value: some Hashable & Sendable) {
        base = AnyHashable(value)
    }
}

/// The focused field's selection, as the Accessibility API reports it: which
/// element of which app, where the selection starts and how many characters it
/// spans (`AXAttributeConstants.h`, macOS 27.0 SDK, `kAXSelectedTextRangeAttribute`).
/// A `CFString` counts characters in 16-bit units (`CFString.h`, `CFStringGetLength`),
/// so the inserted length is counted in UTF-16 units. Nothing else is read, least of
/// all the text.
public struct CaretReading: Sendable {
    let element: ElementIdentity
    let processID: Int32
    let location: Int
    let length: Int

    public init(element: ElementIdentity, processID: Int32, location: Int, length: Int) {
        self.element = element
        self.processID = processID
        self.location = location
        self.length = length
    }

    /// True when, on the same element as `baseline`, the selection is empty and its
    /// caret sits exactly `insertedLength` units after where the baseline's selection
    /// began. A paste that replaced a selection lands there too. No character count is
    /// compared: an empty field with a placeholder reports one character, so a count
    /// missed the first paste, and typing grows a count too. A mismatch is never
    /// widened, it falls back to the pause. The app may report any location, `Int.max`
    /// included. The sum then wraps to a negative number, where no caret sits.
    public func followsInsertion(of insertedLength: Int, since baseline: CaretReading) -> Bool {
        element == baseline.element && length == 0 && location == baseline.location &+ insertedLength
    }
}

/// Reads a focused field's selection behind a seam, so the observer is testable
/// without the Accessibility API. One read, no retry; nil when any step fails.
public protocol FocusedCaretReader: Sendable {
    /// The frontmost app's focused element and its selection.
    func baseline() async -> CaretReading?
    /// The same app's focused element and its selection, now.
    func poll(of reading: CaretReading) async -> CaretReading?
}
