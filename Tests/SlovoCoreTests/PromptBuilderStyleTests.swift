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
            "Restore the punctuation dictation leaves out, and start each sentence with a capital letter where the script has one.",
            "The examples show this style.",
        ]
        let formalLines = [
            "Formal style: write in a neutral, standard written register.",
            "Write an informal contraction out in full, unless the language requires the contraction.",
            "Replace a slang or colloquial word with a neutral word of the same meaning.",
            "A technical term is not slang, even when it sounds casual: keep it.",
            "Bring the grammar to its standard form.",
            "A phrase the speaker quotes or discusses as text keeps its words; the register changes apply to the rest.",
            "A sentence that is already neutral and standard gets no register change.",
            "Fillers and cancelled self-corrections still go; nothing else is dropped, merged or reordered for style.",
            "Restore the punctuation dictation leaves out, and start each sentence with a capital letter where the script has one.",
            "The examples show this style.",
        ]
        let chatLines = [
            "Chat style: keep the speaker's own register in the output language, however formal or casual it is; "
                + "make no word more formal.",
            "Contractions, everyday and slang words, and spoken grammar stay as casual as the speaker said them; "
                + "a filler still goes.",
            "Restore the punctuation dictation leaves out, as the chat form below writes it.",
            "Chat form: write every word in lowercase, nouns included, and end the text without a full stop of any script; "
                + "a final question or exclamation mark stays, and so does a full stop the speaker dictates.",
            "Keep a capital only where it carries meaning, also at a sentence start: names of people and places, acronyms, "
                + "product and interface names, unit symbols, code, the English pronoun I, "
                + "and a pronoun whose capital marks politeness.",
            "Keep a comma in a list, after a greeting, a reply word or an address, before a contrast word, "
                + "and between two independent clauses of one sentence; drop every other comma, but keep one the speaker dictates.",
            "The chat form changes only letter case and punctuation.",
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

    /// The English-you line depends on style and mode: the style owns its text and a translation inserts it.
    /// Stated sensitivity: give Formal the informal line, or Casual and Chat the polite one → that style's
    /// expectation reddens.
    @Test(arguments: WritingStyle.allCases)
    func translationInsertsTheStyleEnglishYouLine(style: WritingStyle) {
        let form = style == .formal ? "polite" : "informal"
        let translate = PromptBuilder().buildPrompt(
            raw: "hello",
            config: CleanupConfig(writingStyle: style, translationTargetLanguage: .ru, translate: true),
            context: PersonalizationContext(vocabulary: [])
        ).systemText

        #expect(translate.contains("An English you in the transcript, which has no form of address, takes the \(form) form.\n"))
    }
}
