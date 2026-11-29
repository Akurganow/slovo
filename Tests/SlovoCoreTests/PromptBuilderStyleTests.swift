import Testing

import SlovoCore

@Suite("Cleanup prompt style piece")
struct PromptBuilderStyleTests {
    private static func plainSystemText(style: WritingStyle) -> String {
        PromptBuilder().buildPrompt(
            raw: "hello",
            config: CleanupConfig(writingStyle: style),
            context: PersonalizationContext(vocabulary: [])
        ).systemText
    }

    /// The style piece is one text per style for both modes: its register, which each mode's directive
    /// names (the transcript back in the style's register, not a rewrite), and its rule lines. Chat
    /// repeats Casual's two register lines under its own label, then adds its form lines.
    /// Stated sensitivity: drop the rules from translate mode (or give them their own wording), return
    /// no lines for the formal style, drop the register from either directive, revert the plain directive
    /// to "Rewrite the transcript into \(style).", change one word of a style's lines, or let Chat's
    /// register lines differ from Casual's → that style's expectation reddens.
    @Test(arguments: WritingStyle.allCases)
    func bothModesCarryTheSameStylePiece(style: WritingStyle) {
        let casualLines = [
            "Casual style: keep the speaker's own register in the output language, however formal or casual it is; "
                + "make no word more formal.",
            "Contractions, everyday and slang words, and spoken grammar stay as casual as the speaker said them; "
                + "a filler still goes.",
            "Beyond dictation artifacts and the written forms the rules below ask for, change nothing.",
            "Restore the punctuation dictation leaves out, and start each sentence with a capital letter where the script has one "
                + "(релиз собран тесты зелёные → Релиз собран. Тесты зелёные.).",
            "The examples show this style.",
        ]
        let formalLines = [
            "Formal style: write in a neutral, standard written register.",
            "Write an informal contraction out in full (don't → do not, gibt's → gibt es, I'm gonna → I am going to); "
                + "a contraction the language requires stays (zum, im, t').",
            "Use a neutral word of the same meaning for a slang or colloquial word (комп → компьютер, глянь → посмотри, "
                + "по-быстрому → быстро, kinda → somewhat, это всё фигня → это всё ерунда, "
                + "с билдом какая-то фигня → с билдом какая-то проблема).",
            "A technical term is not slang, even a casual-sounding one (баг, фича, деплой, запушь, выкатить, прод, merge, PR): "
                + "never swap it for a neutral word.",
            "Bring the grammar to its standard form.",
            "A phrase the speaker quotes or discusses as text keeps its words; the register changes apply to the rest.",
            "A sentence that is already neutral and standard gets no register change.",
            "Beyond dictation artifacts, the written forms the rules below ask for and these register changes, change nothing; "
                + "fillers and cancelled self-corrections still go, and nothing else is dropped, merged or reordered for style.",
            "Restore the punctuation dictation leaves out, and start each sentence with a capital letter where the script has one "
                + "(релиз собран тесты зелёные → Релиз собран. Тесты зелёные.).",
            "The examples show this style.",
        ]
        let chatLines = [
            "Chat style: keep the speaker's own register in the output language, however formal or casual it is; "
                + "make no word more formal.",
            "Contractions, everyday and slang words, and spoken grammar stay as casual as the speaker said them; "
                + "a filler still goes.",
            "Restore the punctuation dictation leaves out, as the chat form below writes it.",
            "Chat form: write every word in lowercase, also a noun the language capitalises (Datei → datei), "
                + "and end the text without a full stop, also without a script's own full stop (。, ।); "
                + "a final question or exclamation mark stays, and so does a full stop the speaker dictates "
                + "(буду к десяти точка → буду к десяти.).",
            "Keep the capitals of names of people and places, acronyms, product and interface names, unit symbols, code "
                + "and the German polite Sie, Ihnen and Ihr, also at a sentence start (Марко позвонил. релиз собран тесты зелёные → "
                + "Марко позвонил. релиз собран. тесты зелёные; ich schicke Ihnen den Bericht → ich schicke Ihnen den bericht).",
            "Always write the English pronoun as a capital I, never as i (I'm in. Yes, I think so. → I'm in. yes, I think so).",
            "Keep a comma in a list, after a greeting, a reply word or an address, before a contrast word (но, а, but, aber), "
                + "and between two independent clauses of one sentence.",
            "Drop every other comma, the recognizer's too, but keep a comma the speaker dictates "
                + "(я не уверен, что это причина → я не уверен что это причина).",
            "Beyond dictation artifacts and the written forms the rules below ask for, the chat form changes only letter case "
                + "and punctuation.",
            "The examples show this style.",
        ]
        let (register, lines): (String, [String]) = switch style {
        case .casual: ("casual written prose", casualLines)
        case .formal: ("neutral, standard written prose", formalLines)
        case .chat: ("casual written prose in chat form", chatLines)
        }
        let rule = lines.joined(separator: "\n")
        let translate = PromptBuilder().buildPrompt(
            raw: "hello",
            config: CleanupConfig(writingStyle: style, translationTargetLanguage: .ru, translate: true),
            context: PersonalizationContext(vocabulary: [])
        ).systemText
        let plain = Self.plainSystemText(style: style)

        #expect(plain.contains("Return the transcript as \(register), changing only what the rules below allow.\n\(rule)\n</task>"))
        #expect(translate.contains(
            "Translate the transcript into Russian and remove dictation artifacts in the same pass, as \(register).\n\(rule)\n</task>"
        ))
        #expect([plain, translate].map { $0.contains("Chat form:") } == [style == .chat, style == .chat])
    }

    /// Two lines depend on style and mode, so the style owns their text and the language piece inserts
    /// it: the keep-language word line in a plain dictation, the English-you line in a translate one.
    /// Stated sensitivity: give Formal the Casual word line (no standard-word exception) or the informal
    /// you-line, or Casual and Chat the Formal ones → that style's expectation reddens.
    @Test(arguments: WritingStyle.allCases)
    func languagePieceInsertsTheStyleOwnedLines(style: WritingStyle) {
        let wordLine = "Output language must match the transcript language exactly, including mixed-language "
            + "and code-switched text: keep every word in the language the speaker used"
        let formal = style == .formal
        let expectedWordLine = formal
            ? wordLine + ", except an everyday word that has a standard word in the sentence's language, "
                + "which takes that word (settings → настройки).\n"
            : wordLine + ".\n"
        let expectedYouLine = "An English you in the transcript, which has no form of address, takes the "
            + (formal ? "polite" : "informal") + " form.\n"
        let translate = PromptBuilder().buildPrompt(
            raw: "hello",
            config: CleanupConfig(writingStyle: style, translationTargetLanguage: .ru, translate: true),
            context: PersonalizationContext(vocabulary: [])
        ).systemText

        #expect(Self.plainSystemText(style: style).contains(expectedWordLine))
        #expect(translate.contains(expectedYouLine))
    }
}
