import Foundation

/// Transcript words that sound like a listed term.
struct SoundAlike: Equatable {
    /// The term as handed in.
    let term: String
    /// In the raw transcript: the first word's start to the last word's end.
    let range: Range<String.Index>
}

/// Finds the transcript words that sound like a vocabulary term: the recognizer's spelling of a
/// term as one other word, as several, or in another script. Words are compared over a Latin
/// transliteration, so one pass reads every script the transliteration covers, and by one rule for
/// every term, whatever its letters. A pure function of the transcript and the terms.
enum SoundAlikeSearch {
    /// Ordered by place in the transcript, then by the order of `terms`.
    static func candidates(inRaw raw: String, terms: [Term]) -> [SoundAlike] {
        guard !terms.isEmpty else {
            return []
        }
        var transcript = Transcript(raw)
        let listed = Set(terms.map { TermSearch.fold($0.term) })
        let found = terms.enumerated().flatMap { index, term -> [Candidate] in
            let termScripts = scripts(of: term.term)
            return transcript.windows(of: term, writtenIn: termScripts, listed: listed).map {
                Candidate(termIndex: index, term: term.term, termScripts: termScripts, window: $0, in: transcript)
            }
        }
        return applyScriptRule(to: found)
            .sorted { ($0.range.lowerBound, $0.termIndex) < ($1.range.lowerBound, $1.termIndex) }
            .map { SoundAlike(term: $0.term, range: $0.range) }
    }

    /// A word of the transcript: a whitespace piece without the punctuation at its edges.
    private struct Token {
        let range: Range<String.Index>
        /// The word's sound key, computed once for every term and window.
        let key: String
        /// In the folded transcript, in Unicode scalars. Scalars, since a character count shifts
        /// when a mark joins the character before it.
        let offsets: Range<Int>
    }

    /// What two texts are compared by: the letters of their sound keys, and the keys' Double Metaphone codes.
    private struct Sound {
        let letters: [Unicode.Scalar]
        let codes: Set<String>

        init(key: String) {
            self.init(letters: Array(key.unicodeScalars), codes: DoubleMetaphone.codes(of: key))
        }

        private init(letters: [Unicode.Scalar], codes: Set<String>) {
            self.letters = letters
            self.codes = codes
        }

        /// The same codes, and `j` and `y` as `i` among the letters. For a pronunciation: the transliteration
        /// writes `й` as `j` (run on macOS 27.0.1), and a pronunciation writes the same sound as `ɪ`. Not for a
        /// spelling: `JWT` would then sound like the English "it".
        var joiningGlides: Sound {
            Sound(letters: letters.map { $0 == "j" || $0 == "y" ? "i" : $0 }, codes: codes)
        }

        /// The share of the letters that differ. Nil when that is more than half of them or, when the codes do
        /// not meet, more than one in `lettersPerDifference`.
        func difference(from other: Sound, lettersPerDifference: Int) -> Double? {
            let longer = max(letters.count, other.letters.count)
            let limit = longer / (codes.isDisjoint(with: other.codes) ? lettersPerDifference : 2)
            guard abs(letters.count - other.letters.count) <= limit else {
                return nil
            }
            let distance = distance(to: other)
            return distance <= limit ? Double(distance) / Double(longer) : nil
        }

        /// The Levenshtein distance. No dependency fits: the standard library's `CollectionDifference`
        /// has no replacement, so it counts a changed letter twice, and rapidfuzz-cpp, which the
        /// benchmark links, would put a C++ library into the app for this one loop.
        private func distance(to other: Sound) -> Int {
            var row = Array(0...other.letters.count)
            for (index, letter) in letters.enumerated() {
                var diagonal = row[0]
                row[0] = index + 1
                for (column, otherLetter) in other.letters.enumerated() {
                    let replaced = diagonal + (letter == otherLetter ? 0 : 1)
                    diagonal = row[column + 1]
                    row[column + 1] = min(replaced, diagonal + 1, row[column] + 1)
                }
            }
            return row[other.letters.count]
        }
    }

    /// The tokens of a raw transcript, its folded text, and the sounds of the windows computed so far.
    /// A window is a run of consecutive tokens, written as a range of token indices.
    private struct Transcript {
        let raw: String
        let tokens: [Token]
        /// The folded pieces joined by single spaces, which the token offsets and the written occurrences index.
        let folded: [Unicode.Scalar]
        /// The sounds of all windows of one size, in the order of their starts.
        private var soundCache: [SoundKind: [Sound]] = [:]

