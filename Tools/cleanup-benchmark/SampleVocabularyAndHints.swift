import SlovoCore

/// One vocabulary row a sample carries, as written in the dataset: an invented term and an
/// optional expansion.
public struct CleanupBenchmarkVocabularyEntry: Decodable, Equatable, Sendable {
    public let term: String
    public let expansion: String?

    public init(term: String, expansion: String? = nil) {
        self.term = term
        self.expansion = expansion
    }
}

extension CleanupBenchmarkSample {
    /// What the app's personalization source hands the prompt for a vocabulary a user added: a
    /// quick-added row carries the weight of `VocabularyQuickAdd` and the stored language `en`
    /// (the `VocabularyRecord` default), which `GRDBPersonalizationSource.language` maps to `.en`.
    var personalization: PersonalizationContext {
        PersonalizationContext(vocabulary: vocabulary.map {
            Term(term: $0.term, expansion: $0.expansion, lang: .en, weight: VocabularyQuickAdd.weight)
        })
    }
}
