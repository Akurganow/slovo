import Foundation
import Testing

import SlovoCore

@Suite("Cleanup deadline by transcript length")
struct CleanupDeadlineTests {
    /// Stated sensitivity: dropping the cap turns the 20_000-character row RED; dropping the base
    /// turns every row below the cap RED; changing the rate turns the 1_000-character and
    /// 5_000-character rows RED.
    @Test(arguments: [
        (0, 10.0),
        (1_000, 15.0),
        (5_000, 35.0),
        (20_000, 60.0),
    ])
    func deadlineGrowsWithTranscriptBytesUpToACap(characters: Int, expected: TimeInterval) {
        let transcript = String(repeating: "a", count: characters)

        #expect(CleanupDefaults.deadline(forTranscript: transcript) == expected)
    }

    /// The answer's size follows bytes, so a script with two bytes per letter gets more time than
    /// the same number of Latin letters.
    /// Stated sensitivity: counting characters instead of UTF-8 bytes makes the two equal -> RED.
    @Test
    func cyrillicTextGetsMoreTimeThanTheSameCountOfAsciiCharacters() {
        let ascii = CleanupDefaults.deadline(forTranscript: String(repeating: "a", count: 1_000))
        let cyrillic = CleanupDefaults.deadline(forTranscript: String(repeating: "я", count: 1_000))

        #expect(cyrillic > ascii)
    }
}
