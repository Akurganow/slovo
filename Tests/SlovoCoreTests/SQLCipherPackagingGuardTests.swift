import Foundation
import Testing

// Packaging guard for the SQLCipher dynamic framework (design spec:
// docs/superpowers/specs/2026-08-14-personalization-db-encryption-design.md,
// Decision 6). SQLCipher enters the dependency graph TRANSITIVELY (via the
// GRDB fork), so no manifest pin exists to scan — the guard runs the packaging
// script's dry run and reads the plan it prints.
@Suite("SQLCipher packaging guards")
struct SQLCipherPackagingGuardTests {
    /// The release `app` phase embeds SQLCipher.framework into
    /// Contents/Frameworks, through the bundle steps the dev launcher shares,
    /// and signs it before the app codesign (the only one
    /// carrying slovo.entitlements) — an unembedded dynamic framework leaves
    /// the notarized app with a dangling @rpath load command that only
    /// resolves next to a development checkout. The copy SOURCE is pinned to
    /// the xcframework's macOS slice: a destination-only check passes even when
    /// the ditto copies Sparkle under SQLCipher's name.
    /// Stated sensitivity: drop the ditto or the framework codesign, sign the
    /// app first, or point the ditto at another framework → the ordered-needle
    /// check on the plan → RED.
    @Test
    func appPhaseEmbedsAndSignsSQLCipher() throws {
        let appPlan = try SigningScriptPlan.run(["app"], appName: "DryRunSQLCipher-\(UUID().uuidString)", notary: true)
        #expect(appPlan.exitCode == 0, Comment(rawValue: appPlan.output))
        #expect(appPlan.outputContains(inOrder: [
            "DRY-RUN ditto", "SQLCipher.xcframework/macos-", "Frameworks/SQLCipher.framework",
            "DRY-RUN codesign", "SQLCipher.framework",
            "DRY-RUN codesign", "slovo.entitlements",
        ]), Comment(rawValue: appPlan.output))
    }
}
