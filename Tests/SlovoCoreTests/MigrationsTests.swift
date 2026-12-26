import Foundation
import Testing
import GRDB

import SlovoCore

// Create-or-get (missing DB ⇒ migrator creates it empty) and idempotent re-run.
//
// Contract under test lives in `Sources/SlovoCore/Storage/Database.swift` +
// `Migrations.swift`.
//
// ON-DISK temp DB only (in-memory masks create-or-get). SEED-LEAK RULE:
// synthetic public anchors only.
@Suite("Migrations")
struct MigrationsTests {

    /// Opening at a NON-EXISTENT path creates the DB and an empty
    /// `vocabulary`; `vocabulary()` returns `[]` without crashing.
    /// Stated sensitivity: branch on file-exists and skip the migrator when the
    /// file is missing → the table doesn't exist → the query crashes/errors → RED.
    @Test
    func openCreatesEmptyDatabaseWhenMissing() throws {
        let path = TempDatabase.freshPath()
        defer { TempDatabase.remove(at: path) }
        #expect(!FileManager.default.fileExists(atPath: path), "precondition: the DB file must not exist yet")

        let pool = try PersonalizationDatabase.open(at: path, passphrase: TempDatabase.passphrase)
        #expect(FileManager.default.fileExists(atPath: path), "open must create the DB file")

        let tableExists = try pool.read { db in try db.tableExists("vocabulary") }
        #expect(tableExists, "the migrator must create the vocabulary table on a fresh DB")

        let count = try pool.read { db in try VocabularyRecord.fetchCount(db) }
        #expect(count == 0, "a freshly created vocabulary is empty — a valid state")
    }

    /// Migrating an already-up-to-date DB is a no-op (idempotent).
    /// Stated sensitivity: re-run a migration body unconditionally (e.g. a raw
    /// `CREATE TABLE` without `IF NOT EXISTS`/migrator tracking) → the second
    /// migrate throws "table exists" → RED.
    @Test
    func migratingTwiceIsIdempotent() throws {
        let (pool, _, teardown) = try TempDatabase.freshPool()
        defer { teardown() }

        try PersonalizationMigrations.migrator.migrate(pool)
        // Second migrate must NOT throw and must leave the schema unchanged.
        #expect(throws: Never.self) {
            try PersonalizationMigrations.migrator.migrate(pool)
        }
        let applied = try pool.read { db in try PersonalizationMigrations.migrator.appliedMigrations(db) }
        #expect(applied.contains("v1.createSchema"), "the v1 migration must be recorded once")
    }

    /// A database an earlier version left with recorded corrections opens, loses
    /// that table with its rows, and keeps its vocabulary, whose terms wait for a pronunciation.
    /// Stated sensitivity: drop the `v3.dropTermMisses` migration → the table and its
    /// row stay → RED; drop `vocabulary` with it → the read throws → RED; drop the
    /// `v4.pronunciation` migration → the read throws → RED; give its column a default → RED.
    @Test
    func openingAnOlderDatabaseDropsTermMissesAndKeepsTheVocabulary() throws {
        let path = TempDatabase.freshPath()
        defer { TempDatabase.remove(at: path) }
        var configuration = Configuration()
        configuration.prepareDatabase { db in try db.usePassphrase(TempDatabase.passphrase()) }
        let older = try DatabasePool(path: path, configuration: configuration)
        try PersonalizationMigrations.migrator.migrate(older, upTo: "v2.termMisses")
        try older.write { db in
            try db.execute(sql: """
                INSERT INTO vocabulary (term, category, source) VALUES ('GitHub', 'term', 'manual');
                INSERT INTO term_misses (term_key) VALUES ('github');
                """)
        }
        try older.close()

        let pool = try PersonalizationDatabase.open(at: path, passphrase: TempDatabase.passphrase)
        // Named columns: a record reads a missing column as nil.
        let (hasTermMisses, rows) = try pool.read { db in
            (try db.tableExists("term_misses"), try Row.fetchAll(db, sql: "SELECT term, pronunciation FROM vocabulary"))
        }

        #expect(!hasTermMisses)
        #expect(rows.map { $0["term"] as String } == ["GitHub"])
        #expect(rows.map { $0["pronunciation"] as String? } == [nil])
    }
}
