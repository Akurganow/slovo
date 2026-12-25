import Testing

import SlovoCore

@Suite("StatusMessage classification")
struct StatusMessageTests {
    private static let outputNotices: [StatusMessage] = [.outputMuteFailed, .outputRestoreFailed]

    private static let otherNotices: [StatusMessage] = [
        .cleanupUnavailableInsertedAsSpoken,
        .accessibilityDenied,
        .transcriptionFailed,
        .secureFieldActive,
        .injectionFailed,
        .microphoneUnavailable,
    ]

    /// A failed mute or restore keeps its row and gives the glyph back after its
    /// flash, since the dictation goes on.
    /// Stated sensitivity: `holdsGlyph` true for either output notice (the glyph
    /// would stay red for the rest of the hold), or either one not persistent → RED.
    @Test(arguments: outputNotices)
    func outputNoticesKeepTheirRowAndGiveTheGlyphBack(status: StatusMessage) {
        #expect(status.isPersistentNotice)
        #expect(!status.holdsGlyph)
    }

    /// Every other notice that writes the status line also holds the glyph.
    /// Stated sensitivity: `holdsGlyph` false for any of them → RED.
    @Test(arguments: otherNotices)
    func otherNoticesWithALineHoldTheGlyph(status: StatusMessage) {
        #expect(status.holdsGlyph)
    }
}
