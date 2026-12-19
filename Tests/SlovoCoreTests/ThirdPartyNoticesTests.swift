import Foundation
import Testing

// License-compliance guard for the third-party components Slovo redistributes in
// its app bundle: the packaging scripts install the top-level THIRD-PARTY-NOTICES.md
// artifact into Contents/Resources before the bundle is signed so the notices travel
// with the binary. It runs the signing script's dry run, as AppShellPackagingTests does.
@Suite("Third-party notices")
struct ThirdPartyNoticesTests {
    /// The release `app` phase must install the notices artifact into
    /// Contents/Resources, and it must do so BEFORE the app bundle is sealed by
    /// codesign — a resource added after signing would break the seal.
    /// Stated sensitivity: drop the install step → the dest path is absent → RED;
    /// move the install after the app codesign → the ordered-needle scan (notices
    /// install before the slovo.entitlements codesign) → RED.
    @Test
    func releaseAppPhaseInstallsNoticesIntoResourcesBeforeSigning() throws {
        let appPlan = try SigningScriptPlan.run(["app"], appName: "DryRunNotices-\(UUID().uuidString)", notary: true)
        #expect(appPlan.exitCode == 0, Comment(rawValue: appPlan.output))
        #expect(appPlan.output.contains("Resources/THIRD-PARTY-NOTICES.md"), Comment(rawValue: appPlan.output))
        // The app codesign is the only one carrying slovo.entitlements; the notices
        // install must precede it.
        #expect(appPlan.outputContains(inOrder: [
            "Resources/THIRD-PARTY-NOTICES.md", "DRY-RUN codesign", "slovo.entitlements",
        ]), Comment(rawValue: appPlan.output))
    }
}
