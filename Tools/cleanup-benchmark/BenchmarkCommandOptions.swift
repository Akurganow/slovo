import Foundation
import SlovoCore

public struct CleanupBenchmarkCommandOptions: Equatable, Sendable {
    public var providers: String
    public var envFile: String?
    public var samplesPath: String?
    /// Nil when not given: 1, or `bar.repetitions` under `--baseline` or `--write-baseline`.
    public var repetitions: Int?
    public var warmupRepetitions: Int
    public var style: WritingStyle
    public var failureBreakdown: Bool
    public var categoryBreakdown: Bool
    public var judge: Bool
    public var baselinePath: String?
    /// The candidate whose baseline entry judges a candidate that has none.
    public var baselineCandidate: String
    public var writeBaselinePath: String?
    public var outputsFilePath: String?

    public init(
        providers: String = "openrouter:\(Config.defaultOpenRouterModel),passthrough",
        envFile: String? = nil,
        samplesPath: String? = nil,
        repetitions: Int? = nil,
        warmupRepetitions: Int = 0,
        style: WritingStyle = .casual,
        failureBreakdown: Bool = false,
        categoryBreakdown: Bool = false,
        judge: Bool = false,
        baselinePath: String? = nil,
        baselineCandidate: String = "openrouter:\(Config.defaultOpenRouterModel)",
        writeBaselinePath: String? = nil,
        outputsFilePath: String? = nil
    ) {
        self.providers = providers
        self.envFile = envFile
        self.samplesPath = samplesPath
        self.repetitions = repetitions
        self.warmupRepetitions = warmupRepetitions
        self.style = style
        self.failureBreakdown = failureBreakdown
        self.categoryBreakdown = categoryBreakdown
        self.judge = judge
        self.baselinePath = baselinePath
        self.baselineCandidate = baselineCandidate
        self.writeBaselinePath = writeBaselinePath
        self.outputsFilePath = outputsFilePath
    }

    public static func parse(_ arguments: ArraySlice<String>) throws -> CleanupBenchmarkCommandOptions {
        var options = CleanupBenchmarkCommandOptions()
        var iterator = arguments.makeIterator()
        var baselineCandidateGiven = false
        while let argument = iterator.next() {
            switch argument {
            case "--providers":
                options.providers = try value(after: argument, from: &iterator)
            case "--env-file":
                options.envFile = try value(after: argument, from: &iterator)
            case "--samples":
                options.samplesPath = try value(after: argument, from: &iterator)
            case "--repetitions":
                let value = try value(after: argument, from: &iterator)
                guard let parsed = Int(value), parsed > 0 else {
                    throw CleanupBenchmarkCommandError.invalidValue(argument, value)
                }
                options.repetitions = parsed
            case "--warmup-repetitions":
                let value = try value(after: argument, from: &iterator)
                guard let parsed = Int(value), parsed >= 0 else {
                    throw CleanupBenchmarkCommandError.invalidValue(argument, value)
                }
                options.warmupRepetitions = parsed
            case "--style":
                let value = try value(after: argument, from: &iterator)
                guard let parsed = WritingStyle(rawValue: value) else {
                    throw CleanupBenchmarkCommandError.invalidValue(argument, value)
                }
                options.style = parsed
            case "--failure-breakdown":
                options.failureBreakdown = true
            case "--category-breakdown":
                options.categoryBreakdown = true
            case "--judge":
                options.judge = true
            case "--baseline":
                options.baselinePath = try value(after: argument, from: &iterator)
            case "--baseline-candidate":
                options.baselineCandidate = try value(after: argument, from: &iterator)
                baselineCandidateGiven = true
            case "--write-baseline":
                options.writeBaselinePath = try value(after: argument, from: &iterator)
            case "--outputs-file":
                options.outputsFilePath = try value(after: argument, from: &iterator)
            case "--help", "-h":
                throw CleanupBenchmarkCommandError.helpRequested
            default:
                throw CleanupBenchmarkCommandError.unknownArgument(argument)
            }
        }
        try options.validate(baselineCandidateGiven: baselineCandidateGiven)
        return options
    }

    private func validate(baselineCandidateGiven: Bool) throws {
        if !judge {
            for (flag, given) in [("--baseline", baselinePath != nil), ("--write-baseline", writeBaselinePath != nil)]
            where given {
                throw CleanupBenchmarkCommandError.requires(flag, "--judge")
            }
        }
        if baselineCandidateGiven, baselinePath == nil {
            throw CleanupBenchmarkCommandError.requires("--baseline-candidate", "--baseline")
        }
    }

    public func environment(
        processEnvironment: [String: String],
        readTextFile: (String) throws -> String
    ) throws -> [String: String] {
        var merged = processEnvironment
        if let envFile {
            for (key, value) in CleanupBenchmarkEnvFile.parse(try readTextFile(envFile)) {
                merged[key] = value
            }
        }
        return merged
    }

