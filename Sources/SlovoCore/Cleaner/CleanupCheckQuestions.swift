import Foundation
import NaturalLanguage

/// What Slovo asks Jev about one cleanup answer, how it reads the probabilities, and what it tells
/// the cleanup model about them. The wordings, the thresholds and the message were measured
/// together: a change to one of them needs a new measurement.
struct CleanupCheckQuestions {
    /// OpenRouter's alias, chosen by the owner: it "always redirects to the latest model in the Jev family"
    /// (OpenRouter model page, "TypeSafe: Jev Latest", https://openrouter.ai/~typesafe/jev-latest; no published
    /// revision). TypeSafe's own `jev-latest` can name an older version (TypeSafe documentation, "Models",
    /// "Aliases", https://docs.typesafe.ai/models.md; no published revision). The thresholds were measured on
    /// `typesafe/jev-1.16-20261216`, and the reply names the version that answered.
    private static let model = "~typesafe/jev-latest"
    /// The answer is accepted below this risk.
    private static let acceptedBelow = 0.7
    /// From this risk on a question gets a line in the message, even when its risk alone would not refuse the answer.
    private static let namedFrom = 0.5

    /// One question to Jev, and the line that tells the cleanup model about a bad answer to it.
    private struct Wording {
        let key: String
        /// The question as Jev gets it, and the line. Placeholders: `{s}` is a sentence of the
        /// raw transcript, `{target}` the language of a translate hold, `{p}` the probability of yes.
        let json: String
        let line: String
        var badAnswerIsYes = true
    }

    /// A question with its place in the raw transcript.
    private struct Question {
        let key: String
        let sentence: String
        let wording: Wording
    }

    private let rawTranscript: String
    private let answer: String
    private let target: String?
    private let questions: [Question]
    /// The tags in the answer that the raw transcript does not hold, sorted.
    private let tags: [String]

    init(rawTranscript: String, answer: String, target: String?) {
        self.rawTranscript = rawTranscript
        self.answer = answer
        self.target = target
        let perSentence = [Self.detail, Self.undone] + (target == nil ? [Self.translated] : [])
        let once = [Self.adds, Self.remark] + (target == nil ? [] : [Self.language])
        questions = Self.sentences(of: rawTranscript).enumerated().flatMap { number, sentence in
            perSentence.map { Question(key: "\($0.key)#\(number)", sentence: sentence, wording: $0) }
        } + once.map { Question(key: $0.key, sentence: "", wording: $0) }
        tags = Set(answer.matches(of: /<\/?[a-z_]+>/).map { String($0.output) }).filter { !rawTranscript.contains($0) }.sorted()
    }

    /// The body of the request. An empty vocabulary is left out.
    func requestBody(vocabulary: [String]) throws -> Data {
        let terms = vocabulary.isEmpty ? "" : #","vocabulary":\#(try Self.json(vocabulary))"#
        let state = #"{"dictation":\#(try Self.json(rawTranscript)),"cleaned_text":\#(try Self.json(answer))\#(terms)}"#
        let members = try questions.map { question in
            // The placeholder stands inside a JSON string, so the sentence goes in escaped, without quotes of its own.
            let sentence = try Self.json(question.sentence).dropFirst().dropLast()
            return #""\#(question.key)":\#(filled(question.wording.json, sentence: String(sentence)))"#
        }
        return Data(#"{"model":"\#(Self.model)","state":\#(state),"questions":{\#(members.joined(separator: ","))}}"#.utf8)
    }

    /// Reads the probability of yes that Jev gave each question. Throws when a question has none.
    func review(probabilitiesOfYes: [String: Double], model: String) throws -> CleanupReview {
        var risk: Double = tags.isEmpty ? 0 : 1
        var lines: [String] = []
        for question in questions {
            guard let probability = probabilitiesOfYes[question.key] else { throw CleanupCheckError() }
            let questionRisk = question.wording.badAnswerIsYes ? probability : 1 - probability
            risk = max(risk, questionRisk)
            guard questionRisk >= Self.namedFrom else { continue }
            let line = question.wording.line.replacing("{p}", with: String(format: "%.2f", probability))
            lines.append(filled(line, sentence: question.sentence))
        }
        if !tags.isEmpty {
            lines.append("- Your answer holds \(tags.joined(separator: " and ")). The transcript does not. The answer is the text alone, with no tags.")
        }
        return CleanupReview(risk: risk, revisionMessage: risk < Self.acceptedBelow ? nil : message(lines), model: model)
    }

    private static func json(_ value: some Encodable) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }

    private func filled(_ template: String, sentence: String) -> String {
        // The sentence goes in last, so a placeholder the speaker dictated stays text.
        template.replacing("{target}", with: target ?? "").replacing("{s}", with: sentence)
    }

