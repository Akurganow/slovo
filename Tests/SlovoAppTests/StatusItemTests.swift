import AppKit
import Testing
@testable import slovo
@testable import SlovoCore

/// The status item's menu and glyph as the state changes under them, driven through
/// the app's own store effects over an `AppDelegate` from `AppShellFixture`.
@MainActor
@Suite("Status item")
struct StatusItemTests {
    /// A setup menu that is being opened turns into the dictation menu once the
    /// permissions are granted: the open writes the menu mode, and AppKit then shows
    /// the menu object it already holds. The mode is written here directly, because an
    /// open that finds the permissions granted also starts the real pipeline.
    /// Stated sensitivity: a build installs a new menu instead of refilling the one
    /// being opened → RED, since that one keeps the setup rows.
    @Test
    func theSetupMenuBeingOpenedShowsTheDictationRowsAfterAGrant() throws {
        let shell = AppShellFixture()
        let item = FakeStatusItem()
        shell.app.statusItem = item
        shell.app.startStoreEffects()
        let dictationTitles = try #require(item.menu).items.map(\.title)
        shell.store.update { $0.menuMode = .onboarding([.requestAccessibility]) }
        let opened = try #require(item.menu)
        #expect(opened.items.first?.title == "Slovo Setup Required")

        shell.store.update { $0.menuMode = .dictation }

        #expect(opened.items.map(\.title) == dictationTitles)
    }
}
