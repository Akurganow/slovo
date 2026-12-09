// Rules for C and G. Swift rewrite of the matching methods of `DoubleMetaphone.java` from Apache
// Commons Codec, release 1.23.0 (tag `rel/commons-codec-1.23.0`, commit
// 1147e788058ee67509616903cbe2ddd149e02a04), under the Apache License, Version 2.0. The changes
// from the Java original are listed in the header of `DoubleMetaphone.swift`.

extension DoubleMetaphone.Word {
    private static let beforeSilentCH = ["L", "R", "N", "M", "B", "H", "F", "V", "W", " "]
    private static let softGAtStart = ["ES", "EP", "EB", "EL", "EY", "IB", "IL", "IN", "IE", "EI", "ER"]

    func stepC(at index: Int) -> DoubleMetaphone.Step {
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

    private func stepCC(at index: Int) -> DoubleMetaphone.Step {
        guard contains(index + 2, "I", "E", "H") && !contains(index + 2, "HU") else { return .init("K", advance: 2) }
        // "accident", "succeed" give KS; "bacci", "bellocchio" give X.
        let isKS = index == 1 && at(0) == "A" || contains(index - 1, "UCCEE", "UCCES")
        return .init(isKS ? "KS" : "X", advance: 3)
    }

    private func stepCH(at index: Int) -> DoubleMetaphone.Step {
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

    func stepG(at index: Int) -> DoubleMetaphone.Step {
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

    private func stepGN(at index: Int) -> DoubleMetaphone.Step {
        if index == 1 && isVowel(0) && !isSlavoGermanic { return .init("KN", "N", advance: 2) }
        if !contains(index + 2, "EY") && !isSlavoGermanic { return .init("N", "KN", advance: 2) }
        return .init("KN", advance: 2)
    }

    /// G before E, I or Y, and Italian "-aggi-".
    private func stepSoftG(at index: Int) -> DoubleMetaphone.Step {
        if contains(0, "VAN ", "VON ") || contains(0, "SCH") || contains(index + 1, "ET") { return .init("K", advance: 2) }
        return contains(index + 1, "IER") ? .init("J", advance: 2) : .init("J", "K", advance: 2)
    }

    private func stepGH(at index: Int) -> DoubleMetaphone.Step {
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
}
