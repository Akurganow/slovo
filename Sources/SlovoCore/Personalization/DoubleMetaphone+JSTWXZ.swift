// Rules for J, S, T, W, X and Z. Swift rewrite of the matching methods of `DoubleMetaphone.java` from Apache
// Commons Codec, release 1.23.0 (tag `rel/commons-codec-1.23.0`, commit
// 1147e788058ee67509616903cbe2ddd149e02a04), under the Apache License, Version 2.0. The changes
// from the Java original are listed in the header of `DoubleMetaphone.swift`.

extension DoubleMetaphone.Word {
    private static let notAfterJ = ["L", "T", "K", "S", "N", "M", "B", "Z"]

    func stepJ(at index: Int) -> DoubleMetaphone.Step {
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

    func stepS(at index: Int) -> DoubleMetaphone.Step {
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

    private func stepSC(at index: Int) -> DoubleMetaphone.Step {
        if at(index + 2) == "H" {
            if contains(index + 3, "ER", "EN") { return .init("X", "SK", advance: 3) }
            // Dutch "school", "schooner".
            if contains(index + 3, "OO", "UY", "ED", "EM") { return .init("SK", advance: 3) }
            if index == 0 && !isVowel(3) && at(3) != "W" { return .init("X", "S", advance: 3) }
            return .init("X", advance: 3)
        }
        return contains(index + 2, "I", "E", "Y") ? .init("S", advance: 3) : .init("SK", advance: 3)
    }

    func stepT(at index: Int) -> DoubleMetaphone.Step {
        if contains(index, "TION") || contains(index, "TIA", "TCH") { return .init("X", advance: 3) }
        if contains(index, "TH") || contains(index, "TTH") {
            // "thomas", "thames" and Germanic names keep a T.
            let isT = contains(index + 2, "OM", "AM") || contains(0, "VAN ", "VON ") || contains(0, "SCH")
            return isT ? .init("T", advance: 2) : .init("0", "T", advance: 2)
        }
        return .init("T", advance: contains(index + 1, "T", "D") ? 2 : 1)
    }

    func stepW(at index: Int) -> DoubleMetaphone.Step {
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

    func stepX(at index: Int) -> DoubleMetaphone.Step {
        if index == 0 { return .init("S", advance: 1, isRepeatable: false) }
        let advance = contains(index + 1, "C", "X") ? 2 : 1
        // French "breaux": a final X after AU, EAU, IAU or OU is silent.
        let isSilent = index == scalars.count - 1 && (contains(index - 3, "IAU", "EAU") || contains(index - 2, "AU", "OU"))
        return .init(isSilent ? "" : "KS", advance: advance)
    }

    func stepZ(at index: Int) -> DoubleMetaphone.Step {
        if at(index + 1) == "H" { return .init("J", advance: 2) }
        let advance = at(index + 1) == "Z" ? 2 : 1
        if contains(index + 1, "ZO", "ZI", "ZA") || isSlavoGermanic && index > 0 && at(index - 1) != "T" {
            return .init("S", "TS", advance: advance)
        }
        return .init("S", advance: advance)
    }
}
