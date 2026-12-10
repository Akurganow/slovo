// Swift rewrite of `DoubleMetaphone.java` from Apache Commons Codec
// (`src/main/java/org/apache/commons/codec/language/`), release 1.23.0, tag
// `rel/commons-codec-1.23.0`, commit 1147e788058ee67509616903cbe2ddd149e02a04.
// Derived from an Apache Software Foundation file, under the Apache License, Version 2.0
// (the release's NOTICE text is in THIRD-PARTY-NOTICES.md). The algorithm is
// Lawrence Philips'. This file is changed from the Java original:
//  - codes are built at full length; Commons Codec caps them at four characters;
//  - the result is a set of the non-empty primary and secondary codes;
//  - a character that has no rule of its own repeats the previous step (what it
//    appended and how far it advanced); the Java skips it. A space or a leading X is
//    not remembered for that repeat. The input is not trimmed;
//  - the input is read as Unicode scalars instead of UTF-16 units;
//  - `contains` takes its length from the options; guards the bounds check already
//    makes redundant, and conditions that always hold, are dropped.
// The last two entries change no code for text in the Basic Multilingual Plane. The
// tests expect the codes of the Python `Metaphone` 0.6 package, except where a
// Commons Codec rule is kept.
// No dependency fits: the project found no maintained Swift package that offers
// Double Metaphone.

