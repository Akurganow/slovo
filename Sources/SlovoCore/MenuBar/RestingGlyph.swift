/// Whether dictation is accepted yet, as the app shell sees it.
public enum ModelGate: Equatable, Sendable {
    /// Onboarding, or no composition yet: no gate task exists.
    case notGated
    /// The speech model is still loading, or macOS has not answered the request for
    /// its audio component list. Key presses are refused.
    case loading
    /// The speech model is loaded and that request has returned. Dictation is accepted.
    case open
}

/// A live dictation, as the glyph sees it.
public enum LiveDictation: Equatable, Sendable {
    /// Nothing owns the glyph: it shows what the dictation is doing.
    case hold(HoldPhase)
    /// A notice that ended the dictation owns the glyph until it settles.
    case heldByNotice
}

/// What the menu-bar glyph shows when nothing else is drawing on it.
public enum RestingGlyph: Equatable, Sendable {
    /// A failure flash, or a notice that ended the dictation, owns the glyph, so
    /// nothing is painted.
    case leave
    /// A dictation is live and nothing owns the glyph: paint what it is doing.
    case hold
    /// The pulsing preparing-speech-model glyph.
    case loading
    /// The idle glyph (or the update-ready one, which rides the idle slot).
    case idle

    /// The one decision behind every repaint of the resting glyph. A flash wins
    /// over everything; a live dictation wins over the gate, so a repaint never
    /// lands idle or loading on a live glyph.
    public static func derive(
        isShowingBriefStatus: Bool,
        liveDictation: LiveDictation?,
        gate: ModelGate
    ) -> RestingGlyph {
        if isShowingBriefStatus { return .leave }
        switch liveDictation {
        case .heldByNotice: return .leave
        case .hold: return .hold
        case nil: return gate == .loading ? .loading : .idle
        }
    }
}
