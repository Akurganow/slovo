import Testing

@testable import SlovoCore

// Contract: `SoundAlikeSearch.candidates` returns the runs of transcript words that sound like the
// spelling of a listed term or like its pronunciation, minus the runs that are the term itself or another
// listed term, one per place, and minus what the script rule rules out. The words are invented or
// public; a result reads `term<-words`, the words as the range reads them.
@Suite("Sound-alike search")
struct SoundAlikeSearchTests {
    private static func found(_ raw: String, _ terms: [String], pronunciation: String? = nil) -> [String] {
        let terms = terms.map { Term(term: $0, expansion: nil, weight: 1, pronunciation: pronunciation) }
        return SoundAlikeSearch.candidates(inRaw: raw, terms: terms).map { "\($0.term)<-\(raw[$0.range])" }
    }

    /// `me` and `Moewi` share a code, and three of their five letters differ. A Latin word is often written
    /// without its marks.
    /// Stated sensitivity: accept a window for its code alone (drop the letter limit) → `me` is read as
    /// Moewi → RED; count `j` as `i` in a spelling too → `it` is read as JWT → RED; compare the pronunciation
    /// with words in the term's own script → `keep away` is read as KPY → RED;
    /// spell out the `ž` of a Latin word as that of a transliterated one → Žižek and Zizek miss each other → RED.
    @Test
    func aTermHeardAsAnotherWordIsFoundAndAnUnrelatedSentenceIsNot() {
        #expect(Self.found("deploy it with kubernetis today", ["Kubernetes"]) == ["Kubernetes<-kubernetis"])
        #expect(Self.found("a book by Zizek today", ["Žižek"]) == ["Žižek<-Zizek"])
        #expect(Self.found("a book by Žižek today", ["Zizek"]) == ["Zizek<-Žižek"])
        #expect(Self.found("we met at noon for lunch", ["Kubernetes", "Claude"]).isEmpty)
        #expect(Self.found("call me later", ["Moewi"]).isEmpty)
        #expect(Self.found("put it there", ["JWT"]).isEmpty)
        #expect(Self.found("keep away from it", ["KPY"], pronunciation: "keɪ pi waɪ").isEmpty)
        #expect(Self.found("запусти кей пи уай снова", ["KPY"]).isEmpty)
    }

    /// Stated sensitivity: compare the spelling alone, give the pronunciation the spelling's one word, or count
    /// the `j` of `й` and the `i` of `ɪ` as two letters → nothing is found → RED. Treat an entry in capitals
    /// differently → the rows differ → RED. Strip the marks of `dž`, `š` or `č` before they are spelled out →
    /// the rows of the last four find nothing → RED.
    @Test(arguments: [
        ("KPY", "keɪ pi waɪ", "кей пи уай"), ("kpy", "keɪ pi waɪ", "кей пи уай"),
        ("GPT", "dʒi pi ti", "джи пи ти"), ("JSON", "ˈdʒeɪsən", "джейсон"), ("cache", "kæʃ", "кэш"),
        ("Chat", "tʃæt", "чат"),
    ])
    func aTermHeardAsItsPronunciationReadsIsFoundInAnyLetterCase(term: String, pronunciation: String, heard: String) {
        #expect(Self.found("запусти \(heard) снова", [term], pronunciation: pronunciation) == ["\(term)<-\(heard)"])
    }

    /// The transliteration writes the soft sign as a letter of its own.
    /// Stated sensitivity: keep the modifier letters in the sound key → RED.
    @Test
    func aWordWithASilentSignIsFound() {
        #expect(Self.found("открой таковольт сейчас", ["TakoWolt"]) == ["TakoWolt<-таковольт"])
    }

