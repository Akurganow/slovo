import Foundation

public struct CleanupBenchmarkSummary: Equatable, Sendable {
    public let candidateName: String
    public let runCount: Int
    /// Runs with at least one failure code: provider error, empty output, benchmark judge error.
    public let errorCount: Int
    public let medianMilliseconds: Double
    public let p95Milliseconds: Double
    /// The slowest of the runs the percentiles read.
    public let maxMilliseconds: Double
    public let means: CleanupBenchmarkMeans
    /// The sum of what the row's runs cost, kept ones included; nil when no run names a cost.
    public let costUSD: Double?

    /// The columns after the leading names: runs, failed runs, latency, means, cost.
    fileprivate var columns: [String] {
        [
            "\(runCount)",
            "\(errorCount)",
            CleanupBenchmarkReportFormatter.format(medianMilliseconds),
            CleanupBenchmarkReportFormatter.format(p95Milliseconds),
            CleanupBenchmarkReportFormatter.format(maxMilliseconds),
            CleanupBenchmarkReportFormatter.format(means.fuzzy),
            CleanupBenchmarkReportFormatter.format(means.embedding),
            CleanupBenchmarkReportFormatter.format(means.jev),
            costUSD.map { String(format: "%.6f", $0) } ?? "",
        ]
    }
}

/// One row of the category breakdown: a category, or a language code.
public struct CleanupBenchmarkCategorySummary: Equatable, Sendable {
    public let label: String
    public let summary: CleanupBenchmarkSummary
}

extension [CleanupBenchmarkRun] {
    /// The groups the bar and the breakdown judge apart: each category, then each language of the
    /// two language categories (`translation` gets no row per target: a target has one or two
    /// samples, and a two-sample row fails only when both miss). Each part sorted by label.
    func rowGroups() -> [(label: String, runs: [CleanupBenchmarkRun])] {
        let categories = Set(map(\.sampleCategory)).sorted { $0.rawValue < $1.rawValue }
        let spoken = filter { [.languages, .mixedLanguages].contains($0.sampleCategory) }
        let languages = Set(spoken.compactMap(\.sampleLanguage)).sorted()
        return categories.map { category in (category.rawValue, filter { $0.sampleCategory == category }) }
            + languages.map { language in (language, spoken.filter { $0.sampleLanguage == language }) }
    }
}

/// Mean coefficients over the runs that have them; nil when no run does.
public struct CleanupBenchmarkMeans: Equatable, Sendable {
    public let fuzzy: Double?
    public let embedding: Double?
    public let jev: Double?

    init(_ runs: [CleanupBenchmarkRun]) {
        func mean(_ values: [Double]) -> Double? {
            values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        }
        fuzzy = mean(runs.compactMap(\.scores.fuzzy))
        embedding = mean(runs.compactMap(\.scores.embedding))
        jev = mean(runs.compactMap(\.scores.jev))
    }
}

public struct CleanupBenchmarkReport: Equatable, Sendable {
    public let runs: [CleanupBenchmarkRun]
    /// Nil when the benchmark judge did not run.
    public let judge: CleanupBenchmarkJudgeInfo?
    /// One per judged candidate; empty without a baseline.
    public let verdicts: [CleanupBenchmarkVerdict]

    public init(
        runs: [CleanupBenchmarkRun],
        judge: CleanupBenchmarkJudgeInfo? = nil,
        verdicts: [CleanupBenchmarkVerdict] = []
    ) {
        self.runs = runs
        self.judge = judge
        self.verdicts = verdicts
    }

    public var summaries: [CleanupBenchmarkSummary] {
        let names = runs.map(\.candidateName).uniqued()
        return names.map { candidateName in
            Self.summary(of: runs.filter { $0.candidateName == candidateName }, candidateName: candidateName)
        }
    }

    public var categorySummaries: [CleanupBenchmarkCategorySummary] {
        runs.map(\.candidateName).uniqued().sorted().flatMap { candidateName in
            runs.filter { $0.candidateName == candidateName }.rowGroups().map { group in
                CleanupBenchmarkCategorySummary(
                    label: group.label, summary: Self.summary(of: group.runs, candidateName: candidateName)
                )
            }
        }
    }

    /// True when a run carries a failure code.
    public var hasRunFailure: Bool {
        runs.contains { !$0.failures.isEmpty }
    }

    /// True when a candidate failed the bar against its own baseline entry. A fail against
    /// the fallback entry is not a degradation: the candidate has no history there.
    public var degraded: Bool {
        verdicts.contains { !$0.passed && $0.baselineName == $0.candidateName }
    }

