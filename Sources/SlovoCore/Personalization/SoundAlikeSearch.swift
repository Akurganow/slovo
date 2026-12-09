import Foundation

/// Transcript words that sound like a listed term.
struct SoundAlike: Equatable {
    /// The term as handed in.
    let term: String
    /// In the raw transcript: the first word's start to the last word's end.
    let range: Range<String.Index>
}

/// Finds the transcript words that sound like a vocabulary term: the recognizer's spelling of a
/// term as one other word, as several, or in another script. Words are compared by their Double
/// Metaphone codes over a Latin transliteration, so the same pass reads every script. A pure
/// function of the transcript and the terms.
enum SoundAlikeSearch {
    /// Ordered by place in the transcript, then by the order of `terms`.
    static func candidates(inRaw raw: String, terms: [String]) -> [SoundAlike] {
        var transcript = Transcript(raw)
        let listed = Set(terms.map(TermSearch.fold))
        let found = terms.enumerated().flatMap { index, term in
            transcript.windows(of: term, listed: listed).map { Candidate(termIndex: index, term: term, window: $0, in: transcript) }
        }
        return applyScriptRule(to: found)
            .sorted { ($0.range.lowerBound, $0.termIndex) < ($1.range.lowerBound, $1.termIndex) }
            .map { SoundAlike(term: $0.term, range: $0.range) }
    }

    /// A window is a run of consecutive tokens, by place of its first token and count.
    private struct Window: Hashable {
        let start: Int
        let size: Int

        var tokens: Range<Int> {
            start..<(start + size)
        }
    }

    /// A word of the transcript: a whitespace piece without the punctuation at its edges.
    private struct Token {
        let range: Range<String.Index>
        /// The Latin transliteration of the folded word, computed once for every term and window.
        let key: String
        /// In the folded transcript, in Unicode scalars. Scalars, since a character count shifts
        /// when a mark joins the character before it.
        let offsets: Range<Int>
    }

    /// The tokens of a raw transcript, its folded text, and the codes of the windows computed so far.
    private struct Transcript {
        let raw: String
        let tokens: [Token]
        /// `TermSearch.fold(raw)`, which `Token.offsets` index.
        let folded: [Unicode.Scalar]
        private var codeCache: [Window: Set<String>] = [:]

        init(_ raw: String) {
            var tokens: [Token] = []
            var folded: [Unicode.Scalar] = []
            for piece in raw.split(whereSeparator: \.isWhitespace) {
                if !folded.isEmpty {
                    folded.append(" ")
                }
                let pieceStart = folded.count
                folded += TermSearch.fold(String(piece)).unicodeScalars
                guard let first = piece.firstIndex(where: TermSearch.isAlphanumeric),
                      let last = piece.lastIndex(where: TermSearch.isAlphanumeric)
                else {
                    continue
                }
                let end = piece.index(after: last)
                let word = TermSearch.fold(String(piece[first..<end]))
                let start = pieceStart + TermSearch.fold(String(piece[..<first])).unicodeScalars.count
                tokens.append(Token(
                    range: first..<end,
                    key: TermSearch.latinFold(word),
                    offsets: start..<(start + word.unicodeScalars.count)
                ))
            }
            self.raw = raw
            self.tokens = tokens
            self.folded = folded
        }

        /// The windows of `term` that sound like it and are not the term itself, one per place.
        mutating func windows(of term: String, listed: Set<String>) -> [Window] {
            let matched = matchingWindows(of: term)
            guard !matched.isEmpty else {
                return []
            }
            let places = occurrences(of: Array(TermSearch.fold(term).unicodeScalars))
            var kept: [Window] = []
            // `matched` ascends by size, then start: fewer tokens first, then the earlier start.
            for window in matched where !isTerm(window, places: places, listed: listed)
                && !kept.contains(where: { $0.tokens.overlaps(window.tokens) }) {
                kept.append(window)
            }
            return kept
        }

        /// Every run of one fewer to one more tokens than the term has words, whose codes share a
        /// code with the term's. The codes are tested before any string is compared, so the
        /// comparisons run only on the few windows that match.
        private mutating func matchingWindows(of term: String) -> [Window] {
            let termCodes = DoubleMetaphone.codes(of: SoundAlikeSearch.key(of: term))
            guard !termCodes.isEmpty else {
                return []
            }
            let words = term.split(whereSeparator: \.isWhitespace).count
            var matched: [Window] = []
            for size in max(1, words - 1)...(words + 1) where size <= tokens.count {
                for start in 0...(tokens.count - size) {
                    let window = Window(start: start, size: size)
                    if !codes(of: window).isDisjoint(with: termCodes) {
                        matched.append(window)
                    }
                }
            }
            return matched
        }