        private struct SoundKind: Hashable {
            let size: Int
            let joinsGlides: Bool
        }

        init(_ raw: String) {
            var tokens: [Token] = []
            var folded: [Unicode.Scalar] = []
            for piece in raw.split(whereSeparator: \.isWhitespace) {
                if !folded.isEmpty {
                    folded.append(" ")
                }
                guard let first = piece.firstIndex(where: TermSearch.isAlphanumeric),
                      let last = piece.lastIndex(where: TermSearch.isAlphanumeric)
                else {
                    folded += TermSearch.fold(String(piece)).unicodeScalars
                    continue
                }
                let end = piece.index(after: last)
                let word = String(piece[first..<end])
                folded += TermSearch.fold(String(piece[..<first])).unicodeScalars
                let start = folded.count
                folded += TermSearch.fold(word).unicodeScalars
                tokens.append(Token(range: first..<end, key: SoundAlikeSearch.soundKey(of: word), offsets: start..<folded.count))
                folded += TermSearch.fold(String(piece[end...])).unicodeScalars
            }
            self.raw = raw
            self.tokens = tokens
            self.folded = folded
        }

        /// The windows of `term` that sound like it and are not the term itself, one per place.
        mutating func windows(of term: Term, writtenIn termScripts: Set<String>, listed: Set<String>) -> [Range<Int>] {
            var matched = matchingWindows(of: term.term, lettersPerDifference: 5)
            if let pronunciation = term.pronunciation {
                // Not in the term's own script: there the pronunciation adds mostly ordinary words to
                // what the spelling finds.
                matched += matchingWindows(of: IPATransliteration.latin(of: pronunciation), lettersPerDifference: 4, joinsGlides: true)
                    .filter { SoundAlikeSearch.scripts(of: String(raw[rawRange(of: $0.window)])) != termScripts }
            }
            guard !matched.isEmpty else {
                return []
            }
            let written = writtenOccurrences(of: Array(TermSearch.fold(term.term).unicodeScalars))
            var kept: [Range<Int>] = []
            // The closest first, so a run that holds the whole term wins over a piece of it.
            let ordered = matched.sorted {
                ($0.difference, $0.window.count, $0.window.lowerBound) < ($1.difference, $1.window.count, $1.window.lowerBound)
            }
            for window in ordered.map(\.window)
            where !isTerm(window, written: written, listed: listed) && !kept.contains(where: { $0.overlaps(window) }) {
                kept.append(window)
            }
            return kept
        }

        /// Every run of one fewer to one more tokens than `text` has words that sounds like `text`, with the
        /// share of its letters that differ.
        private mutating func matchingWindows(
            of text: String, lettersPerDifference: Int, joinsGlides: Bool = false
        ) -> [(window: Range<Int>, difference: Double)] {
            let written = Sound(key: SoundAlikeSearch.soundKey(of: text))
            let sound = joinsGlides ? written.joiningGlides : written
            guard !sound.letters.isEmpty else {
                return []
            }
            let words = text.split(whereSeparator: \.isWhitespace).count
            var matched: [(window: Range<Int>, difference: Double)] = []
            for size in max(1, words - 1)...(words + 1) where size <= tokens.count {
                for (start, heard) in sounds(ofSize: size, joinsGlides: joinsGlides).enumerated() {
                    if let difference = sound.difference(from: heard, lettersPerDifference: lettersPerDifference) {
                        matched.append((start..<(start + size), difference))
                    }
                }
            }
            return matched
        }

        func span(of window: Range<Int>) -> Range<Int> {
            tokens[window.lowerBound].offsets.lowerBound..<tokens[window.upperBound - 1].offsets.upperBound
        }

        func rawRange(of window: Range<Int>) -> Range<String.Index> {
            tokens[window.lowerBound].range.lowerBound..<tokens[window.upperBound - 1].range.upperBound
        }