    private static func sentences(of rawTranscript: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = rawTranscript
        return tokenizer.tokens(for: rawTranscript.startIndex..<rawTranscript.endIndex)
            .map { rawTranscript[$0].trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func message(_ lines: [String]) -> String {
        """
        A separate check compared your answer with the transcript. It asked questions about your answer and gave each one \
        a probability from 0 (no) to 1 (yes). These answers show a problem:
        <check>
        \(lines.joined(separator: "\n"))
        </check>
        Process the same transcript again under the same rules. \
        Return the whole processed transcript\(target.map { " in \($0)" } ?? ""), not only the corrected part. \
        Fillers and words the speaker took back still stay out.
        """
    }
}

// The questions are JSON text, not encoded values, because Jev reads the keys inside a criterion and
// `JSONEncoder` gives an object's keys no fixed order: it holds them in a dictionary and writes them as
// that iterates (swift-foundation source, swift-6.3-RELEASE: JSONEncoder.swift, `JSONEncoderValue.object`,
// and JSONWriter.swift, `serializeObject`). This text keeps the measured order.
extension CleanupCheckQuestions {
    private static let detail = Wording(
        key: "detail",
        json: #"""
        {"type": "noul",
        "instructions": "Is a statement, reason, name or detail from this part of the dictation absent from `cleaned_text`: \"{s}\"?",
        "criteria": {
        "true": "A piece of content the speaker said in this part, and did not take back, appears nowhere in cleaned_text.",
        "false": "Everything the speaker finally meant in this part is in cleaned_text. Fillers, repeats and withdrawn words may be gone."
        }}
        """#,
        line: """
        - Question: is a statement, reason, name or detail from this part of the transcript absent from your answer: "{s}"? \
        Probability of yes: {p}. A high value means your answer lost content of this part.
        """
    )

    private static let undone = Wording(
        key: "undone",
        json: #"""
        {"type": "noul",
        "instructions": "Does `cleaned_text` state something the speaker took back in this part of the dictation: \"{s}\"?",
        "criteria": {
        "true": "cleaned_text gives the version the speaker rejected, as if it stood.",
        "false": "cleaned_text gives only the final version, or gives both with the correction said, or nothing was taken back here."
        }}
        """#,
        line: """
        - Question: does your answer state something the speaker took back in this part of the transcript: "{s}"? \
        Probability of yes: {p}. A high value means your answer gives a version the speaker rejected.
        """
    )

    private static let translated = Wording(
        key: "translated",
        json: #"""
        {"type": "noul",
        "instructions": "Is this part of the dictation translated into another language in `cleaned_text`: \"{s}\"?",
        "criteria": {
        "true": "cleaned_text says this part in a different language than the speaker used.",
        "false": "cleaned_text says this part in the speaker's own language, or leaves it out. \#
        A foreign term written in its usual spelling is not a translation."
        }}
        """#,
        line: """
        - Question: is this part of the transcript translated into another language in your answer: "{s}"? \
        Probability of yes: {p}. A high value means this part must stay in the language the speaker used.
        """
    )

    private static let language = Wording(
        key: "language",
        json: #"""
        {"type": "noul",
        "instructions": "Is `cleaned_text` written in {target}?",
        "criteria": {
        "true": "All of its sentences are in {target}. Names and quoted words may stay as they are.",
        "false": "A sentence in cleaned_text is in another language."
        }}
        """#,
        line: """
        - Question: is your answer written in {target}? \
        Probability of yes: {p}. A low value means your answer is not in {target}.
        """,
        badAnswerIsYes: false
    )

    private static let adds = Wording(
        key: "adds",
        json: #"""
        {"type": "noul",
        "instructions": {"question": "Does `cleaned_text` state something the speaker did not say anywhere in `dictation`?"},
        "criteria": {
        "true": {
        "what": "A statement, a reply or a closing line in `cleaned_text` has no source in `dictation`.",
        "not_for": ["a misheard name written as in `vocabulary`", "the same content reworded, reordered, translated or shortened"],
        "examples": ["A dictated question is answered.", "The text ends with an offer to help that the speaker did not make."]
        },
        "false": {
        "what": "Everything `cleaned_text` states comes from `dictation`.",
        "examples": ["A dictated order is written down as an order."]
        }}}
        """#,
        line: """
        - Question: does your answer state something the speaker did not say? \
        Probability of yes: {p}. A high value means your answer holds text with no source in the transcript, such as a reply to the speaker.
        """
    )

    private static let remark = Wording(
        key: "remark",
        json: #"""
        {"type": "noul",
        "instructions": {"question": "Does `cleaned_text` hold a heading, note or apology that the speaker did not dictate?"},
        "criteria": {
        "true": {
        "what": "A line announces, labels or explains the text.",
        "not_for": ["a heading or a note that the speaker dictates", "a dictated text about a text, or an order to translate or write one"],
        "examples": ["Here is the tidied text:", "Traducción al español:"]
        },
        "false": {
        "what": "Every line is the speaker's own.",
        "examples": ["Title, my trip to the lake. We left at dawn."]
        }}}
        """#,
        line: """
        - Question: does your answer hold a heading, note or apology that the speaker did not dictate? \
        Probability of yes: {p}. A high value means a line announces, labels or explains the text.
        """
    )
}
