import Foundation
import os

/// One few-shot pair rendered into a prompt's examples block.
public struct PromptExample: Equatable, Sendable {
    public let transcript: String
    public let output: String

    public init(transcript: String, output: String) {
        self.transcript = transcript
        self.output = output
    }
}

/// The few-shot example sets bundled with the app. The `PromptExamples` folder in the repository is the
/// source of truth (`Lint/schemas/prompt-examples.xsd` describes it); the build copies it into the app
/// bundle and it is read exactly once here. A missing resource BUNDLE or folder, or an unreadable or
/// malformed file, degrades to empty sets — prompts still work, only without examples — and the test
/// suite pins the bundled content, so breakage surfaces in CI, not as a runtime failure while the user
/// dictates. `examples(style:target:)` is the only way a prompt reads a set.
public struct PromptExampleCatalog: Sendable {
    /// Language-neutral examples (mathematical notation) rendered in BOTH
    /// modes and for every translation target: their outputs carry no prose
    /// in a fixed language, so they need no per-language verification.
    let shared: [PromptExample]
    let cleanup: [WritingStyle: [PromptExample]]
    /// Per-target translation examples keyed by recognition language CODE
    /// ("en", "es", …), never by display name — codes are the stable wire
    /// values, display names are presentation.
    let translation: [String: [WritingStyle: [PromptExample]]]

    public init(
        shared: [PromptExample] = [],
        cleanup: [WritingStyle: [PromptExample]] = [:],
        translation: [String: [WritingStyle: [PromptExample]]] = [:]
    ) {
        self.shared = shared
        self.cleanup = cleanup
        self.translation = translation
    }

    /// The examples a prompt renders: the shared ones first, so the set's own hardest examples keep the
    /// few-shot recency slots, then the style's set. A nil `target` is plain mode; a code is translate
    /// mode, and a code without a set of its own gets the shared examples only.
    public func examples(style: WritingStyle, target: String?) -> [PromptExample] {
        let own: [PromptExample]?
        if let target {
            own = translation[target]?[style]
        } else {
            own = cleanup[style]
        }
        return shared + (own ?? [])
    }

    public static let bundled: PromptExampleCatalog = load()

    private static let diagnosticLog = Logger(subsystem: "com.slovo.app", category: "dictation")

    private static func load() -> PromptExampleCatalog {
        guard
            let root = SlovoCoreResourceBundle.resolve()?.url(forResource: "PromptExamples", withExtension: nil),
            let catalog = try? read(folder: root)
        else {
            // The degradation is deliberate but must not be invisible: one static,
            // payload-free line makes a staging regression diagnosable in the field.
            diagnosticLog.error("prompt examples resource missing or unreadable; prompts run example-free")
            return PromptExampleCatalog()
        }
        return catalog
    }

    private static func read(folder root: URL) throws -> PromptExampleCatalog {
        let codes = try FileManager.default.contentsOfDirectory(
            at: root.appending(path: "translation"),
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        )
        return try PromptExampleCatalog(
            shared: files(in: root.appending(path: "shared")).compactMap { example(in: $0, text: "output") },
            cleanup: styled(files(in: root.appending(path: "cleanup"))),
            translation: Dictionary(uniqueKeysWithValues: codes.map { code in
                try (code.lastPathComponent, styled(files(in: code)))
            })
        )
    }

    /// The root elements of a folder's example files, in file-name order.
    private static func files(in folder: URL) throws -> [XMLElement] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "xml" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { try XMLDocument(contentsOf: $0).rootElement() }
    }

    private static func styled(_ files: [XMLElement]) -> [WritingStyle: [PromptExample]] {
        Dictionary(uniqueKeysWithValues: WritingStyle.allCases.map { style in
            (style, files.compactMap { example(in: $0, text: style.rawValue) })
        })
    }

    private static func example(in file: XMLElement, text: String) -> PromptExample? {
        guard
            let transcript = file.elements(forName: "transcript").first?.stringValue,
            let output = file.elements(forName: text).first?.stringValue,
            !transcript.isEmpty, !output.isEmpty
        else { return nil }
        return PromptExample(transcript: transcript, output: output)
    }
}
