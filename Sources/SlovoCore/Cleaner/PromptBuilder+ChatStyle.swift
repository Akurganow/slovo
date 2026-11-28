// The Chat register's instruction text. It sits beside PromptBuilder.swift so that file stays
// under the file_length limit `Scripts/lint.sh` enforces.
extension PromptBuilder {
    /// The Chat form: the letter-case and mark changes a chat register allows over the word rules. Its
    /// precedence clause outranks the casing of `artifactLines` and the sentence split of `sentenceStructureLines`.
    static let chatForm = "Chat style: these changes of letter case and punctuation are allowed even where "
        + "the rules below set capitals and marks: write every word in lowercase except the name of a person or place, "
        + "an acronym, a product or interface name, a unit symbol, code, and the English pronoun \"I\" with its "
        + "contractions (I'm, I'll), which all keep their capitals, and keep a unit the speaker said as a word as that "
        + "word; drop the full stop or ellipsis that ends the whole text, a script's own full stop such as 。 or । "
        + "included, while full stops between sentences stay, and end on the last word or mark with no line break "
        + "after it; keep every question mark and exclamation mark; keep a comma, or add one the dictation left out, "
        + "in a list, after a greeting, an address, an interjection or a reply word, before a contrast word such as но or "
        + "but, between two independent statements, and wherever dropping it would change the meaning, and drop every "
        + "other comma, such as the one before что or that; in a script without letter case, change only the final "
        + "full stop. Every other rule below still applies, removing fillers and cancelled self-corrections included."

    /// The plain-mode Chat rule: the Chat form, then the examples that show the changes it allows.
    static let chatRule = chatForm + " "
        + "Change no word for the style. The examples show capitals and final full stops; apply these changes on top of them "
        + "(\"Ок, понял. Завтра пришлю отчёт.\" → \"ок, понял. завтра пришлю отчёт\"; "
        + "\"Я думаю, что он прав, но купи хлеб, молоко и яйца.\" → \"я думаю что он прав, но купи хлеб, молоко и яйца\"; "
        + "\"I talked to Vasya about the API on GitHub, it uses 5 MW.\" → \"I talked to Vasya about the API on GitHub, it uses 5 MW\")."
}