        private mutating func sounds(ofSize size: Int, joinsGlides: Bool) -> [Sound] {
            let kind = SoundKind(size: size, joinsGlides: joinsGlides)
            if let cached = soundCache[kind] {
                return cached
            }
            let sounds = if joinsGlides {
                sounds(ofSize: size, joinsGlides: false).map(\.joiningGlides)
            } else {
                (0...(tokens.count - size)).map { start in
                    Sound(key: tokens[start..<(start + size)].map(\.key).joined())
                }
            }
            soundCache[kind] = sounds
            return sounds
        }

        /// Every occurrence of the term's folded text in the folded transcript, word-bounded or
        /// not, overlapping ones included.
        private func writtenOccurrences(of term: [Unicode.Scalar]) -> [Range<Int>] {
            guard !term.isEmpty, term.count <= folded.count else {
                return []
            }
            return (0...(folded.count - term.count)).compactMap { start in
                let occurrence = start..<(start + term.count)
                return folded[occurrence].elementsEqual(term) ? occurrence : nil
            }
        }

        /// The window holds the term written right, lies inside one written occurrence of it
        /// (`Open` of a written `Open AI`), or is another listed term.
        private func isTerm(_ window: Range<Int>, written: [Range<Int>], listed: Set<String>) -> Bool {
            let bounds = span(of: window)
            return written.contains { bounds.encloses($0) || $0.encloses(bounds) }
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

        init(termIndex: Int, term: String, termScripts: Set<String>, window: Range<Int>, in transcript: Transcript) {
            self.termIndex = termIndex
            self.term = term
            self.termScripts = termScripts
            range = transcript.rawRange(of: window)
            windowScripts = SoundAlikeSearch.scripts(of: String(transcript.raw[range]))
        }
    }

    /// The text a word is compared by: folded, transliterated to Latin, without spaces and
    /// hyphens, so `git hub`, `git-hub` and `github` read alike. Modifier letters, apostrophes and full
    /// stops go too, since they stand for no sound: the transliteration writes the soft sign as the modifier
    /// letter `ʹ` (run on macOS 27.0.1).
    private static func soundKey(of text: String) -> String {
        var key = TermSearch.latinFold(TermSearch.fold(text))
        key.unicodeScalars.removeAll { scalar in
            [" ", "-", "'", "\u{2019}", "."].contains(scalar) || scalar.properties.generalCategory == .modifierLetter
        }
        return key
    }

    private static let letterCategories: Set<Unicode.GeneralCategory> = [
        .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
    ]

    /// The scripts of a text's letters: the first word of each letter's Unicode name (`LATIN`,
    /// `CYRILLIC`), read from the name because `Unicode.Scalar.Properties` has no script member
    /// in Swift 6.4.2 (compile check). Marks are no letters, and a modifier letter belongs to no
    /// script of its own, so both yield none.
    private static func scripts(of text: String) -> Set<String> {
        var result: Set<String> = []
        for scalar in text.precomposedStringWithCanonicalMapping.unicodeScalars
        where letterCategories.contains(scalar.properties.generalCategory) {
            guard let script = scalar.properties.name?.split(separator: " ").first, script != "MODIFIER" else {
                continue
            }
            result.insert(String(script))
        }
        return result
    }

    /// A term is written in a window's script when it has letters and all of them are in that script.
    private static func isWritten(_ termScripts: Set<String>, in windowScripts: Set<String>) -> Bool {
        !termScripts.isEmpty && termScripts.isSubset(of: windowScripts)
    }

    /// Drops what the script of a word rules out. A Latin-only window is no spelling of a term
    /// with other letters (`git` dictated with `гит` listed stays `git`). A window that does not
    /// read as its own term yields to an overlapping candidate of another term that it does read as.
    private static func applyScriptRule(to candidates: [Candidate]) -> [Candidate] {
        let passed = candidates.filter { $0.windowScripts != ["LATIN"] || $0.termScripts.isSubset(of: ["LATIN"]) }
        return passed.filter { candidate in
            isWritten(candidate.termScripts, in: candidate.windowScripts)
                || !passed.contains { other in
                    other.termIndex != candidate.termIndex && other.range.overlaps(candidate.range)
                        && isWritten(other.termScripts, in: candidate.windowScripts)
                }
        }
    }
}

private extension Range where Bound == Int {
    func encloses(_ other: Range<Int>) -> Bool {
        lowerBound <= other.lowerBound && other.upperBound <= upperBound
    }
}