        func span(of window: Window) -> Range<Int> {
            tokens[window.start].offsets.lowerBound..<tokens[window.start + window.size - 1].offsets.upperBound
        }

        func rawRange(of window: Window) -> Range<String.Index> {
            tokens[window.start].range.lowerBound..<tokens[window.start + window.size - 1].range.upperBound
        }

        private mutating func codes(of window: Window) -> Set<String> {
            if let cached = codeCache[window] {
                return cached
            }
            let codes = DoubleMetaphone.codes(of: SoundAlikeSearch.squashed(tokens[window.tokens].map(\.key).joined()))
            codeCache[window] = codes
            return codes
        }

        /// A place of a term is every occurrence of its folded text in the folded transcript,
        /// word-bounded or not, overlapping ones included.
        private func occurrences(of term: [Unicode.Scalar]) -> [Range<Int>] {
            guard !term.isEmpty, term.count <= folded.count else {
                return []
            }
            return (0...(folded.count - term.count)).compactMap { start in
                let place = start..<(start + term.count)
                return folded[place].elementsEqual(term) ? place : nil
            }
        }

        /// The window holds the term written right, lies inside one place of it (`Open` of a
        /// written `Open AI`), or is another listed term.
        private func isTerm(_ window: Window, places: [Range<Int>], listed: Set<String>) -> Bool {
            let bounds = span(of: window)
            return places.contains { bounds.encloses($0) || $0.encloses(bounds) }
                || listed.contains(String(String.UnicodeScalarView(folded[bounds])))
        }
    }

    /// One window kept for one term, with the scripts the script rule compares.
    private struct Candidate {
        let termIndex: Int
        let term: String
        let range: Range<String.Index>
        let termScripts: Set<String>
        let windowScripts: Set<String>

        init(termIndex: Int, term: String, window: Window, in transcript: Transcript) {
            self.termIndex = termIndex
            self.term = term
            range = transcript.rawRange(of: window)
            termScripts = SoundAlikeSearch.scripts(of: term)
            windowScripts = SoundAlikeSearch.scripts(of: String(transcript.raw[range]))
        }
    }

    /// A key reads the same for `git hub`, `git-hub` and `github`.
    private static func squashed(_ text: String) -> String {
        text.filter { $0 != " " && $0 != "-" }
    }

    private static func key(of term: String) -> String {
        squashed(TermSearch.latinFold(TermSearch.fold(term)))
    }

    private static let lettersAndMarks: Set<Unicode.GeneralCategory> = [
        .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
        .nonspacingMark, .spacingMark, .enclosingMark,
    ]

    /// The scripts of a text's letters: the first word of each letter's Unicode name (`LATIN`,
    /// `CYRILLIC`). Accents and the modifier apostrophe belong to no script of their own.
    private static func scripts(of text: String) -> Set<String> {
        var result: Set<String> = []
        for scalar in text.precomposedStringWithCanonicalMapping.unicodeScalars
        where lettersAndMarks.contains(scalar.properties.generalCategory) {
            guard let name = scalar.properties.name,
                  !name.hasPrefix("COMBINING"), !name.hasPrefix("MODIFIER LETTER APOSTROPHE"),
                  let script = name.split(separator: " ").first
            else {
                continue
            }
            result.insert(String(script))
        }
        return result
    }

    /// A term is in a window's script when it has letters and all of them are in that script.
    private static func isIn(_ termScripts: Set<String>, _ windowScripts: Set<String>) -> Bool {
        !termScripts.isEmpty && termScripts.isSubset(of: windowScripts)
    }

    /// Drops what the script of a word rules out. A Latin-only window is no spelling of a term
    /// with other letters (`git` dictated with `гит` listed stays `git`). A window that does not
    /// read as its own term yields to an overlapping candidate of another term that it does read as.
    private static func applyScriptRule(to candidates: [Candidate]) -> [Candidate] {
        let passed = candidates.filter { !($0.windowScripts == ["LATIN"] && !$0.termScripts.isSubset(of: ["LATIN"])) }
        return passed.filter { candidate in
            isIn(candidate.termScripts, candidate.windowScripts)
                || !passed.contains { other in
                    other.termIndex != candidate.termIndex && other.range.overlaps(candidate.range)
                        && isIn(other.termScripts, candidate.windowScripts)
                }
        }
    }
}

private extension Range where Bound == Int {
    func encloses(_ other: Range<Int>) -> Bool {
        lowerBound <= other.lowerBound && other.upperBound <= upperBound
    }
}
