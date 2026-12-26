import Foundation

/// Finds a vocabulary term in text at word boundaries, for the cleanup prompt's collision
/// lines. `SoundAlikeSearch` reuses the folds.
enum TermSearch {
    /// NFC + whitespace runs collapsed to single spaces (which subsumes
    /// trimming), letter case kept.
    static func normalize(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// The key a term is compared by: its case variants share one.
    static func fold(_ text: String) -> String {
        normalize(text).lowercased()
    }

    /// Whether `key` occurs in `text` at word boundaries: the scalars
    /// adjacent to the match are neither letters nor digits. Interior
    /// punctuation ("node.js", "a/b testing") matches literally.
    static func contains(_ key: String, in text: String) -> Bool {
        firstMatch(of: key, in: text) != nil
    }

    /// The first word-boundary occurrence of `key` in `text`, compared literally:
    /// fold both sides for a case-insensitive search, normalize both for a
    /// case-sensitive one.
    static func firstMatch(of key: String, in text: String) -> Range<String.Index>? {
        guard !key.isEmpty else { return nil }
        var searchRange = text.startIndex..<text.endIndex
        while let match = text.range(of: key, range: searchRange) {
            if isBoundary(before: match.lowerBound, in: text),
               isBoundary(after: match.upperBound, in: text) {
                return match
            }
            guard match.lowerBound < text.endIndex else { break }
            searchRange = text.index(after: match.lowerBound)..<text.endIndex
        }
        return nil
    }

    private static func isBoundary(before index: String.Index, in text: String) -> Bool {
        guard index > text.startIndex else { return true }
        return !isAlphanumeric(text[text.index(before: index)])
    }

    private static func isBoundary(after index: String.Index, in text: String) -> Bool {
        guard index < text.endIndex else { return true }
        return !isAlphanumeric(text[index])
    }

    static func isAlphanumeric(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    /// Script-agnostic fold for text in lower case: ICU Any-Latin transliteration,
    /// diacritics stripped. "рсв" → "rsv", "гитхаб" → "githab".
    /// The transliteration writes `ш`, `ч`, `ж` and `дж` as `š`, `č`, `ž` and `dž` (run on
    /// macOS 27.0.1). Without its mark `š` would read as `s`, so the four are spelled out
    /// first, as a pronunciation spells the same sounds: "джейсон" → "jejson". The text's
    /// own `š`, `č` and `ž` lose their marks before that, since a word in Latin letters is
    /// often written without them ("Žižek" as "Zizek").
    static func latinFold(_ text: String) -> String {
        let unmarked = text.replacing("š", with: "s").replacing("č", with: "c").replacing("ž", with: "z")
        let latin = (unmarked.applyingTransform(.toLatin, reverse: false) ?? unmarked).precomposedStringWithCanonicalMapping
        // `dž` goes before the `ž` it holds.
        return [("dž", "j"), ("š", "sh"), ("č", "ch"), ("ž", "zh")]
            .reduce(latin) { $0.replacing($1.0, with: $1.1) }
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }
}
