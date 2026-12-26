import Foundation

/// Writes a pronunciation in Latin letters, so that its sound key compares with the key of a transliterated
/// word. Of the letters of the International Phonetic Alphabet, the system's Any-Latin transform writes only
/// `β`, `θ` and `χ` in Latin letters (run on macOS 27.0.1).
enum IPATransliteration {
    static func latin(of pronunciation: String) -> String {
        pronunciation.decomposedStringWithCanonicalMapping.unicodeScalars
            .filter { $0.properties.isAlphabetic || $0.properties.isWhitespace }
            .map { letters[$0] ?? String($0) }
            .joined()
            .replacing("tsh", with: "ch")
            .replacing("dzh", with: "j")
    }

    // The letters of the alphabet in `table.tsv` of AnyAscii, commit 5c50752, under the ISC license
    // (its notice is in THIRD-PARTY-NOTICES.md). No dependency fits: the README of that commit lists no
    // Swift implementation.
    // Changed: `ɕ` and `ʂ` are `sh`, `ʑ` and `ʐ` are `zh`, `ʨ` is `ch`, `ʥ` is `j`, and `ʔ`, `ʕ`, `ʡ` and `ʢ`
    // are nothing.
    // Left out: `ç`, which decomposes into `c` and a mark; `θ` and `χ`, which the system's transform writes
    // as the table does; and letters that no plain pronunciation of a term holds: `ⱱ`, the clicks
    // `ǀ ǁ ǂ ǃ ʘ`, and `ɷ ɼ ʆ ʇ ʓ ʖ ʗ ʚ ʞ ʠ ʩ ʪ ʫ ʬ ʭ ʮ ʯ`.
    private static let letters: [Unicode.Scalar: String] = [
        "æ": "ae",
        "ð": "d",
        "ø": "o",
        "ħ": "h",
        "ŋ": "ng",
        "œ": "oe",
        "ɐ": "a",
        "ɑ": "a",
        "ɒ": "a",
        "ɓ": "b",
        "ɔ": "o",
        "ɕ": "sh",
        "ɖ": "d",
        "ɗ": "d",
        "ɘ": "e",
        "ə": "e",
        "ɚ": "er",
        "ɛ": "e",
        "ɜ": "e",
        "ɝ": "er",
        "ɞ": "o",
        "ɟ": "j",
        "ɠ": "g",
        "ɡ": "g",
        "ɢ": "g",
        "ɣ": "g",
        "ɤ": "u",
        "ɥ": "y",
        "ɦ": "h",
        "ɧ": "h",
        "ɨ": "i",
        "ɩ": "i",
        "ɪ": "i",
        "ɫ": "l",
        "ɬ": "l",
        "ɭ": "l",
        "ɮ": "lzh",
        "ɯ": "w",
        "ɰ": "w",
        "ɱ": "m",
        "ɲ": "n",
        "ɳ": "n",
        "ɴ": "n",
        "ɵ": "o",
        "ɶ": "oe",
        "ɸ": "f",
        "ɹ": "r",
        "ɺ": "r",
        "ɻ": "r",
        "ɽ": "r",
        "ɾ": "r",
        "ɿ": "i",
        "ʀ": "r",
        "ʁ": "r",
        "ʂ": "sh",
        "ʃ": "sh",
        "ʄ": "j",
        "ʅ": "i",
        "ʈ": "t",
        "ʉ": "u",
        "ʊ": "u",
        "ʋ": "v",
        "ʌ": "a",
        "ʍ": "w",
        "ʎ": "y",
        "ʏ": "y",
        "ʐ": "zh",
        "ʑ": "zh",
        "ʒ": "zh",
        "ʔ": "",
        "ʕ": "",
        "ʙ": "b",
        "ʛ": "g",
        "ʜ": "h",
        "ʝ": "j",
        "ʟ": "l",
        "ʡ": "",
        "ʢ": "",
        "ʣ": "dz",
        "ʤ": "dzh",
        "ʥ": "j",
        "ʦ": "ts",
        "ʧ": "tsh",
        "ʨ": "ch",
        "β": "v",
    ]
}
