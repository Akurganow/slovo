import Foundation
import Testing

import SlovoCore

@Suite("Cleanup prompt builder")
struct PromptBuilderTests {
    private static func term(_ name: String, weight: Int, expansion: String? = nil) -> Term {
        Term(term: name, expansion: expansion, lang: .en, weight: weight)
    }

    private static func plainUserText(style: WritingStyle = .casual, vocabulary: [Term] = []) -> String {
        PromptBuilder().buildPrompt(
            raw: "hello",
            config: CleanupConfig(writingStyle: style),
            context: PersonalizationContext(vocabulary: vocabulary)
        ).userText
    }

    /// The deadline follows the raw transcript alone: the vocabulary block adds input, not output.
    /// Stated sensitivity: computing it from the user message, which holds the vocabulary block
    /// and the transcript tags, makes it exceed the transcript's own deadline -> RED.
    @Test
    func deadlineIsThatOfTheRawTranscriptAloneWithAVocabularyPresent() {
        let raw = String(repeating: "word ", count: 400)

        let prompt = PromptBuilder().buildPrompt(
            raw: raw,
            config: CleanupConfig(writingStyle: .casual),
            context: PersonalizationContext(vocabulary: (0..<30).map { Self.term("term-\($0)", weight: $0) })
        )

        #expect(prompt.userText.utf8.count > raw.utf8.count)
        #expect(prompt.deadline == CleanupDefaults.deadline(forTranscript: raw))
    }

    /// Terms are listed weight-descending, whatever order the context arrives in — the
    /// model reads the head as the most important spellings.
    /// Stated sensitivity: drop or reverse the weight sort → the rendered list stops
    /// being `w9, w7, w5, w3, w1` → RED.
    @Test
    func rendersVocabularyByWeightDescending() {
        let userText = Self.plainUserText(vocabulary: [
            Self.term("w5", weight: 5),
            Self.term("w3", weight: 3),
            Self.term("w9", weight: 9),
            Self.term("w1", weight: 1),
            Self.term("w7", weight: 7),
        ])

        #expect(userText.contains("in parentheses where known: w9, w7, w5, w3, w1"))
    }

    /// The cleanup prompt carries the WHOLE vocabulary — there is no term budget to
    /// spend, only the tokens it adds to each request. 60 terms is more than the
    /// retired 50-term cap and more than any plausible round-number cap, so a silently
    /// reintroduced one cannot hide here. Names are zero-padded so that no term is a
    /// substring of another: unpadded, "term-6" would be found inside "term-60" and a
    /// cap keeping only the head could pass.
    /// Stated sensitivity: reintroduce `.prefix(50)` → exactly 10 terms stop rendering
    /// (term-051…term-060) → RED; `.prefix(25)` drops 35, `.prefix(10)` drops 50 → RED.
    /// Weight 1 throughout is deliberate: the order is then purely term-driven, so the
    /// padded names make the surviving set an exact, readable prefix.
    @Test
    func rendersEveryTermWithNoCap() {
        let names = (1...60).map { String(format: "term-%03d", $0) }
        let vocabulary = names.map { Self.term($0, weight: 1) }

        let userText = Self.plainUserText(vocabulary: vocabulary)

        let missing = names.filter { !userText.contains($0) }
        #expect(missing.isEmpty, "all 60 terms must render; missing \(missing.count): \(missing)")
    }

