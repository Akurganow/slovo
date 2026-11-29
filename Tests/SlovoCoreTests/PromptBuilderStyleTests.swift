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

    /// The style rules are one list per style, the same in both modes. Each mode's directive names the
    /// style's register phrase, and Chat adds its form lines to its own list.
    /// Stated sensitivity: drop the rules from translate mode, or drop the register from either directive → RED.
    /// Return no lines for the formal style, change one word of a style's lines, or drop Chat's form line → RED.
    @Test(arguments: WritingStyle.allCases)
    func bothModesCarryTheSameStylePiece(style: WritingStyle) {
        let casualLines = [
            "Casual style: keep the speaker's own register in the output language, however formal or casual it is.",
            "Make no word more formal.",
            "Contractions, everyday and slang words, and spoken grammar stay as casual as the speaker said them.",
            "A filler still goes.",
            "Restore the punctuation dictation leaves out, and start each sentence with a capital letter where the script has one.",
        ]
        let formalLines = [
            "Formal style: polite communication in a neutral, standard written register.",
            "Use the polite form of address.",
            "Write an informal contraction out in full, unless the language requires the contraction.",
            "Replace a slang or colloquial word with a neutral word of the same meaning; a technical term stays a technical term.",
            "Bring the grammar to its standard form.",
            "A phrase the speaker quotes or discusses as text keeps its words.",
            "The register changes apply to the rest.",
            "A sentence that already meets this style keeps its wording.",
            "Fillers and cancelled self-corrections still go.",
            "The style rules drop, merge or reorder nothing else.",
            "Restore the punctuation dictation leaves out, and start each sentence with a capital letter where the script has one.",
        ]
        let chatLines = [
            "Chat style: keep the speaker's own register in the output language, however formal or casual it is.",
            "Make no word more formal.",
            "Contractions, everyday and slang words, and spoken grammar stay as casual as the speaker said them.",
            "A filler still goes.",
            "Restore the punctuation dictation leaves out, as the chat form below writes it.",
            "Chat form: write ordinary words in lowercase, nouns included, and end the text without a full stop of any script; "
                + "a final question or exclamation mark stays, and so does a full stop the speaker dictates (до завтра точка → до завтра.).",
            "Keep a capital only where it carries meaning, also at a sentence start.",
            "Those are proper names, acronyms, interface names, unit symbols, code and the English pronoun I.",
            "A comma stands where the meaning needs it, and where the speaker dictates one.",
            "The chat form sets letter case and punctuation; the words are the ones the other rules give.",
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
