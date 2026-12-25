import Foundation
import Testing

@testable import SlovoCore

// Term identity and word-boundary containment. Contract: term key = NFC + lowercase +
// collapsed whitespace runs (which subsumes trimming); boundary = adjacent scalars are
// neither letters nor digits; interior punctuation matches literally.
@Suite("Term search: keys and containment")
struct TermSearchKeyTests {
    /// Stated sensitivity: drop `.lowercased()` from `fold` → keys differ → RED.
    @Test
    func caseVariantsFoldToOneKey() {
        #expect(TermSearch.fold("Kubernetes") == TermSearch.fold("kubernetes"))
        #expect(TermSearch.fold("  GitHub \n") == "github")
    }

    /// NFC: a decomposed "й" (и + combining breve) and the precomposed form are one key.
    /// Compared as UTF-8 BYTES, not as `String`: Swift's `==` already compares
    /// canonically, so a String assertion here can never fail and would pin
    /// nothing. `SoundAlikeSearch` finds a written term by its Unicode scalars, so the
    /// normalization is what makes the two forms one term there.
    /// Stated sensitivity: drop `.precomposedStringWithCanonicalMapping` from
    /// `normalize` → the byte arrays differ → RED.
    @Test
    func canonicalCompositionIsNormalized() {
        let decomposed = "и\u{0306}ота"
        let precomposed = "йота"
        #expect(
            Array(TermSearch.fold(decomposed).utf8)
                == Array(TermSearch.fold(precomposed).utf8)
        )
    }

    /// "cat" must not be found inside "catalog"; a standalone occurrence is found.
    /// Stated sensitivity: remove the boundary checks in `contains` (plain
    /// substring search) → "catalog" case matches → RED.
    @Test
    func wordBoundariesRejectSubstrings() {
        let text = TermSearch.fold("the catalog lists a cat")
        #expect(TermSearch.contains("cat", in: text))
        let onlyCatalog = TermSearch.fold("the catalog is long")
        #expect(!TermSearch.contains("cat", in: onlyCatalog))
    }

    /// Interior punctuation is literal: `node.js`, `a/b testing`, `rcv-web-ui`
    /// match as single units (53 multi-word terms live in the shipped DB).
    /// Stated sensitivity: tokenize the text on punctuation before matching →
    /// "node.js" can no longer match as a unit → RED.
    @Test
    func interiorPunctuationMatchesLiterally() {
        let text = TermSearch.fold("deploy rcv-web-ui, then Node.js (A/B testing)")
        #expect(TermSearch.contains("rcv-web-ui", in: text))
        #expect(TermSearch.contains("node.js", in: text))
        #expect(TermSearch.contains("a/b testing", in: text))
        // "ode.js" is preceded by "n", a letter — the left boundary fails.
        // (A bare "node" WOULD match before the dot: "." is a valid boundary
        // under the spec's rule; do not "fix" that by requiring whitespace.)
        #expect(!TermSearch.contains("ode.js", in: text))
    }

    /// Whitespace runs (newlines, doubles) fold to single spaces so multi-word
    /// terms match across line breaks.
    /// Stated sensitivity: make `fold` lowercase-only → the
    /// newline-split phrase no longer matches → RED.
    @Test
    func whitespaceRunsFoldToSingleSpaces() {
        let text = TermSearch.fold("uses  A/B\ntesting daily")
        #expect(TermSearch.contains("a/b testing", in: text))
    }
}
