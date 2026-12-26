import GRDB

/// The GRDB-backed `PersonalizationSource`. The only place
/// that reads the vocabulary table; also the menu quick-add's write path.
///
/// SECURITY: a DB-row value (a term, expansion, …) must NEVER reach the
/// log. Only coarse counts cross into `RedactionSafeLog` — never a row payload.
public struct GRDBPersonalizationSource: PersonalizationSource {
    private let database: DatabasePool
    private let log: RedactionSafeLog

    public init(
        database: DatabasePool,
        log: RedactionSafeLog = RedactionSafeLog(subsystem: "slovo", category: "storage")
    ) {
        self.database = database
        self.log = log
    }

    /// Inserts user-added rows with `INSERT OR IGNORE` (the record's conflict
    /// policy) — a duplicate `(term, category)` is skipped silently.
    public func addVocabulary(_ records: [VocabularyRecord]) throws {
        try database.write { db in
            for var record in records {
                try record.insert(db)
            }
        }
        // Coarse only: the count is not a payload; no term is ever logged.
        log.event("vocabulary added")
        log.logLength(of: records)
    }

    /// The user's whole vocabulary, weight descending, the term breaking ties.
    /// A failed read returns `[]` and logs `vocabulary read failed`, never
    /// the error: an error's text may carry SQL or a row's values.
    public func vocabulary() -> [Term] {
        let records: [VocabularyRecord]
        do {
            records = try database.read { db in
                try VocabularyRecord
                    .order(Column("weight").desc, Column("term").asc)
                    .fetchAll(db)
            }
        } catch {
            log.event("vocabulary read failed")
            return []
        }

        // Coarse only: the COUNT is not a payload; no term/expansion is ever logged.
        log.event("vocabulary fetched")
        log.logLength(of: records)

        return records.map { record in
            Term(
                term: record.term,
                expansion: record.expansion,
                weight: record.weight,
                pronunciation: record.pronunciation
            )
        }
    }

    /// Every stored vocabulary row — the Settings vocabulary table's read, which needs
    /// the stable row ids `vocabulary()` does not carry. Unlike `vocabulary()`, which
    /// logs a read failure and returns `[]` so a dictation runs without vocabulary,
    /// this method `throws`: the management UI must be able to tell a genuine read
    /// failure apart from an empty store. Its tie-break keeps the user-visible table
    /// from reshuffling equal-weight rows after an edit.
    public func allVocabulary() throws -> [VocabularyRecord] {
        let records = try database.read { db in
            try VocabularyRecord.order(Column("weight").desc, Column("term").asc).fetchAll(db)
        }
        // Coarse only: the COUNT is not a payload; no term is ever logged.
        log.event("vocabulary listed")
        log.logLength(of: records)
        return records
    }

    /// Stores how the row's term is said. An update, so a row deleted meanwhile stays deleted.
    public func storePronunciation(_ pronunciation: String, id: Int64) throws {
        try database.write { db in
            _ = try VocabularyRecord.filter(Column("id") == id).updateAll(db, Column("pronunciation").set(to: pronunciation))
        }
        // Coarse only: no id or row payload is logged.
        log.event("vocabulary pronunciation stored")
    }

    /// Deletes the row with the given stable id; a missing id is a no-op.
    public func removeVocabulary(id: Int64) throws {
        try database.write { db in
            // filter+deleteAll needs only TableRecord. GRDB's deleteOne(_:id:) would
            // require a `VocabularyRecord: Identifiable` conformance we deliberately
            // don't add; this targets the unique id column, deleting at most one row.
            _ = try VocabularyRecord.filter(Column("id") == id).deleteAll(db)
        }
        // Coarse only: no id or row payload is logged.
        log.event("vocabulary removed")
    }
}
