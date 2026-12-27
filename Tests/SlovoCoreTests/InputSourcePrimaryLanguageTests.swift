import Testing
@testable import SlovoCore

@Suite("Input source primary language")
struct InputSourcePrimaryLanguageTests {
    /// The first two arrays are the first codes macOS 27.0.1 gives for `RussianWin` and
    /// `UnicodeHexInput`, the third is all it gives for `GJCRomaja`.
    /// Stated sensitivity: return the first code as it is → "" → RED; skip to the first
    /// code that is not empty → "acf" → RED; give none for every layout → nil for "ru" → RED.
    @Test("the keyboard language is the layout's first code, and none when that code is empty", arguments: [
        (["ru", "be"], "ru"),
        (["", "acf", "af"], nil),
        ([""], nil),
        ([], nil),
    ] as [([String], String?)])
    func keyboardLanguageIsTheFirstCodeUnlessEmpty(languages: [String], expected: String?) {
        #expect(SystemInputSourceLanguageReader.primaryLanguage(of: languages) == expected)
    }
}