    /// Equal weights must not leave the rendered order to `sorted`'s unspecified tie
    /// behavior: a reshuffle would change the user message between dictations with the
    /// same vocabulary, and the benchmark's prompt digest with it. This pins THIS side's own
    /// ordering — the store's SQL ORDER BY is a separate decision under a separate
    /// collation, and the two are deliberately not compared. `Bravo` makes the tie
    /// case-sensitive: `Bravo`/`bravo` differ only in one byte, the case an
    /// equality-reporting comparator would leave free to swap.
    /// Stated sensitivity: drop the scalar tie-break (leaving `$0.weight > $1.weight`)
    /// → Swift's sort leaves the tie group in arrival order and the list renders
    /// `zulu, delta, charlie, bravo, alpha, Bravo` → RED.
    @Test
    func equalWeightTermsRenderInTermOrder() {
        let userText = Self.plainUserText(vocabulary: [
            Self.term("delta", weight: 4),
            Self.term("charlie", weight: 4),
            Self.term("zulu", weight: 9),
            Self.term("bravo", weight: 4),
            Self.term("alpha", weight: 4),
            Self.term("Bravo", weight: 4),
        ])

        #expect(userText.contains("in parentheses where known: zulu, Bravo, alpha, bravo, charlie, delta"))
    }