    /// Stated sensitivity: stop the window sizes at the term's word count (`...words`) → three words
    /// for a two-word term are not tried; start them at it (`max(1, words - 1)` → `words`) → one word
    /// for it is not tried → RED.
    @Test
    func aMultiWordTermHeardAsOneWordAndAsThreeWordsIsFound() {
        #expect(Self.found("note openai here", ["Open AI"]) == ["Open AI<-openai"])
        #expect(Self.found("we use oh pea nai daily", ["Open AI"]) == ["Open AI<-oh pea nai"])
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

    /// Two spaces between the written words must not hide the written occurrence: the occurrences
    /// are read in the whitespace-collapsed transcript. Quotes around the written term are no part of
    /// a word.
    /// Stated sensitivity: drop the second half of `isTerm` (`$0.encloses(bounds)`) → the first `Open`
    /// is read as Open AI → RED. Start a token's offset at its piece's start, before the leading
    /// punctuation → the offsets of `Open` in `"Open AI"` begin at the quote, `Open` no longer lies
    /// inside the written occurrence and is read as Open AI → RED.
    @Test
    func aPieceOfTheTermWrittenRightDrawsNoCandidateButTheSameWordElsewhereDoes() {
        #expect(Self.found("We use Open  AI, not open", ["Open AI"]) == ["Open AI<-open"])
        #expect(Self.found("We use \"Open AI\" daily", ["Open AI"]).isEmpty)
    }

    /// `open` and `си ай си` are close enough to be found alone, and the whole runs differ in no letter.
    /// Stated sensitivity: keep the run with the fewest words → a piece is kept in place of the whole → RED.
    @Test
    func ofOverlappingWindowsTheClosestIsKept() {
        #expect(Self.found("see open a i now", ["Open AI"]) == ["Open AI<-open a i"])
        #expect(Self.found("настрой си ай си ди сегодня", ["CI/CD"], pronunciation: "si aɪ si di") == ["CI/CD<-си ай си ди"])
    }

    /// `ta ta` and the next `ta ta` overlap, and neither `ta` alone sounds like Tata.
    /// Stated sensitivity: walk the starts of a size from the last down → the second pair is kept
    /// and the range starts at the second word → RED.
    @Test
    func ofOverlappingWindowsOfOneSizeTheEarlierIsKept() {
        let raw = "ta ta ta"
        let found = SoundAlikeSearch.candidates(inRaw: raw, terms: [Term(term: "Tata", expansion: nil, weight: 1)])

        #expect(found.count == 1)
        #expect(found.first?.range.lowerBound == raw.startIndex)
        #expect(found.first.map { String(raw[$0.range]) } == "ta ta")
    }

    /// The Devanagari word before `Claude` ends in a vowel sign that joins the letter before it, so
    /// its scalar count is one more than its character count.
    /// Stated sensitivity: key a token by its folded text instead of its transliteration (drop
    /// `latinFold` from `soundKey`) → neither script is read → RED. Cut a token's edge at the last
    /// letter without its mark (the Devanagari vowel sign `े` is a mark of the letter before it) →
    /// the range stops short → RED. Count the offsets in `Character`s instead of Unicode scalars →
    /// the offsets of `Claude` in `हमने Claude चलाया` are one short, it no longer matches the written
    /// occurrence and is read as Claude → RED.
    @Test
    func aLatinTermHeardInCyrillicAndInDevanagariIsFound() {
        #expect(Self.found("мы запустили куберне тес вчера", ["Kubernetes"]) == ["Kubernetes<-куберне тес"])
        #expect(Self.found("हमने क्लोडे। और", ["Claude"]) == ["Claude<-क्लोडे"])
        #expect(Self.found("हमने Claude चलाया", ["Claude"]).isEmpty)
    }

    /// An emoji between the words is no letter, so it adds no script to the window.
    /// Stated sensitivity: drop the first half of `applyScriptRule` (the `windowScripts != ["LATIN"]`
    /// filter) → the Latin `git` is read as `гит` → RED. Count marks as letters again (add the three
    /// mark categories to `letterCategories`) → the variation selector of `❤️` gives the window the
    /// script `VARIATION`, and `git ❤️ hub` is read as `гитхаб` → RED.
    @Test
    func aLatinWordIsNoSpellingOfATermWithOtherLetters() {
        #expect(Self.found("push to git now", ["гит"]).isEmpty)
        #expect(Self.found("push to git ❤️ hub now", ["гитхаб"]).isEmpty)
    }

    /// Stated sensitivity: drop the rival test of the second half (keep a candidate whatever overlaps
    /// it) → `Git` is kept beside `Гит` → RED. Drop a candidate whose term is outside its window's
    /// script whatever overlaps it → the lone `Git<-гид` goes → RED.
    @Test
    func aWordThatReadsAsATermOfItsOwnScriptKeepsOnlyThatTerm() {
        #expect(Self.found("он написал гид", ["Git", "Гит"]) == ["Гит<-гид"])
        #expect(Self.found("он написал гид", ["Git"]) == ["Git<-гид"])
    }

    /// Stated sensitivity: drop `.otherLetter` from `letterCategories` → Hangul letters have no
    /// script, the rival test fails and both terms are kept → RED.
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
        #expect(Self.found("kid", ["Kit", "Kite"]) == ["Kit<-kid", "Kite<-kid"])
        #expect(Self.found("kid", ["Kite", "Kit"]) == ["Kite<-kid", "Kit<-kid"])
    }
}