    private static func summary(of candidateRuns: [CleanupBenchmarkRun], candidateName: String) -> CleanupBenchmarkSummary {
        let durations = candidateRuns
            .filter { $0.errorKind == nil }
            .map(\.durationNanoseconds)
            .sorted()
        return CleanupBenchmarkSummary(
            candidateName: candidateName,
            runCount: candidateRuns.count,
            errorCount: candidateRuns.filter { !$0.failures.isEmpty }.count,
            medianMilliseconds: percentile(durations, percentile: 0.5),
            p95Milliseconds: percentile(durations, percentile: 0.95),
            maxMilliseconds: durations.last.map { Double($0) / 1_000_000 } ?? 0,
            means: CleanupBenchmarkMeans(candidateRuns),
            costUSD: candidateRuns.compactMap(\.costUSD).reduce(nil) { ($0 ?? 0) + $1 }
        )
    }

    private static func percentile(_ nanoseconds: [UInt64], percentile: Double) -> Double {
        guard !nanoseconds.isEmpty else { return 0 }
        let bounded = min(max(percentile, 0), 1)
        let index = Int((Double(nanoseconds.count - 1) * bounded).rounded(.up))
        return Double(nanoseconds[index]) / 1_000_000
    }
}

public enum CleanupBenchmarkReportFormatter {
    public static func render(_ report: CleanupBenchmarkReport) -> String {
        let header = "candidate,runs,failed_runs,p50_ms,p95_ms,max_ms,fuzzy,embedding,jev,cost_usd"
        let rows = report.summaries.map { summary in
            [summary.candidateName] + summary.columns
        }
        var lines = [header] + rows.map { $0.joined(separator: ",") }
        if let judge = report.judge {
            lines.append("")
            lines.append("judge_models,judge_cost_usd")
            lines.append([
                Set(report.runs.flatMap(\.scores.models)).sorted().joined(separator: "|"),
                String(format: "%.6f", judge.costUSD),
            ].joined(separator: ","))
        }
        if !report.verdicts.isEmpty {
            lines.append("")
            lines.append(renderVerdicts(report))
        }
        return lines.joined(separator: "\n")
    }

    /// Per candidate and per row (overall, each category, each language): samples, misses, allowed
    /// misses, dropped repetitions above the entry's slack plus the floor on any coefficient, means,
    /// verdict.
    private static func renderVerdicts(_ report: CleanupBenchmarkReport) -> String {
        let header = "candidate,baseline,category,samples,misses,allowed_misses,dropped_outside,fuzzy,embedding,jev,verdict"
        let rows = report.verdicts.flatMap { verdict in
            verdict.rows.map { row -> String in
                [
                    verdict.candidateName,
                    verdict.baselineName,
                    row.label ?? "all",
                    "\(row.samples)",
                    "\(row.misses)",
                    "\(row.allowedMisses)",
                    "\(row.droppedOutside)",
                    format(row.means.fuzzy),
                    format(row.means.embedding),
                    format(row.means.jev),
                    row.passed ? "pass" : "fail",
                ].joined(separator: ",")
            }
        }
        return ([header] + rows).joined(separator: "\n")
    }

    public static func renderFailureBreakdown(_ report: CleanupBenchmarkReport) -> String {
        let header = "candidate,sample_index,failure,runs"
        var counts: [FailureBreakdownKey: Int] = [:]
        for run in report.runs {
            for failure in run.failures {
                let key = FailureBreakdownKey(
                    candidateName: run.candidateName,
                    sampleIndex: run.sampleIndex,
                    failure: failure
                )
                counts[key, default: 0] += 1
            }
        }

        let rows = counts.keys.sorted().map { key in
            [
                key.candidateName,
                "\(key.sampleIndex)",
                key.failure,
                "\(counts[key, default: 0])",
            ].joined(separator: ",")
        }
        return ([header] + rows).joined(separator: "\n")
    }

    public static func renderCategoryBreakdown(_ report: CleanupBenchmarkReport) -> String {
        let header = "candidate,category,runs,failed_runs,p50_ms,p95_ms,max_ms,fuzzy,embedding,jev,cost_usd"
        let rows = report.categorySummaries.map { summary in
            [summary.summary.candidateName, summary.label] + summary.summary.columns
        }
        return ([header] + rows.map { $0.joined(separator: ",") }).joined(separator: "\n")
    }

    fileprivate static func format(_ value: Double?) -> String {
        value.map { String(format: "%.3f", $0) } ?? ""
    }

    fileprivate static func format(_ milliseconds: Double) -> String {
        String(format: "%.1f", milliseconds)
    }
}

private struct FailureBreakdownKey: Comparable, Hashable {
    let candidateName: String
    let sampleIndex: Int
    let failure: String

    static func < (lhs: FailureBreakdownKey, rhs: FailureBreakdownKey) -> Bool {
        if lhs.candidateName != rhs.candidateName {
            return lhs.candidateName < rhs.candidateName
        }
        if lhs.sampleIndex != rhs.sampleIndex {
            return lhs.sampleIndex < rhs.sampleIndex
        }
        return lhs.failure < rhs.failure
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
