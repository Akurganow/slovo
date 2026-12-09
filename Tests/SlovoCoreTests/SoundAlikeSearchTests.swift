import Testing

@testable import SlovoCore

// Contract: `SoundAlikeSearch.candidates` returns the runs of transcript words whose Double Metaphone
// codes, over a Latin transliteration, share a code with a listed term, minus the runs that are the term
// itself or another listed term, one per place, and minus what the script rule rules out. The words
// are invented or public; a result reads `term<-words`, the words as the range reads them.
@Suite("Sound-alike search")
struct SoundAlikeSearchTests {
    private static func found(_ raw: String, _ terms: [String]) -> [String] {
        SoundAlikeSearch.candidates(inRaw: raw, terms: terms).map { "\($0.term)<-\(raw[$0.range])" }
    }

    /// Stated sensitivity: match a window when its codes share none with the term's (negate the
    /// `isDisjoint` test in `matchingWindows`) → the unrelated sentence yields candidates and the
    /// near word none → RED.
    @Test
    func aTermHeardAsAnotherWordIsFoundAndAnUnrelatedSentenceIsNot() {
        #expect(Self.found("deploy it with kubernetis today", ["Kubernetes"]) == ["Kubernetes<-kubernetis"])
        #expect(Self.found("we met at noon for lunch", ["Kubernetes", "Claude"]).isEmpty)
    }

    /// Stated sensitivity: stop the window sizes at the term's word count (`...words`) → three words
    /// for a two-word term are not tried; start them at it (`max(1, words - 1)` → `words`) → one word
    /// for it is not tried → RED.
    @Test
    func aMultiWordTermHeardAsOneWordAndAsThreeWordsIsFound() {
        #expect(Self.found("note openai here", ["Open AI"]) == ["Open AI<-openai"])
        #expect(Self.found("we use oh pea no daily", ["Open AI"]) == ["Open AI<-oh pea no"])
    }

    /// Stated sensitivity: drop the first half of `isTerm` (`bounds.encloses($0)`) → `gite` and
    /// `git a` are read as other words for Git → RED.
    @Test
    func theTermWrittenRightWithAnEndingOrANeighbourDrawsNoCandidate() {
        #expect(Self.found("I use git a lot, gite too", ["Git"]).isEmpty)
    }

    /// Stated sensitivity: drop the `listed.contains` half of `isTerm` → `kit` is read as Git → RED.
    @Test
    func aWindowThatIsAnotherListedTermDrawsNoCandidate() {
        #expect(Self.found("I used kit", ["Git", "Kit"]).isEmpty)
    }

    /// Two spaces between the written words must not hide the place: the places are read in the
    /// whitespace-collapsed transcript.
    /// Stated sensitivity: drop the second half of `isTerm` (`$0.encloses(bounds)`) → the first `Open`
    /// is read as Open AI → RED.
    @Test
    func aPieceOfTheTermWrittenRightDrawsNoCandidateButTheSameWordElsewhereDoes() {
        #expect(Self.found("We use Open  AI, not open", ["Open AI"]) == ["Open AI<-open"])
    }

    /// Stated sensitivity: take the windows of one term from the longest down (iterate `matched`
    /// reversed) → `open a i` is kept in place of `open` → RED.
    @Test
    func ofOverlappingWindowsTheShorterIsKept() {
        #expect(Self.found("see open a i now", ["Open AI"]) == ["Open AI<-open"])
    }

    /// `ta ta` and the next `ta ta` overlap, and neither `ta` alone sounds like Tata.
    /// Stated sensitivity: walk the starts of a size from the last down → the second pair is kept
    /// and the range starts at the second word → RED.
    @Test
    func ofOverlappingWindowsOfOneSizeTheEarlierIsKept() {
        let raw = "ta ta ta"
        let found = SoundAlikeSearch.candidates(inRaw: raw, terms: ["Tata"])

        #expect(found.count == 1)
        #expect(found.first?.range.lowerBound == raw.startIndex)
        #expect(found.first.map { String(raw[$0.range]) } == "ta ta")
    }

    /// Stated sensitivity: key a token by its folded text instead of its transliteration (drop
    /// `latinFold` from `Token.key`) → neither script is read → RED. Cut a token's edge at the last
    /// letter without its mark (the Devanagari vowel sign `े` is a mark of the letter before it) →
    /// the range stops short → RED.
    @Test
    func aLatinTermHeardInCyrillicAndInDevanagariIsFound() {
        #expect(Self.found("мы запустили куберне тес вчера", ["Kubernetes"]) == ["Kubernetes<-куберне тес"])
        #expect(Self.found("हमने क्लोडे। और", ["Claude"]) == ["Claude<-क्लोडे"])
    }

    /// Stated sensitivity: drop the first half of `applyScriptRule` (the `windowScripts == ["LATIN"]`
    /// filter) → the Latin `git` is read as `гит` → RED.
    @Test
    func aLatinWordIsNoSpellingOfATermWithOtherLetters() {
        #expect(Self.found("push to git now", ["гит"]).isEmpty)
    }

    /// Stated sensitivity: drop the rival test of the second half (keep a candidate whatever overlaps
    /// it) → `Git` is kept beside `Гит` → RED. Drop a candidate whose term is outside its window's
    /// script whatever overlaps it → the lone `Git<-гид` goes → RED.
    @Test
    func aWordThatReadsAsATermOfItsOwnScriptKeepsOnlyThatTerm() {
        #expect(Self.found("он написал гид", ["Git", "Гит"]) == ["Гит<-гид"])
        #expect(Self.found("он написал гид", ["Git"]) == ["Git<-гид"])
    }

    /// Stated sensitivity: let `scripts(of:)` pass over a Hangul letter (skip names that start with
    /// `HANGUL`) → the Hangul term has no script, the rival test fails and both terms are kept → RED.
    @Test
    func aHangulTermAndAHangulWindowHaveTheirScript() {
        #expect(Self.found("클라우드 썼다", ["Claude", "클로드"]) == ["클로드<-클라우드"])
    }

    /// Stated sensitivity: keep the whole piece as the token (drop the edge stripping) → the
    /// range holds the brackets and the quote → RED.
    @Test
    func punctuationAtTheEdgesIsOutsideTheRangeAndInsideTheRangeStays() {
        #expect(Self.found("So (cuber netties), right?", ["Kubernetes"]) == ["Kubernetes<-cuber netties"])
        #expect(Self.found("\"Cuber,\" netties.", ["Kubernetes"]) == ["Kubernetes<-Cuber,\" netties"])
    }

    /// Stated sensitivity: return the candidates in the order of `terms` (drop the `sorted`) → the
    /// first expectation is RED; order a shared window by the later term first (`-$0.termIndex`
    /// in the sort key) → the second is RED.
    @Test
    func candidatesComeInTranscriptOrderThenInTheOrderOfTheTerms() {
        #expect(Self.found("claud then kubernetis", ["Kubernetes", "Claude"]) == ["Claude<-claud", "Kubernetes<-kubernetis"])
        #expect(Self.found("kid", ["Kit", "Git"]) == ["Kit<-kid", "Git<-kid"])
        #expect(Self.found("kid", ["Git", "Kit"]) == ["Git<-kid", "Kit<-kid"])
    }
}
