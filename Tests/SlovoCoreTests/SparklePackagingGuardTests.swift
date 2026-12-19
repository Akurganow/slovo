import Foundation
import Testing

// Packaging guard for the Sparkle auto-update engine (design spec:
// docs/superpowers/specs/2026-07-18-auto-update-design.md, "Packaging &
// signing"). Behavioral tokens and relative order are pinned — never exact
// command lines — so the implementation keeps latitude over paths and
// variables. It runs the signing script's dry run, as AppShellPackagingTests does.
@Suite("Sparkle packaging guards")
struct SparklePackagingGuardTests {
    /// The release `app` phase embeds Sparkle.framework into Contents/Frameworks
    /// (a symlink-preserving `ditto` copy — distinct from the zip's
    /// `ditto -c -k`), strips the XPC services the non-sandboxed app never
    /// uses, and signs inside-out: Autoupdate, then Updater.app, then the
    /// framework, then the app (the only codesign carrying slovo.entitlements).
    /// Stated sensitivity: missing embed or strip, a dropped nested sign, or
    /// the app signed before the framework → the ordered-needle check on the
    /// plan → RED.
    @Test
    func appPhaseEmbedsSparkleAndSignsInsideOut() throws {
        let appPlan = try SigningScriptPlan.run(["app"], appName: "DryRunSparkle-\(UUID().uuidString)", notary: true)
        #expect(appPlan.exitCode == 0, Comment(rawValue: appPlan.output))
        #expect(appPlan.outputContains(inOrder: [
            "DRY-RUN ditto", "Frameworks/Sparkle.framework",
            "XPCServices",
            "DRY-RUN codesign", "Autoupdate",
            "DRY-RUN codesign", "Updater.app",
            "DRY-RUN codesign", "Sparkle.framework",
            "DRY-RUN codesign", "slovo.entitlements",
        ]), Comment(rawValue: appPlan.output))
    }
}
