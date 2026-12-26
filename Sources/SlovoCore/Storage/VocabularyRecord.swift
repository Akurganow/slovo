import GRDB

/// A `vocabulary` row. Inserts use `INSERT OR IGNORE` so re-adding a term
/// never duplicates and never throws on a `(term, category)` conflict — a
/// conflicting row is silently skipped.
public struct VocabularyRecord: Codable, Equatable, FetchableRecord, MutablePersistableRecord, Sendable {
    public var id: Int64?
    public var term: String
    public var expansion: String?
    public var lang: String
    public var category: String
    public var source: String
    public var weight: Int
    /// How the term is said, in the International Phonetic Alphabet. Nil while no answer of the
    /// cleanup model is stored, empty when its answer held no pronunciation.
    public var pronunciation: String?

    public static let databaseTableName = "vocabulary"

    /// `INSERT OR IGNORE`: a row conflicting on the `(term, category)` unique key
    /// is skipped rather than replaced or rejected.
    public static let persistenceConflictPolicy = PersistenceConflictPolicy(insert: .ignore)

    enum CodingKeys: String, CodingKey {
        case id, term, expansion, lang, category, source, weight, pronunciation
    }

    public init(
        term: String,
        expansion: String? = nil,
        lang: String = "en",
        category: String,
        source: String = "manual",
        weight: Int = 1
    ) {
        self.id = nil
        self.term = term
        self.expansion = expansion
        self.lang = lang
        self.category = category
        self.source = source
        self.weight = weight
    }

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        // Under `INSERT OR IGNORE` a skipped insert reports rowID 0; don't adopt a
        // bogus id for a row that wasn't actually inserted.
        guard inserted.rowID != 0 else { return }
        id = inserted.rowID
    }
}
