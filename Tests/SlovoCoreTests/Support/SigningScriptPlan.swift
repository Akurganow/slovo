import Foundation

/// The plan `Scripts/sign-and-notarize.sh` prints under `DRY_RUN=1`, with its exit code.
struct SigningScriptPlan {
    let exitCode: Int32
    let output: String

    static var packageRoot: URL {
        URL(fileURLWithPath: "\(#filePath)")
            .deletingLastPathComponent()  // Support
            .deletingLastPathComponent()  // SlovoCoreTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // <pkg>
    }

    /// `appName`/`notary` add the optional `APP_NAME`/`NOTARY_PROFILE` environment overrides.
    static func run(
        _ arguments: [String],
        appName: String? = nil,
        notary: Bool = false
    ) throws -> Self {
        var environment = ["DRY_RUN": "1", "SIGNING_IDENTITY": "Developer ID Application: Example (TEAMID)"]
        if let appName { environment["APP_NAME"] = appName }
        if notary { environment["NOTARY_PROFILE"] = "slovo-notary" }
        let scriptPath = packageRoot.appending(path: "Scripts/sign-and-notarize.sh").path

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [scriptPath] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        // Read before the wait: a plan larger than the pipe buffer would block the script on write.
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Self(
            exitCode: process.terminationStatus,
            output: String(decoding: data, as: UTF8.self)
        )
    }

    /// Each needle is searched from the end of the previous match, so the
    /// output must hold them in this order.
    func outputContains(inOrder needles: [String]) -> Bool {
        var searchStart = output.startIndex
        for needle in needles {
            guard let range = output.range(of: needle, range: searchStart..<output.endIndex) else {
                return false
            }
            searchStart = range.upperBound
        }
        return true
    }
}