    public func samplesData(readDataFile: (String) throws -> Data) throws -> Data {
        try readDataFile(samplesPath ?? CleanupBenchmarkDefaults.defaultSamplesPath)
    }

    private static func value(
        after argument: String,
        from iterator: inout ArraySlice<String>.Iterator
    ) throws -> String {
        guard let value = iterator.next(), !value.hasPrefix("--"), value != "-h" else {
            throw CleanupBenchmarkCommandError.missingValue(argument)
        }
        return value
    }
}

public enum CleanupBenchmarkCommandError: Error, CustomStringConvertible, Equatable, Sendable {
    case helpRequested
    case invalidValue(String, String)
    case missingValue(String)
    case unknownArgument(String)
    case requires(String, String)
    case noBaselineEntry(String, String)
    case baselineDatasetMismatch(String)
    case baselineJudgeMismatch(String)
    case baselineStyleMismatch(entry: String, style: String)
    case baselineSchemeMismatch(String)
    case repetitionsMismatch(given: Int, required: Int)
    case outputsFileDatasetMismatch
    case outputsFileStyleMismatch(String)
    case outputsFileIsAnotherInput(String)
    case duplicateSampleId(String)
    case noSamples
    case outputsFilePromptMismatch
    case baselineUnreadable(String)
    case invalidJudgeSettings

    /// A baseline entry recorded on another dataset, judge, scheme or style.
    public var isStaleBaseline: Bool {
        switch self {
        case .baselineDatasetMismatch, .baselineJudgeMismatch, .baselineSchemeMismatch, .baselineStyleMismatch:
            true
        case .helpRequested, .invalidValue, .missingValue, .unknownArgument, .requires, .noBaselineEntry,
             .repetitionsMismatch, .outputsFileDatasetMismatch, .outputsFileStyleMismatch,
             .outputsFileIsAnotherInput, .duplicateSampleId, .noSamples, .outputsFilePromptMismatch,
             .baselineUnreadable, .invalidJudgeSettings:
            false
        }
    }

    public var description: String {
        switch self {
        case .helpRequested:
            return "help requested"
        case .invalidValue(let argument, let value):
            return "invalid value for \(argument): \(value)"
        case .missingValue(let argument):
            return "missing value after \(argument)"
        case .unknownArgument(let argument):
            return "unknown argument: \(argument)"
        case .requires(let flag, let other):
            return "\(flag) requires \(other)"
        case .noBaselineEntry(let candidate, let fallback):
            return "baseline has no entry for \(candidate) or for the fallback \(fallback)"
        case .baselineDatasetMismatch(let entry):
            return "baseline entry \(entry) was recorded on a different dataset file; rewrite it with --write-baseline"
        case .baselineJudgeMismatch(let entry):
            return "baseline entry \(entry) was recorded with different judge settings (jev or embedding in judge.json); "
                + "rewrite it with --write-baseline"
        case .baselineSchemeMismatch(let entry):
            return "baseline entry \(entry) was recorded with other repetitions or dropWorst than the bar in judge.json; "
                + "rewrite it with --write-baseline"
        case .baselineStyleMismatch(let entry, let style):
            return "baseline entry \(entry) was recorded with --style \(style); use that style or rewrite it with --write-baseline"
        case .repetitionsMismatch(let given, let required):
            return "--baseline and --write-baseline need --repetitions \(required) (bar.repetitions in judge.json), not \(given); "
                + "leave --repetitions out to use it"
        case .outputsFileDatasetMismatch:
            return "the outputs file was written for other sample ids, raws or translation targets, or in an older format; name a new --outputs-file"
        case .outputsFileIsAnotherInput(let other):
            return "--outputs-file names the same file as \(other); name a separate file for the outputs"
        case .duplicateSampleId(let id):
            return "the sample file holds the id \(id) more than once; every sample needs its own id"
        case .noSamples:
            return "the sample file holds no samples, so there is nothing to run; give it at least one sample"
        case .outputsFilePromptMismatch:
            return "the outputs file was written under another cleanup prompt; name a new --outputs-file"
        case .outputsFileStyleMismatch(let style):
            return "the outputs file was written with --style \(style); use that style or name a new --outputs-file"
        case .baselineUnreadable(let path):
            return "\(path) is not a baseline in the current format; "
                + "write it again with --write-baseline to a path that does not exist yet"
        case .invalidJudgeSettings:
            return "judge.json needs at least one Jev repeat, at least one Jev question, a bar.dropWorst of 0 or more, "
                + "a bar.repetitions above bar.dropWorst, and a bar.overallAllowance, bar.groupAllowance and bar.floors from 0 to 1"
        }
    }
}
