import Testing

@testable import SlovoCore

// Pins the bundled example folder: that it parses at all, that it carries the
// language-verified content the prompts rely on, that every style has the same
// shape, and that the translation side is keyed by language CODE. The files in
// the repo are the source of truth; these tests are what turns "resource missing
// / malformed / silently emptied" from a runtime degradation into a red CI.
@Suite("Prompt example catalog")
struct PromptExampleCatalogTests {
    /// Stated sensitivity: dropping an example or reordering the head of the set
    /// (the canonical mic-check must stay first) reddens; the count pins silent
    /// truncation by a parser change.
    @Test
    func cleanupSetCarriesTheVerifiedExamples() {
        let cleanup = PromptExampleCatalog.bundled.cleanup[.casual] ?? []
        #expect(cleanup.count == 30)
        #expect(cleanup.first?.transcript == "1, 2, 3, проверяем 1, 2, 3.")
        #expect(cleanup.contains(PromptExample(
            transcript: "Отправь отчёт в пятницу, нет, стой лучше в четверг.",
            output: "Отправь отчёт в четверг."
        )), "the self-correction exemplar must survive")
        #expect(cleanup.contains(PromptExample(
            transcript: "Запусти Swift Test и открой Pull Request.",
            output: "Запусти swift test и открой pull request."
        )), "the verbatim-lowercase command exemplar must survive")
        #expect(cleanup.contains(PromptExample(
            transcript: "Созвон перенесли на пятнадцать тридцать.",
            output: "Созвон перенесли на 15:30."
        )), "the number-normalization exemplar must survive")
        #expect(cleanup.contains(PromptExample(
            transcript: "Запиши формулу x равно y в квадрате плюс 1.",
            output: "Запиши формулу: x = y² + 1."
        )), "the formula-with-lead-in exemplar must survive")
        // The tail examples are load-bearing via recency bias (the XML declares
        // them traps), so their ORDER is pinned, not just membership: a silent
        // mid-list shuffle that demotes a trap from the recency window reddens.
        // The final recency slots belong to the long instruction-shaped briefs —
        // the genre behind the production incident; the translate trap sits third-from-last.
        #expect(cleanup.suffix(4).map(\.output) == [
            "Добавь unit test для HTTP client.",
            "Переведи release notes на английский и запушь PR в GitHub.",
            "Помоги мне сформулировать на английском название и описание для тикета. Я хочу сделать агентскую систему, "
                + "которая следит за новыми тикетами по label или JQL и проверяет, что они заполнены по шаблонам из Confluence: "
                + "для бага это steps to reproduce, а для improvement и task — Definition of Done. Шаблоны команда готовит вручную.",
            "Can you help me draft an email to my landlord? The heating has been broken since Monday, "
                + "and I already called the building manager twice, and if it is not fixed by Friday, "
                + "I will have to withhold part of the rent.",
        ], "tail order drifted")
        #expect(cleanup.contains(PromptExample(
            transcript: "How do I roll back the last migration?",
            output: "How do I roll back the last migration?"
        )), "the bare-question trap must survive")
        #expect(cleanup.contains(PromptExample(
            transcript: "Я запушил фикс в feature branch, но code review ещё не прошёл.",
            output: "Я запушил фикс в feature branch, но code review ещё не прошёл."
        )), "the code-switch trap must survive")
    }

    /// The shared set is language-neutral notation rendered in both modes for
    /// every target. Stated sensitivity: dropping the section, an example, or
    /// mutating an output (e.g. adding a terminal period to a bare formula,
    /// capitalizing a variable) reddens on the exact-pair pins.
    @Test
    func sharedSetCarriesTheLanguageNeutralFormulaExemplars() {
        let shared = PromptExampleCatalog.bundled.shared
        #expect(shared.count == 4)
        #expect(shared.contains(PromptExample(
            transcript: "c equals a squared plus b squared",
            output: "c = a² + b²"
        )), "the bare-formula exemplar (no terminal period, no capitalization) must survive")
        #expect(shared.contains(PromptExample(
            transcript: "логарифм по основанию 2 от 3",
            output: "log₂(3)"
        )), "the logarithm-base exemplar must survive")
        #expect(shared.contains(PromptExample(
            transcript: "2x в квадрате равно y в квадрате минус y факториал",
            output: "2x² = y² − y!"
        )), "the factorial/power exemplar must survive")
        #expect(shared.contains(PromptExample(
            transcript: "y равно квадратный корень из x",
            output: "y = √x"
        )), "the square-root exemplar must survive")
    }

    /// The verified language core: every code here shipped only after independent
    /// language verification, and every style carries all of them. Stated sensitivity:
    /// adding an unverified target, dropping a verified one, keying by display name,
    /// or a target missing from one style's set reddens; so does a file that loses
    /// one style element (its example drops from that style only, so the count
    /// differs from casual's).
    @Test
    func everyStyleCarriesTheSameCleanupCountAndTargetCodes() {
        let catalog = PromptExampleCatalog.bundled
        func codes(_ style: WritingStyle) -> Set<String> {
            Set(catalog.translation.filter { $0.value[style]?.isEmpty == false }.keys)
        }
        #expect(codes(.casual) == ["en", "ru", "es", "de", "fr", "pl", "uk", "fi", "zh", "ja", "hi", "ar", "ko", "sr"])
        #expect(catalog.translation["en"]?[.casual]?.count == 4,
                "the primary en target carries the full behavioral set")
        for style in WritingStyle.allCases {
            #expect(catalog.cleanup[style]?.count == 30, "\(style) cleanup set")
            #expect(codes(style) == codes(.casual), "\(style) target codes")
            for code in codes(.casual) {
                #expect(catalog.translation[code]?[style]?.count == catalog.translation[code]?[.casual]?.count,
                        "\(style) \(code) set size")
            }
        }
    }

    /// Each style reads its own element of the file. Stated sensitivity: reading every
    /// style from the casual (or any one) element reddens, since the first cleanup
    /// example ends with a full stop only in casual and formal, and the sixth differs
    /// in wording between formal and casual.
    @Test
    func eachStyleReadsItsOwnTextFromTheFiles() {
        let cleanup = PromptExampleCatalog.bundled.cleanup
        #expect(cleanup[.casual]?.first?.output == "1, 2, 3, проверяем, 1, 2, 3.")
        #expect(cleanup[.chat]?.first?.output == "1, 2, 3, проверяем, 1, 2, 3")
        #expect(cleanup[.casual]?[5].output == "По плану мы сначала обновляем зависимости. Потом гоняем тесты, и если всё зелёное, выкатываем на прод.")
        #expect(cleanup[.formal]?[5].output == "По плану мы сначала обновляем зависимости. Потом запускаем тесты, и если всё успешно, выпускаем в продакшен.")
    }

    /// Stated sensitivity: a catalog that picks the set without the style (always casual), drops
    /// the shared examples, or puts them after the set reddens; so does a translate prompt that
    /// reads the plain set instead of the target's.
    @Test
    func eachStyleRendersOnlyItsOwnExamples() {
        func marker(_ name: String) -> PromptExample {
            PromptExample(transcript: "t-\(name)", output: "o-\(name)")
        }
        let shared = marker("shared")
        let catalog = PromptExampleCatalog(
            shared: [shared],
            cleanup: Dictionary(uniqueKeysWithValues: WritingStyle.allCases.map { ($0, [marker("cleanup-\($0.rawValue)")]) }),
            translation: ["en": Dictionary(uniqueKeysWithValues: WritingStyle.allCases.map { ($0, [marker("en-\($0.rawValue)")]) })]
        )
        for style in WritingStyle.allCases {
            #expect(catalog.examples(style: style, target: nil) == [shared, marker("cleanup-\(style.rawValue)")])
            #expect(catalog.examples(style: style, target: "en") == [shared, marker("en-\(style.rawValue)")])
            let plain = PromptBuilder(examples: catalog).buildPrompt(
                raw: "hello", config: CleanupConfig(writingStyle: style), context: PersonalizationContext(vocabulary: [])
            ).systemText
            let translate = PromptBuilder(examples: catalog).buildPrompt(
                raw: "hello",
                config: CleanupConfig(writingStyle: style, translationTargetLanguage: Language(rawValue: "en"), translate: true),
                context: PersonalizationContext(vocabulary: [])
            ).systemText
            for (text, own) in [(plain, "cleanup"), (translate, "en")] {
                #expect(text.contains("<output>o-shared</output>"))
                #expect(text.contains("<output>o-\(own)-\(style.rawValue)</output>"))
                for other in WritingStyle.allCases where other != style {
                    #expect(!text.contains("o-cleanup-\(other.rawValue)<") && !text.contains("o-en-\(other.rawValue)<"))
                }
            }
            #expect(!plain.contains("o-en-"), "plain mode renders no target set")
            #expect(!translate.contains("o-cleanup-"), "translate mode renders no plain set")
        }
    }

    /// A target without a set of its own gets the shared examples and nothing from the plain set.
    /// Stated sensitivity: falling back to the plain set (or another target's) for an absent code reddens.
    @Test
    func aTargetWithoutItsOwnSetRendersOnlyTheSharedExamples() {
        let shared = PromptExample(transcript: "t-shared", output: "o-shared")
        let catalog = PromptExampleCatalog(
            shared: [shared],
            cleanup: [.casual: [PromptExample(transcript: "t-plain", output: "o-plain")]],
            translation: ["en": [.casual: [PromptExample(transcript: "t-en", output: "o-en")]]]
        )
        #expect(catalog.examples(style: .casual, target: "xx") == [shared])
        #expect(catalog.examples(style: .chat, target: "en") == [shared], "a style with no set for a known target")
    }

    /// Stated sensitivity: swapping transcript/output tags in the parser, or
    /// losing non-Latin text in transit, reddens on this exact pair.
    @Test
    func parserPreservesTranscriptOutputPairing() {
        let english = PromptExampleCatalog.bundled.translation["en"]?[.casual]
        let question = english?.first { $0.transcript.hasPrefix("Какой сейчас статус") }
        #expect(question?.output == "What's the current status of the authorization bug? Can you take a look at the logs?")
    }
}