/// Phonetic keys of a word: two codes that agree for words that sound alike. It reads any
/// string: the key is upper-cased inside, and a character with no rule repeats the previous step.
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
    private struct Step {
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
    private struct Word {
        let scalars: [Unicode.Scalar]

        /// Contains W, K or CZ ("WITZ" holds a W already).
        let isSlavoGermanic: Bool

        /// Starts with a letter pair whose first letter is not pronounced.
        var hasSilentStart: Bool {
            contains(0, "GN", "KN", "PN", "WR", "PS")
        }

        // One code per letter that doubles: the second of two equal letters is skipped.
        private static let doubling: [Unicode.Scalar: String] = ["B": "P", "F": "F", "K": "K", "N": "N", "Q": "K", "V": "F"]

        init(_ key: String) {
            let scalars = Array(key.uppercased().unicodeScalars)
            self.scalars = scalars
            isSlavoGermanic = scalars.contains("W") || scalars.contains("K")
                || zip(scalars, scalars.dropFirst()).contains { $0 == "C" && $1 == "Z" }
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

        private static let beforeSilentCH = ["L", "R", "N", "M", "B", "H", "F", "V", "W", " "]
        private static let softGAtStart = ["ES", "EP", "EB", "EL", "EY", "IB", "IL", "IN", "IE", "EI", "ER"]
        private static let notAfterJ = ["L", "T", "K", "S", "N", "M", "B", "Z"]

        /// The step for the letter at `index`; nil when the letter has no rule.
        func step(at index: Int) -> Step? {
            let letter = at(index)
            if let code = Self.doubling[letter] {
                return Step(code, advance: at(index + 1) == letter ? 2 : 1)
            }
            switch letter {
            case "A", "E", "I", "O", "U", "Y": return Step(index == 0 ? "A" : "", advance: 1)
            case " ": return Step("", advance: 1, isRepeatable: false)
            case "Ç": return Step("S", advance: 1)
            case "Ñ": return Step("N", advance: 1)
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

        private func stepC(at index: Int) -> Step {
            if conditionC0(index) { return .init("K", advance: 2) }
            if index == 0 && contains(index, "CAESAR") { return .init("S", advance: 2) }
            if contains(index, "CH") { return stepCH(at: index) }
            if contains(index, "CZ") && !contains(index - 2, "WICZ") { return .init("S", "X", advance: 2) }
            if contains(index + 1, "CIA") { return .init("X", advance: 3) }
            // Not "McClelland".
            if contains(index, "CC") && !(index == 1 && at(0) == "M") { return stepCC(at: index) }
            if contains(index, "CK", "CG", "CQ") { return .init("K", advance: 2) }
            if contains(index, "CI", "CE", "CY") {
                return contains(index, "CIO", "CIE", "CIA") ? .init("S", "X", advance: 2) : .init("S", advance: 2)
            }
            if contains(index + 1, " C", " Q", " G") { return .init("K", advance: 3) }
            if contains(index + 1, "C", "K", "Q") && !contains(index + 1, "CE", "CI") { return .init("K", advance: 2) }
            return .init("K", advance: 1)
        }

        /// C as K: "CHIA", and "-ach-" after a consonant unless followed by I or E ("bacher", "macher" excepted).
        private func conditionC0(_ index: Int) -> Bool {
            if contains(index, "CHIA") { return true }
            if index <= 1 || isVowel(index - 2) || !contains(index - 1, "ACH") { return false }
            let next = at(index + 2)
            return next != "I" && next != "E" || contains(index - 2, "BACHER", "MACHER")
        }

        private func stepCC(at index: Int) -> Step {
            guard contains(index + 2, "I", "E", "H") && !contains(index + 2, "HU") else { return .init("K", advance: 2) }
            // "accident", "succeed" give KS; "bacci", "bellocchio" give X.
            let isKS = index == 1 && at(0) == "A" || contains(index - 1, "UCCEE", "UCCES")
            return .init(isKS ? "KS" : "X", advance: 3)
        }

        private func stepCH(at index: Int) -> Step {
            if index > 0 && contains(index, "CHAE") { return .init("K", "X", advance: 2) }
            if conditionCH0(index) || conditionCH1(index) { return .init("K", advance: 2) }
            if index == 0 { return .init("X", advance: 2) }
            return contains(0, "MC") ? .init("K", advance: 2) : .init("X", "K", advance: 2)
        }

        /// Greek roots ("chemistry", "chorus").
        private func conditionCH0(_ index: Int) -> Bool {
            guard index == 0 else { return false }
            guard contains(index + 1, "HARAC", "HARIS") || contains(index + 1, "HOR", "HYM", "HIA", "HEM") else { return false }
            return !contains(0, "CHORE")
        }

        /// Germanic or Greek CH pronounced as K.
        private func conditionCH1(_ index: Int) -> Bool {
            contains(0, "VAN ", "VON ") || contains(0, "SCH") || contains(index - 2, "ORCHES", "ARCHIT", "ORCHID")
                || contains(index + 2, "T", "S")
                || (contains(index - 1, "A", "O", "U", "E") || index == 0)
                && (contains(index + 2, in: Self.beforeSilentCH) || index + 1 == scalars.count - 1)
        }

        private func stepD(at index: Int) -> Step {
            if contains(index, "DG") {
                return contains(index + 2, "I", "E", "Y") ? Step("J", advance: 3) : Step("TK", advance: 2)
            }
            return Step("T", advance: contains(index, "DT", "DD") ? 2 : 1)
        }

        private func stepG(at index: Int) -> Step {
            let next = at(index + 1)
            if next == "H" { return stepGH(at: index) }
            if next == "N" { return stepGN(at: index) }
            if contains(index + 1, "LI") && !isSlavoGermanic { return .init("KL", "L", advance: 2) }
            // -ges-, -gep-, -gel-, -gie- at the beginning.
            if index == 0 && (next == "Y" || contains(index + 1, in: Self.softGAtStart)) { return .init("K", "J", advance: 2) }
            // -ger-, -gy-.
            if (contains(index + 1, "ER") || next == "Y") && !contains(0, "DANGER", "RANGER", "MANGER")
                && !contains(index - 1, "E", "I") && !contains(index - 1, "RGY", "OGY") {
                return .init("K", "J", advance: 2)
            }
            if contains(index + 1, "E", "I", "Y") || contains(index - 1, "AGGI", "OGGI") { return stepSoftG(at: index) }
            return .init("K", advance: next == "G" ? 2 : 1)
        }

        private func stepGN(at index: Int) -> Step {
            if index == 1 && isVowel(0) && !isSlavoGermanic { return .init("KN", "N", advance: 2) }
            if !contains(index + 2, "EY") && !isSlavoGermanic { return .init("N", "KN", advance: 2) }
            return .init("KN", advance: 2)
        }

        /// G before E, I or Y, and Italian "-aggi-".
        private func stepSoftG(at index: Int) -> Step {
            if contains(0, "VAN ", "VON ") || contains(0, "SCH") || contains(index + 1, "ET") { return .init("K", advance: 2) }
            return contains(index + 1, "IER") ? .init("J", advance: 2) : .init("J", "K", advance: 2)
        }

        private func stepGH(at index: Int) -> Step {
            if index > 0 && !isVowel(index - 1) { return .init("K", advance: 2) }
            if index == 0 { return .init(at(index + 2) == "I" ? "J" : "K", advance: 2) }
            // Parker's rule: silent after B, H or D at these distances ("hugh").
            if contains(index - 2, "B", "H", "D") || contains(index - 3, "B", "H", "D") || contains(index - 4, "B", "H") {
                return .init("", advance: 2)
            }
            // "laugh", "cough", "rough", "tough".
            if at(index - 1) == "U" && contains(index - 3, "C", "G", "L", "R", "T") { return .init("F", advance: 2) }
            return .init(at(index - 1) == "I" ? "" : "K", advance: 2)
        }

        private func stepH(at index: Int) -> Step {
            // Kept only first or between vowels, and before a vowel.
            (index == 0 || isVowel(index - 1)) && isVowel(index + 1)
                ? Step("H", advance: 2) : Step("", advance: 1)
        }

        private func stepJ(at index: Int) -> Step {
            // Obvious Spanish: "Jose", "San Jacinto".
            if contains(index, "JOSE") || contains(0, "SAN ") {
                let isPlainH = index == 0 && at(index + 4) == " " || scalars.count == 4 || contains(0, "SAN ")
                return isPlainH ? .init("H", advance: 1) : .init("J", "H", advance: 1)
            }
            let advance = at(index + 1) == "J" ? 2 : 1
            if index == 0 { return .init("J", "A", advance: advance) }
            if isVowel(index - 1) && !isSlavoGermanic && (at(index + 1) == "A" || at(index + 1) == "O") {
                return .init("J", "H", advance: advance)
            }
            if index == scalars.count - 1 { return .init("J", " ", advance: advance) }
            if !contains(index + 1, in: Self.notAfterJ) && !contains(index - 1, "S", "K", "L") { return .init("J", advance: advance) }
            return .init("", advance: advance)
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

        /// A word ending `-umb` or `-umber`, or a doubled M: the second M is silent.
        private func conditionM0(_ index: Int) -> Bool {
            at(index + 1) == "M"
                || contains(index - 1, "UMB") && (index + 1 == scalars.count - 1 || contains(index + 2, "ER"))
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

        private func stepS(at index: Int) -> Step {
            // "island", "isle", "carlisle", "carlysle": the S is silent.
            if contains(index - 1, "ISL", "YSL") { return .init("", advance: 1) }
            if index == 0 && contains(index, "SUGAR") { return .init("X", "S", advance: 1) }
            if contains(index, "SH") {
                // Germanic "-sheim", "-shoek", "-sholm", "-sholz".
                return contains(index + 1, "HEIM", "HOEK", "HOLM", "HOLZ") ? .init("S", advance: 2) : .init("X", advance: 2)
            }
            // Italian and Armenian.
            if contains(index, "SIO", "SIA") {
                return isSlavoGermanic ? .init("S", advance: 3) : .init("S", "X", advance: 3)
            }
            // German and anglicised "smith" ~ "schmidt"; Slavic "-sz-".
            if index == 0 && contains(index + 1, "M", "N", "L", "W") || contains(index + 1, "Z") {
                return .init("S", "X", advance: contains(index + 1, "Z") ? 2 : 1)
            }
            if contains(index, "SC") { return stepSC(at: index) }
            let advance = contains(index + 1, "S", "Z") ? 2 : 1
            // French final "-ais", "-ois": silent in the primary code only.
            if index == scalars.count - 1 && contains(index - 2, "AI", "OI") { return .init("", "S", advance: advance) }
            return .init("S", advance: advance)
        }

        private func stepSC(at index: Int) -> Step {
            if at(index + 2) == "H" {
                if contains(index + 3, "ER", "EN") { return .init("X", "SK", advance: 3) }
                // Dutch "school", "schooner".
                if contains(index + 3, "OO", "UY", "ED", "EM") { return .init("SK", advance: 3) }
                if index == 0 && !isVowel(3) && at(3) != "W" { return .init("X", "S", advance: 3) }
                return .init("X", advance: 3)
            }
            return contains(index + 2, "I", "E", "Y") ? .init("S", advance: 3) : .init("SK", advance: 3)
        }

        private func stepT(at index: Int) -> Step {
            if contains(index, "TION") || contains(index, "TIA", "TCH") { return .init("X", advance: 3) }
            if contains(index, "TH") || contains(index, "TTH") {
                // "thomas", "thames" and Germanic names keep a T.
                let isT = contains(index + 2, "OM", "AM") || contains(0, "VAN ", "VON ") || contains(0, "SCH")
                return isT ? .init("T", advance: 2) : .init("0", "T", advance: 2)
            }
            return .init("T", advance: contains(index + 1, "T", "D") ? 2 : 1)
        }

        private func stepW(at index: Int) -> Step {
            if contains(index, "WR") { return .init("R", advance: 2) }
            if index == 0 && (isVowel(index + 1) || contains(index, "WH")) {
                // "Wasserman" ~ "Vasserman"; "Womo" ~ "Uomo".
                return isVowel(index + 1) ? .init("A", "F", advance: 1) : .init("A", advance: 1)
            }
            // "Arnow" ~ "Arnoff"; Polish "-ewski".
            if index == scalars.count - 1 && isVowel(index - 1) || contains(index - 1, "EWSKI", "EWSKY", "OWSKI", "OWSKY") || contains(0, "SCH") {
                return .init("", "F", advance: 1)
            }
            // Polish "filipowicz".
            if contains(index, "WICZ", "WITZ") { return .init("TS", "FX", advance: 4) }
            return .init("", advance: 1)
        }

        private func stepX(at index: Int) -> Step {
            if index == 0 { return .init("S", advance: 1, isRepeatable: false) }
            let advance = contains(index + 1, "C", "X") ? 2 : 1
            // French "breaux": a final X after AU, EAU, IAU or OU is silent.
            let isSilent = index == scalars.count - 1 && (contains(index - 3, "IAU", "EAU") || contains(index - 2, "AU", "OU"))
            return .init(isSilent ? "" : "KS", advance: advance)
        }

        private func stepZ(at index: Int) -> Step {
            if at(index + 1) == "H" { return .init("J", advance: 2) }
            let advance = at(index + 1) == "Z" ? 2 : 1
            if contains(index + 1, "ZO", "ZI", "ZA") || isSlavoGermanic && index > 0 && at(index - 1) != "T" {
                return .init("S", "TS", advance: advance)
            }
            return .init("S", advance: advance)
        }
    }
}
