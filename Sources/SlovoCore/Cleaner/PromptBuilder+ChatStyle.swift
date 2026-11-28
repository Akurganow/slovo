// The Chat register's instruction text. It sits beside PromptBuilder.swift so that file stays
// under the file_length limit `Scripts/lint.sh` enforces.
extension PromptBuilder {
    /// The Chat form: the letter-case and mark changes a chat register makes to the text the other rules
    /// produce. It applies after them, so it outranks the casing of `artifactLines` and the sentence split
    /// of `sentenceStructureLines`.
    static let chatForm = "Chat style: first produce the text by every rule below, removing fillers and "
        + "cancelled self-corrections included, as the examples show; then change only the letter case and marks of that "
        + "text: write every word in lowercase except the name of a person or place, "
        + "an acronym, a product or interface name, a unit symbol, code, and the English pronoun \"I\" with its "
        + "contractions (I'm, I'll), which all keep their capitals, and keep a unit the speaker said as a word as that "
        + "word; drop only a full stop or ellipsis that ends the whole text, a script's own full stop such as 。 or । "
        + "included, never a final question or exclamation mark, which stays together with its opening ¿ or ¡, "
        + "while full stops between sentences stay, and end on the last word or mark with no line break after it; "
        + "keep every question mark and exclamation mark; "
        + "keep a comma, or add one the dictation left out, "
        + "in a list, after a greeting, an address, an interjection or a reply word, before a contrast word such as но or "
        + "but, between two independent statements, and wherever dropping it would change the meaning, and drop every "
        + "other comma, such as the one before что or that."

    /// The plain-mode Chat rule: the Chat form alone, because the Chat examples show the changes it makes.
    static let chatRule = chatForm
}
