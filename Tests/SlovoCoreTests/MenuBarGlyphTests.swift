import Testing

@testable import SlovoCore

// Menu-bar glyph mapping only. Real NSStatusItem/NSImage rendering and font
// fallback are out of scope here; this slice locks the state/mode/status → glyph
// mapping.
@Suite("MenuBarGlyph logic")
struct MenuBarGlyphTests {
    /// The recording state maps to Cherv Ⱍ (U+2C1D, the Glagolitic "чистота"/clean
    /// sense — cleanup will run), which REPLACES the old catch-all Zemlja Ⰸ now that
    /// recording is a mode family; NOT the inherited Heru U+2C18 typo.
    /// Stated sensitivity: revert the recording state to Zemlja U+2C08 (or any other
    /// codepoint) → RED.
    @Test
    func glyphMappingUsesDistinctGlyphsForLiveStates() {
        #expect(MenuBarGlyph.forState(.recording) == "\u{2C1D}")
        #expect(MenuBarGlyph.forState(.idle) == "\u{2C14}")
        #expect(MenuBarGlyph.forState(.processing) == "\u{2C04}")
    }

    /// The update-ready Nash Ⱀ (U+2C10) replaces the Slovo Ⱄ idle glyph while an
    /// update awaits the user's Restart or Install… — and only there; it must be
    /// distinct from every other glyph in the family.
    /// Stated sensitivity: wrong codepoint (e.g. reuse Ⱄ or Onu), or the wrong
    /// glyph for any one state → RED.
    @Test
    func idleGlyphProjectsUpdateReadiness() {
        for indication in [UpdateIndication.ready(version: "1.2.3"), .needsInstaller(version: "1.2.3")] {
            #expect(MenuBarGlyph.idleGlyph(for: indication) == "\u{2C10}", "\(indication)")
        }
        for indication in [UpdateIndication.idle, .checking, .downloading(version: "1.2.3"), .checkFailed] {
            #expect(MenuBarGlyph.idleGlyph(for: indication) == "\u{2C14}", "\(indication)")
        }

        let family: Set<Character> = [
            MenuBarGlyph.forState(.idle),
            MenuBarGlyph.forState(.processing),
            MenuBarGlyph.forRecording(mode: .clean),
            MenuBarGlyph.forRecording(mode: .raw),
            MenuBarGlyph.forRecording(mode: .translate),
            MenuBarGlyph.failureGlyph,
            "\u{2C06}", // Zhivete, the model-loading glyph
        ]
        #expect(!family.contains(MenuBarGlyph.updateReadyGlyph), "Nash must be a distinct letter in the glyph family")
    }

    /// The recording glyph is a fully semantic three-letter family varying on one
    /// dimension (the letter): Cherv Ⱍ (U+2C1D) clean, Glagoli Ⰳ (U+2C03) raw,
    /// Pokoji Ⱂ (U+2C12) translate — all distinct — and the default recording state
    /// maps to the clean glyph (one source of truth).
    /// Stated sensitivity: revert clean to Zemlja U+2C08, map raw to the clean glyph
    /// (collapsing the family to two letters), or move translate off Pokoji → RED.
    @Test
    func recordingGlyphFamilyMapsEachModeToItsLetter() {
        #expect(MenuBarGlyph.forRecording(mode: .clean) == "\u{2C1D}")
        #expect(MenuBarGlyph.forRecording(mode: .raw) == "\u{2C03}")
        #expect(MenuBarGlyph.forRecording(mode: .translate) == "\u{2C12}")

        let glyphs: Set<Character> = [
            MenuBarGlyph.forRecording(mode: .clean),
            MenuBarGlyph.forRecording(mode: .raw),
            MenuBarGlyph.forRecording(mode: .translate),
        ]
        #expect(glyphs.count == 3, "each recording mode must have its own distinct letter")
        #expect(MenuBarGlyph.forState(.recording) == MenuBarGlyph.forRecording(mode: .clean))
    }

