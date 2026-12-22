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

    /// A paste can take longer than a notice's flash. Once the dictation settles then,
    /// "Inserted as Spoken" gives way to the hold hint, and a persistent notice stays
    /// for the user to read. A brief notice after it does not take its place, and
    /// another persistent one does.
    /// Stated sensitivity: settling leaves the line alone because a notice was shown
    /// earlier in the dictation, or wipes a persistent notice; "Inserted as Spoken"
    /// replaces "Could Not Restore Sound"; or a later failure does not show → RED.
    @Test(arguments: [
        ([StatusMessage.cleanupUnavailableInsertedAsSpoken], "Hold fn to talk"),
        ([.secureFieldActive], "Secure Field Active"),
        ([.outputRestoreFailed, .cleanupUnavailableInsertedAsSpoken], "Could Not Restore Sound"),
        ([.outputRestoreFailed, .secureFieldActive], "Secure Field Active"),
    ])
    func onlyAPersistentNoticeOutlivesASlowPaste(statuses: [StatusMessage], line: String) {
        let shell = AppShellFixture()
        shell.app.liveDictation = .hold(.processing)
        for status in statuses { shell.app.showStatus(status) }
        shell.app.isShowingBriefStatus = false // the flash ended before the paste did

        shell.app.settleToIdle()

        #expect(shell.store.state.statusLineText == line)
    }

    /// A dictation that settles during the flash keeps "Inserted as Spoken" for the rest
    /// of it. An empty result writes no line, so its row returns to the hint at once.
    /// Stated sensitivity: settling wipes a brief notice that still shows, or leaves
    /// "Processing" behind an empty result → RED.
    @Test(arguments: [
        (StatusMessage.cleanupUnavailableInsertedAsSpoken, "Inserted as Spoken"),
        (.noSpeechDetected, "Hold fn to talk"),
    ])
    func settlingDuringAFlashKeepsOnlyTheLineItWrote(status: StatusMessage, line: String) {
        let shell = AppShellFixture()
        shell.app.liveDictation = .hold(.processing)
        shell.store.update { $0.statusLine = .processing }
        shell.app.showStatus(status)

        shell.app.settleToIdle()

        #expect(shell.store.state.statusLineText == line)
    }

    /// During a hold the recording glyph follows the cleanup switch: Cherv Ⱍ turns into
    /// Glagoli Ⰳ at the moment cleanup is switched off.
    /// Stated sensitivity: a change of cleanup availability repaints nothing → RED,
    /// since the glyph then waits for an unrelated repaint.
    @Test
    func theRecordingGlyphFollowsTheCleanupSwitchDuringAHold() throws {
        let shell = AppShellFixture()
        let item = FakeStatusItem()
        shell.app.statusItem = item
        shell.app.startStoreEffects()
        shell.app.liveDictation = .hold(.recording(.plain))
        shell.app.paintRestingGlyph()
        let clean = try #require(MenuBarGlyph.image(for: "\u{2C1D}")?.tiffRepresentation)
        let raw = try #require(MenuBarGlyph.image(for: "\u{2C03}")?.tiffRepresentation)
        #expect(item.button?.image?.tiffRepresentation == clean)

        shell.store.update { $0.config.cleanupEnabled = false }

        #expect(item.button?.image?.tiffRepresentation == raw)
    }
}