    /// A kept term travels with the expansion the user recorded — the only production
    /// consumer of `Term.expansion` in the cleanup prompt; a term without a usable one
    /// stays bare rather than trailing empty parentheses. The header must announce the
    /// parenthetical as a recorded meaning, or the model reads it as text to emit.
    /// Stated sensitivity: revert the vocabulary mapping to `\.term` (expansions
    /// dropped), drop the empty-expansion guard (`PTT ()` rendered), or drop the
    /// "recorded meaning in parentheses" framing from the header → RED.
    @Test
    func vocabularyEntriesCarryTheRecordedExpansion() {
        let userText = Self.plainUserText(vocabulary: [
            Self.term("RCV", weight: 9, expansion: "RingCentral Video / RingCentral Meet"),
            Self.term("PTT", weight: 7, expansion: ""),
            Self.term("Slovo", weight: 5),
        ])

        #expect(userText.contains(
            "Correct spellings of the speaker's terms, each with its recorded meaning in parentheses where known: "
                + "RCV (RingCentral Video / RingCentral Meet), PTT, Slovo"
        ))
    }

    /// Both halves of an entry are trimmed, and a row whose term is only whitespace is
    /// skipped outright rather than listing a blank entry. The blank row carries an
    /// expansion on purpose: without the skip it would render as " (Push To Talk)",
    /// which the empty-entry filter alone would not catch.
    /// Stated sensitivity: drop the term trim ("  RCV   (…)"), drop the expansion trim
    /// ("RCV (  RingCentral Video  )"), drop the blank-term skip ("…),  (Push To Talk),
    /// Slovo"), or drop the empty-entry filter ("…), , Slovo") → RED.
    @Test
    func vocabularyEntriesAreTrimmedAndBlankTermsSkipped() {
        let userText = Self.plainUserText(vocabulary: [
            Self.term("  RCV  ", weight: 9, expansion: "  RingCentral Video  "),
            Self.term("   ", weight: 7, expansion: "Push To Talk"),
            Self.term("Slovo", weight: 5),
        ])

        #expect(userText.contains("in parentheses where known: RCV (RingCentral Video), Slovo"))
    }

    /// A speaker with no vocabulary must never be told to correct toward an empty list,
    /// so every line of the block — not just its tag — has to be absent.
    /// Stated sensitivity: emit the vocabulary block unconditionally, or emit any one
    /// of its six lines into the user message without it → RED.
    @Test
    func noVocabularyBlockWhenVocabularyEmpty() {
        let userText = Self.plainUserText()

        #expect(!userText.contains("<vocabulary>"))
        #expect(!userText.contains("Correct spellings of the speaker's terms"))
        #expect(!userText.contains("Preserve these terms verbatim wherever the transcript already spells them correctly."))
        #expect(!userText.contains("replace it with the spelling given here"))
        #expect(!userText.contains("An ordinary word in its everyday sense"))
        #expect(!userText.contains(PromptBuilderFixtures.parentheticalGuardLine))
        #expect(!userText.contains("Never introduce a term from this list that the speaker did not say."))
    }

    /// Stated sensitivity: hard-coding a provider model in the prompt builder
    /// makes custom OpenRouter model selection ineffective.
    @Test
    func promptModelComesFromCleanupConfig() {
        let prompt = PromptBuilder().buildPrompt(
            raw: "hello",
            config: CleanupConfig(model: "custom/provider-model", writingStyle: .formal),
            context: PersonalizationContext(vocabulary: [])
        )

        #expect(prompt.model == "custom/provider-model")
    }

    /// Stated sensitivity: send the input without its `<transcript>` wrapper, or
    /// drop the short-dictation example or let its output echo the raw input → RED.
    @Test
    func shortDictationInputIsWrappedAndTaughtByAnExample() {
        let raw = "1 2 3 проверяем 1 2 3"
        let prompt = PromptBuilder().buildPrompt(
            raw: raw,
            config: CleanupConfig(writingStyle: .casual),
            context: PersonalizationContext(vocabulary: [])
        )
        let systemText = prompt.systemText

        #expect(prompt.userText == "<transcript>\(raw)</transcript>",
                "real input must match the few-shot <transcript> format byte-for-byte")
        #expect(systemText.contains("<output>1, 2, 3, проверяем, 1, 2, 3.</output>"))
        #expect(!systemText.contains("<output>\(raw)</output>"))
    }

    /// The filler and run-on rules are pinned by the plain golden; this pins the two
    /// examples that teach them on Russian input.
    /// Stated sensitivity: removing the translate-trap example or the
    /// anti-compression example → RED.
    @Test
    func promptCarriesTranslateTrapAndAntiCompressionExamples() {
        let prompt = PromptBuilder().buildPrompt(
            raw: "короче я сейчас попробую поговорить подольше ну чтобы проверить как работает cleanup",
            config: CleanupConfig(writingStyle: .casual),
            context: PersonalizationContext(vocabulary: [])
        )
        let systemText = prompt.systemText

        #expect(systemText.contains("<output>Переведи release notes на английский и запушь PR в GitHub.</output>"))
        // The anti-compression exemplar: a long complex sentence preserved whole.
        #expect(systemText.contains("что было решено, а что просто обсуждалось.</output>"))
    }

    /// Stated sensitivity: appending the advisory block unconditionally makes this
    /// no-hints (no locale, no collision) case go red.
    @Test
    func noAdvisoryBlockWhenHintsEmpty() {
        let prompt = PromptBuilder().buildPrompt(
            raw: "hello",
            config: CleanupConfig(writingStyle: .casual),
            context: PersonalizationContext(vocabulary: []),
            hints: CleanupHints()
        )
        let userText = prompt.userText

        #expect(!userText.contains("Advisory context"))
    }

    private static let advisoryHeader = [
        "Advisory context: it may be wrong, so use it only if it helps, and never force it.",
        "It informs the cleanup and asks nothing.",
        "The output is still only the processed text.",
    ].joined(separator: "\n")

    private static func collisionLine(word: String, term: String) -> String {
        "The transcript's word \"\(word)\" shares its letters with the listed term \(term); "
            + "keep it as transcribed unless the sentence uses it as the name \(term)."
    }

    private static func soundAlikeLine(words: String, term: String) -> String {
        "The transcript contains \"\(words)\", which sounds like the listed term \(term); "
            + "write \(term) where the sentence uses it as that term, "
            + "and read it as the ordinary word where the sentence uses it in its everyday sense."
    }

    private static func prompt(
        raw: String,
        terms: [String],
        hints: CleanupHints = CleanupHints(),
        config: CleanupConfig = CleanupConfig(writingStyle: .casual)
    ) -> CleanupPrompt {
        PromptBuilder().buildPrompt(
            raw: raw,
            config: config,
            context: PersonalizationContext(vocabulary: terms.enumerated().map { index, term in
                Term(term: term, expansion: nil, lang: .en, weight: 100 - index)
            }),
            hints: hints
        )
    }

    /// The advisory block of the user message: the one of its blank-line-separated blocks that
    /// opens with the advisory tag. Nil when the user message has none.
    private static func advisory(of prompt: CleanupPrompt) -> String? {
        prompt.userText.components(separatedBy: "\n\n").first { $0.hasPrefix("<advisory>") }
    }

    /// Stated sensitivity: drop the collision lines, emit them for a word the term
    /// does not match, list them in vocabulary order instead of transcript order, or
    /// leave the header off an advisory that has no hints → RED.
    @Test
    func everydayWordsThatOnlyShareLettersWithTermsGetOneLineEachInTranscriptOrder() {
        let prompt = Self.prompt(
            raw: "We booked two rooms. A cop stopped us, and the ads were everywhere.",
            terms: ["ADS", "COP", "GitHub", "Rooms"]
        )

        #expect(Self.advisory(of: prompt) == [
            "<advisory>",
            Self.advisoryHeader,
            Self.collisionLine(word: "rooms", term: "Rooms"),
            Self.collisionLine(word: "cop", term: "COP"),
            Self.collisionLine(word: "ads", term: "ADS"),
            "</advisory>",
        ].joined(separator: "\n"))
    }

    /// Stated sensitivity: report a term the transcript also holds as listed, repeat
    /// the line for a term listed twice, or order a term by a later occurrence than its
    /// first → RED.
    @Test
    func aTermWrittenAsListedGivesNoLineAndATermListedTwiceGivesOne() {
        let exact = Self.prompt(raw: "COP and cop again", terms: ["COP"])
        #expect(Self.advisory(of: exact) == nil)

        let repeated = Self.prompt(raw: "cop and cop again", terms: ["COP", "COP"])
        #expect(Self.advisory(of: repeated) == [
            "<advisory>",
            Self.advisoryHeader,
            Self.collisionLine(word: "cop", term: "COP"),
            "</advisory>",
        ].joined(separator: "\n"))

        let reordered = Self.prompt(raw: "cop, then ads, then cop again", terms: ["COP", "ADS"])
        #expect(Self.advisory(of: reordered) == [
            "<advisory>",
            Self.advisoryHeader,
            Self.collisionLine(word: "cop", term: "COP"),
            Self.collisionLine(word: "ads", term: "ADS"),
            "</advisory>",
        ].joined(separator: "\n"))
    }

    /// A term written right, with an ending or a neighbour, is no sound-alike either.
    /// Stated sensitivity: emit the advisory whenever the vocabulary is non-empty
    /// instead of only when a word collides or sounds like a term, or read `gite` as another
    /// word for Git → RED.
    @Test
    func noCollisionAndNoHintsGivesNoAdvisoryBlock() {
        let prompt = Self.prompt(raw: "We booked a table at COP.", terms: ["ADS", "COP"])

        #expect(prompt.userText.hasPrefix("<vocabulary>\n"))
        #expect(Self.advisory(of: prompt) == nil)
        #expect(Self.advisory(of: Self.prompt(raw: "I use Git a lot, gite too", terms: ["Git"])) == nil)
    }

    /// Stated sensitivity: ignore the term's own spacing or punctuation, or skip
    /// multi-word terms → RED.
    @Test
    func multiWordAndPunctuatedTermsCollideOnlyAtWordBoundariesInAnotherCase() {
        let prompt = Self.prompt(raw: "we use open  ai and Node.JS", terms: ["Open AI", "node.js"])

        #expect(Self.advisory(of: prompt) == [
            "<advisory>",
            Self.advisoryHeader,
            Self.collisionLine(word: "open ai", term: "Open AI"),
            Self.collisionLine(word: "node.js", term: "node.js"),
            "</advisory>",
        ].joined(separator: "\n"))

        let exact = Self.prompt(raw: "we use Open AI and node.js", terms: ["Open AI", "node.js"])
        #expect(Self.advisory(of: exact) == nil)
    }

    /// A dictation with a keyboard language AND a colliding word carries both in one
    /// advisory block: the header, the four keyboard-language lines, then the collision
    /// line.
    /// Stated sensitivity: delete the locale branch of `advisoryBlock`, drop
    /// `collisionLines` from its join, or put the collision lines before the hint
    /// lines → RED.
    @Test
    func collisionLinesFollowTheHintLines() {
        let prompt = Self.prompt(raw: "the ads", terms: ["ADS"], hints: CleanupHints(inputLocale: "ru"))

        #expect(Self.advisory(of: prompt) == [
            "<advisory>",
            Self.advisoryHeader,
            "Keyboard input language at dictation time: Russian (ru).",
            "Treat Russian as the most likely language of this dictation.",
            "If a short or ambiguous transcript reads like a mistranscription into a similar-sounding language, "
                + "prefer reading it as Russian.",
            "This is a prior: genuine code-switching and words the speaker clearly dictated in another language "
                + "stay as dictated.",
            Self.collisionLine(word: "ads", term: "ADS"),
            "</advisory>",
        ].joined(separator: "\n"))
    }

    /// The line of a sound-alike word reads as specified, after the keyboard-language lines.
    /// The words keep the transcript's letter case and lose its doubled space.
    /// Stated sensitivity: change a word of the line, fold the words to lower case, or leave their
    /// whitespace as the transcript has it → RED.
    @Test
    func aSoundAlikeLineFollowsTheHintLines() {
        let prompt = Self.prompt(raw: "we use Cuber  netties", terms: ["Kubernetes"], hints: CleanupHints(inputLocale: "ru"))

        #expect(Self.advisory(of: prompt) == [
            "<advisory>",
            Self.advisoryHeader,
            "Keyboard input language at dictation time: Russian (ru).",
            "Treat Russian as the most likely language of this dictation.",
            "If a short or ambiguous transcript reads like a mistranscription into a similar-sounding language, "
                + "prefer reading it as Russian.",
            "This is a prior: genuine code-switching and words the speaker clearly dictated in another language "
                + "stay as dictated.",
            Self.soundAlikeLine(words: "Cuber netties", term: "Kubernetes"),
            "</advisory>",
        ].joined(separator: "\n"))
    }

    /// A sound-alike line alone, with no keyboard language, opens the advisory block.
    /// Stated sensitivity: open the block only for a locale or a collision line → RED.
    @Test
    func aSoundAlikeLineAloneOpensTheAdvisoryBlock() {
        let prompt = Self.prompt(raw: "we use kubernetis", terms: ["Kubernetes"])

        #expect(Self.advisory(of: prompt) == [
            "<advisory>",
            Self.advisoryHeader,
            Self.soundAlikeLine(words: "kubernetis", term: "Kubernetes"),
            "</advisory>",
        ].joined(separator: "\n"))
    }

    /// The sound-alike word comes first in the transcript, so only the block order puts the
    /// collision line before it.
    /// Stated sensitivity: join the sound-alike lines before the collision lines → RED.
    @Test
    func collisionLinesPrecedeSoundAlikeLines() {
        let prompt = Self.prompt(raw: "kubernetis and the ads", terms: ["Kubernetes", "ADS"])

        #expect(Self.advisory(of: prompt) == [
            "<advisory>",
            Self.advisoryHeader,
            Self.collisionLine(word: "ads", term: "ADS"),
            Self.soundAlikeLine(words: "kubernetis", term: "Kubernetes"),
            "</advisory>",
        ].joined(separator: "\n"))
    }

    /// Stated sensitivity: list the lines in the order of the vocabulary, or drop the repeat check
    /// of `soundAlikeLines` (the second `claud` adds its line again) → RED.
    @Test
    func soundAlikeLinesFollowTheTranscriptAndARepeatedWordGivesOne() {
        let prompt = Self.prompt(raw: "claud ran kubernetis, then claud again", terms: ["Kubernetes", "Claude"])

        #expect(Self.advisory(of: prompt) == [
            "<advisory>",
            Self.advisoryHeader,
            Self.soundAlikeLine(words: "claud", term: "Claude"),
            Self.soundAlikeLine(words: "kubernetis", term: "Kubernetes"),
            "</advisory>",
        ].joined(separator: "\n"))
    }

    /// Stated sensitivity: build the sound-alike lines only for a plain dictation → RED.
    @Test
    func aTranslateRequestCarriesTheSameLine() {
        let prompt = Self.prompt(
            raw: "we use kubernetis",
            terms: ["Kubernetes"],
            config: CleanupConfig(writingStyle: .casual, translationTargetLanguage: Language(rawValue: "de"), translate: true)
        )

        #expect(Self.advisory(of: prompt) == [
            "<advisory>",
            Self.advisoryHeader,
            Self.soundAlikeLine(words: "kubernetis", term: "Kubernetes"),
            "</advisory>",
        ].joined(separator: "\n"))
    }

    /// Stated sensitivity: the existing 3-arg overload must keep producing NO
    /// advisory block, so old callers are unchanged; adding a block there turns red.
    @Test
    func threeArgOverloadEmitsNoAdvisoryBlock() {
        let prompt = PromptBuilder().buildPrompt(
            raw: "hello",
            config: CleanupConfig(writingStyle: .casual),
            context: PersonalizationContext(vocabulary: [])
        )

        #expect(!prompt.userText.contains("Advisory context"))
    }

    /// The advisory in the user message names the standard language, not the catalogue's synonym
    /// ("Moldovan" for ro), and a translate target names its script where a language has two.
    /// Stated sensitivity: resolve the advisory language through the catalogue's displayName →
    /// "Moldovan (ro)" and the Romanian expectation reddens; drop the "Cyrillic" qualifier → RED;
    /// drop "ht", "lb" or "pa" from the standard names, drop "pa" from the script names, or look up
    /// the standard names before the script names → RED.
    @Test
    func standardLanguageNamesReachTheAdvisoryAndTheTranslateTarget() {
        let advisory = PromptBuilder().buildPrompt(
            raw: "hello",
            config: CleanupConfig(writingStyle: .casual),
            context: PersonalizationContext(vocabulary: []),
            hints: CleanupHints(inputLocale: "ro")
        ).userText
        #expect(advisory.contains("Keyboard input language at dictation time: Romanian (ro)."))
        #expect(!advisory.contains("Moldovan"))

        let serbian = PromptBuilder().buildPrompt(
            raw: "hello",
            config: CleanupConfig(writingStyle: .casual, translationTargetLanguage: Language(rawValue: "sr"), translate: true),
            context: PersonalizationContext(vocabulary: [])
        ).systemText
        #expect(serbian.contains("Translate the transcript into Serbian (Cyrillic script) and remove dictation artifacts"))

        for (code, name) in [("ht", "Haitian Creole"), ("lb", "Luxembourgish"), ("pa", "Punjabi")] {
            let advisory = PromptBuilder().buildPrompt(
                raw: "hello",
                config: CleanupConfig(writingStyle: .casual),
                context: PersonalizationContext(vocabulary: []),
                hints: CleanupHints(inputLocale: code)
            ).userText
            #expect(advisory.contains("Keyboard input language at dictation time: \(name) (\(code))."))
        }
        let punjabi = PromptBuilder().buildPrompt(
            raw: "hello",
            config: CleanupConfig(writingStyle: .casual, translationTargetLanguage: Language(rawValue: "pa"), translate: true),
            context: PersonalizationContext(vocabulary: [])
        ).systemText
        #expect(punjabi.contains("Translate the transcript into Punjabi (Gurmukhi script) and remove dictation artifacts"))
    }
}