    /// The recording-glyph mode is DERIVED from the latched dictation mode and
    /// cleanup availability — raw is the availability axis, not a `DictationMode`.
    /// Raw wins whenever cleanup is off (even with Control latched: a translate hold
    /// cannot run without cleanup); with cleanup on, translate marks a translate
    /// latch and clean marks a plain hold.
    /// Stated sensitivity: yield `.translate` for a translate hold while cleanup is
    /// off (must be `.raw`), yield anything but `.raw` when cleanup is off, or swap
    /// the on-mode results → RED.
    @Test
    func recordingGlyphModeDerivesFromModeAndAvailability() {
        #expect(MenuBarGlyph.recordingGlyphMode(mode: .plain, isCleanupOn: true) == .clean)
        #expect(MenuBarGlyph.recordingGlyphMode(mode: .translate, isCleanupOn: true) == .translate)
        #expect(MenuBarGlyph.recordingGlyphMode(mode: .plain, isCleanupOn: false) == .raw)
        #expect(MenuBarGlyph.recordingGlyphMode(mode: .translate, isCleanupOn: false) == .raw)
    }

    /// The glyph a live dictation gets back: the recording letter of its mode with
    /// the live cleanup setting (raw wins over translate), and the processing
    /// glyph Ⰴ (U+2C04) after key-up whatever the cleanup setting.
    /// Stated sensitivity: return a recording glyph for `.processing`, ignore
    /// `isCleanupOn`, or let translate win over raw → RED.
    @Test(arguments: [
        (HoldPhase.recording(.plain), true, Character("\u{2C1D}")),
        (HoldPhase.recording(.plain), false, Character("\u{2C03}")),
        (HoldPhase.recording(.translate), true, Character("\u{2C12}")),
        (HoldPhase.recording(.translate), false, Character("\u{2C03}")),
        (HoldPhase.processing, true, Character("\u{2C04}")),
        (HoldPhase.processing, false, Character("\u{2C04}")),
    ])
    func holdGlyphFollowsPhaseAndLiveCleanup(phase: HoldPhase, isCleanupOn: Bool, expected: Character) {
        #expect(MenuBarGlyph.forHold(phase, isCleanupOn: isCleanupOn) == expected)
    }

    /// Stated sensitivity: reuse the processing glyph for cleanup degradation or
    /// forget the error tint -> the status bar cannot tell "inserted as spoken"
    /// from normal processing.
    @Test
    func cleanupUnavailableUsesSadToFailGlyphAndErrorTint() {
        #expect(MenuBarGlyph.forStatus(.cleanupUnavailableInsertedAsSpoken) == "\u{2C11}")
        #expect(MenuBarGlyph.tint(forStatus: .cleanupUnavailableInsertedAsSpoken) == .error)
    }

    /// The empty-result (no speech) surface reuses the red failure glyph Ⱁ (U+2C11)
    /// with the error tint — the spec's "brief red failure glyph" for a silent hold.
    /// Stated sensitivity: a different codepoint or a `.normal` tint → RED.
    @Test
    func noSpeechDetectedUsesFailureGlyphAndErrorTint() {
        #expect(MenuBarGlyph.forStatus(.noSpeechDetected) == "\u{2C11}")
        #expect(MenuBarGlyph.tint(forStatus: .noSpeechDetected) == .error)
    }

    /// Model-loading must be visible as its own glyph, not silence: Zhivete Ⰶ
    /// with a normal (non-error) tint — loading is a state, not a failure.
    /// Stated sensitivity: a wrong character or an error tint goes RED.
    @Test
    func preparingSpeechModelShowsZhiveteGlyph() {
        #expect(MenuBarGlyph.forStatus(.preparingSpeechModel) == "\u{2C06}")
        #expect(MenuBarGlyph.tint(forStatus: .preparingSpeechModel) == .normal)
    }
}
