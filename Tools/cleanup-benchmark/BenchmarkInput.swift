import Foundation
import SlovoCore

public enum CleanupBenchmarkSampleLoader {
    private struct FileShape: Decodable {
        let samples: [CleanupBenchmarkSampleEntry]
    }

    /// Hands every sample the references of `style`. Refuses duplicate ids: every consumer keys
    /// runs and references by id. Refuses an empty list too: a run over no samples would print
    /// an empty report and exit 0. The file shape is told by its first byte, so a sample's own
    /// error reaches the caller.
    public static func decode(_ data: Data, style: WritingStyle) throws -> [CleanupBenchmarkSample] {
        let decoder = JSONDecoder()
        let body = data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data
        let firstByte = body.first { !" \t\r\n".utf8.contains($0) }
        let entries = firstByte == UInt8(ascii: "[")
            ? try decoder.decode([CleanupBenchmarkSampleEntry].self, from: data)
            : try decoder.decode(FileShape.self, from: data).samples
        let samples = entries.map { $0.sample(style: style) }
        var seen = Set<String>()
        if let duplicate = samples.first(where: { !seen.insert($0.id).inserted }) {
            throw CleanupBenchmarkCommandError.duplicateSampleId(duplicate.id)
        }
        guard !samples.isEmpty else {
            throw CleanupBenchmarkCommandError.noSamples
        }
        return samples
    }
}

public enum CleanupBenchmarkEnvFile {
    public static func parse(_ text: String) -> [String: String] {
        var values: [String: String] = [:]
        for rawLine in text.split(whereSeparator: \.isNewline) {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            if line.hasPrefix("export ") {
                line.removeFirst("export ".count)
            }
            guard let equals = line.firstIndex(of: "=") else { continue }

            let key = line[..<equals].trimmingCharacters(in: .whitespaces)
            var value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            if value.count >= 2,
               let first = value.first,
               let last = value.last,
               (first == "\"" && last == "\"") || (first == "'" && last == "'") {
                value.removeFirst()
                value.removeLast()
            }
            if !key.isEmpty {
                values[key] = value
            }
        }
        return values
    }
}

public enum CleanupBenchmarkDefaults {
    public static let defaultSamplesPath = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Benchmarks/cleanup/slovo-cleanup-v1.json")
        .path

    public static func samples(
        style: WritingStyle,
        readDataFile: (String) throws -> Data = { try Data(contentsOf: URL(fileURLWithPath: $0)) }
    ) throws -> [CleanupBenchmarkSample] {
        try CleanupBenchmarkSampleLoader.decode(readDataFile(defaultSamplesPath), style: style)
    }
}
