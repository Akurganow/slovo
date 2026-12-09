// Swift rewrite of `DoubleMetaphone.java` from Apache Commons Codec
// (`src/main/java/org/apache/commons/codec/language/`), release 1.23.0, tag
// `rel/commons-codec-1.23.0`, commit 1147e788058ee67509616903cbe2ddd149e02a04.
// Derived from an Apache Software Foundation file, under the Apache License, Version 2.0
// (the release's NOTICE text is in THIRD-PARTY-NOTICES.md). The algorithm is
// Lawrence Philips'. This file and its `DoubleMetaphone+*.swift` siblings are
// changed from the Java original:
//  - codes are built at full length; Commons Codec caps them at four characters;
//  - the result is a set of the non-empty primary and secondary codes;
//  - a character that has no rule of its own repeats the previous step (what it
//    appended and how far it advanced); the Java skips it. A space or a leading X is
//    not remembered for that repeat. The input is not trimmed;
//  - the input is read as Unicode scalars instead of UTF-16 units;
//  - `contains` takes its length from the options; guards the bounds check already
//    makes redundant, and conditions that always hold, are dropped.
// No dependency fits: the project found no maintained Swift package that offers
// Double Metaphone.

/// Phonetic keys of a word: two codes that agree for words that sound alike. The
/// caller passes lower-cased, Latin-letter keys without spaces or hyphens.
enum DoubleMetaphone {
    /// The primary and secondary Double Metaphone codes of `key`, at full length,
    /// empty codes left out.
    static func codes(of key: String) -> Set<String> {
        let word = Word(key)
        var primary = ""
        var secondary = ""
        var previous = Step("", advance: 1)
        var index = word.hasSilentStart ? 1 : 0
        while index < word.scalars.count {
            let step = word.step(at: index) ?? previous
            primary += step.primary
            secondary += step.secondary
            if step.isRepeatable { previous = step }
            index += step.advance
        }
        return Set([primary, secondary].filter { !$0.isEmpty })
    }

    /// What one rule appends to each code and how far the scan moves on. A character
    /// without a rule repeats the last repeatable step.
    struct Step {
        let primary: String
        let secondary: String
        let advance: Int
        /// False for a space and for a leading X: a later unruled character does not repeat them.
        let isRepeatable: Bool

        init(_ both: String, advance: Int, isRepeatable: Bool = true) {
            self.init(both, both, advance: advance, isRepeatable: isRepeatable)
        }

        init(_ primary: String, _ secondary: String, advance: Int, isRepeatable: Bool = true) {
            self.primary = primary
            self.secondary = secondary
            self.advance = advance
            self.isRepeatable = isRepeatable
        }
    }

    /// The upper-cased key as scalars, with the look-around helpers the rules share.
    struct Word {
        let scalars: [Unicode.Scalar]

        /// Contains W, K or CZ ("WITZ" holds a W already).
        var isSlavoGermanic: Bool {
            scalars.contains("W") || scalars.contains("K") || scalars.indices.contains { contains($0, "CZ") }
        }

        /// Starts with a letter pair whose first letter is not pronounced.
        var hasSilentStart: Bool {
            contains(0, "GN", "KN", "PN", "WR", "PS")
        }

        // One code per letter that doubles: the second of two equal letters is skipped.
        private static let doubling: [Unicode.Scalar: String] = ["B": "P", "F": "F", "K": "K", "N": "N", "Q": "K", "V": "F"]

        init(_ key: String) {
            scalars = Array(key.uppercased().unicodeScalars)
        }

        /// The scalar at `index`, or NUL outside the word.
        func at(_ index: Int) -> Unicode.Scalar {
            scalars.indices.contains(index) ? scalars[index] : "\0"
        }

        func isVowel(_ index: Int) -> Bool {
            "AEIOUY".unicodeScalars.contains(at(index))
        }

        /// Whether any of `options` occurs in the word at `start`.
        func contains(_ start: Int, _ options: String...) -> Bool {
            contains(start, in: options)
        }

        func contains(_ start: Int, in options: [String]) -> Bool {
            options.contains { option in
                let length = option.unicodeScalars.count
                return start >= 0 && start + length <= scalars.count
                    && option.unicodeScalars.elementsEqual(scalars[start..<(start + length)])
            }
        }

        /// The step for the letter at `index`; nil when the letter has no rule.
        func step(at index: Int) -> Step? {
            let letter = at(index)
            if let code = Self.doubling[letter] {
                return Step(code, advance: at(index + 1) == letter ? 2 : 1)
            }
            switch letter {
            case "A", "E", "I", "O", "U", "Y": return Step(index == 0 ? "A" : "", advance: 1)
            case " ": return Step("", advance: 1, isRepeatable: false)
            case "\u{C7}": return Step("S", advance: 1)
            case "\u{D1}": return Step("N", advance: 1)
            case "C": return stepC(at: index)
            case "D": return stepD(at: index)
            case "G": return stepG(at: index)
            case "H": return stepH(at: index)
            case "J": return stepJ(at: index)
            case "L": return stepL(at: index)
            case "M": return Step("M", advance: conditionM0(index) ? 2 : 1)
            case "P": return stepP(at: index)
            case "R": return stepR(at: index)
            case "S": return stepS(at: index)
            case "T": return stepT(at: index)
            case "W": return stepW(at: index)
            case "X": return stepX(at: index)
            case "Z": return stepZ(at: index)
            default: return nil
            }
        }

        /// A word ending `-umb` or `-umber`, or a doubled M: the second M is silent.
        private func conditionM0(_ index: Int) -> Bool {
            at(index + 1) == "M"
                || contains(index - 1, "UMB") && (index + 1 == scalars.count - 1 || contains(index + 2, "ER"))
        }

        private func stepH(at index: Int) -> Step {
            // Kept only first or between vowels, and before a vowel.
            (index == 0 || isVowel(index - 1)) && isVowel(index + 1)
                ? Step("H", advance: 2) : Step("", advance: 1)
        }

        private func stepD(at index: Int) -> Step {
            if contains(index, "DG") {
                return contains(index + 2, "I", "E", "Y") ? Step("J", advance: 3) : Step("TK", advance: 2)
            }
            return Step("T", advance: contains(index, "DT", "DD") ? 2 : 1)
        }

        private func stepP(at index: Int) -> Step {
            if at(index + 1) == "H" { return Step("F", advance: 2) }
            return Step("P", advance: contains(index + 1, "P", "B") ? 2 : 1)
        }

        private func stepR(at index: Int) -> Step {
            let advance = at(index + 1) == "R" ? 2 : 1
            // French final -ier: the R is silent in the secondary code only.
            if index == scalars.count - 1 && !isSlavoGermanic && contains(index - 2, "IE") && !contains(index - 4, "ME", "MA") {
                return Step("", "R", advance: advance)
            }
            return Step("R", advance: advance)
        }

        private func stepL(at index: Int) -> Step {
            guard at(index + 1) == "L" else { return Step("L", advance: 1) }
            return conditionL0(index) ? Step("L", "", advance: 2) : Step("L", advance: 2)
        }

        /// Spanish double L ("cabrillo", "gallegos"): silent in the secondary code.
        private func conditionL0(_ index: Int) -> Bool {
            if index == scalars.count - 3 && contains(index - 1, "ILLO", "ILLA", "ALLE") { return true }
            return (contains(scalars.count - 2, "AS", "OS") || contains(scalars.count - 1, "A", "O")) && contains(index - 1, "ALLE")
        }
    }
}
