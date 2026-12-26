import Foundation
import os

/// Reaches a cleanup model through OpenRouter's OpenAI-compatible Chat
/// Completions API.
struct OpenRouterProvider: CleanupProvider {
    // Internal so a test calls the factory the production init chose. `OpenRouterTransport.post`
    // invalidates each session it returns.
    let makeSession: @Sendable (TimeInterval) -> URLSession
    private let keyProvider: OpenRouterKeyProvider

    // Latency mark and failure sink for the post-key-up cleanup step, on the same
    // subsystem/category as the orchestrator and paste injector so one `log show`
    // predicate spans the whole key-up → inserted timeline. Carries the HTTP
    // status and durations, which only this transport knows; the route's
    // redaction-safe log carries the outcome.
    private static let diagnosticLog = Logger(subsystem: "com.slovo.app", category: "dictation")

    static let endpoint = URL(string: "https://openrouter.ai/api/v1/chat/completions")!

    // OpenRouter's sticky routing hashes the first system and first non-system message,
    // here the transcript, so without a key each dictation starts a new route and a cache
    // warmed on one provider is missed on the next. A session_id is the routing key itself.
    // One constant for every install, so it identifies nobody.
    // Source: OpenRouter documentation, "Prompt Caching", "Provider Sticky Routing"
    // (https://openrouter.ai/docs/guides/best-practices/prompt-caching.md; no published revision).
    private static let sessionID = "slovo-cleanup"

    init(keyProvider: OpenRouterKeyProvider) {
        self.init(makeSession: OpenRouterTransport.session(timeLimit:), keyProvider: keyProvider)
    }

    // Internal so tests can pass a stub session factory.
    init(makeSession: @escaping @Sendable (TimeInterval) -> URLSession, keyProvider: OpenRouterKeyProvider) {
        self.makeSession = makeSession
        self.keyProvider = keyProvider
    }

    func reply(to prompt: CleanupPrompt) async throws -> CleanupReply {
        let key: String
        do {
            key = try keyProvider.apiKey()
        } catch {
            let failure = CleanupError.missingKey
            Self.logFailure(failureKind: failure.logToken, failureStatus: "none", failureMs: 0)
            throw failure
        }

        let body = OpenRouterRequest(
            model: prompt.model,
            messages: Self.messages(for: prompt),
            temperature: 0,
            // Cleanup is a constrained rewrite; provider-default reasoning (on for
            // some catalog models) only adds key-up latency.
            reasoning: OpenRouterRequest.Reasoning(effort: "none"),
            sessionID: Self.sessionID
        )
        let encodedBody = try JSONEncoder().encode(body)

        let data: Data
        let response: URLResponse
        // Latency mark: the OpenRouter round-trip — the network portion of the
        // post-key-up cleanup step, timed around the existing `data` await and
        // emitted once the request completes.
        let requestStartUptime = ProcessInfo.processInfo.systemUptime
        do {
            (data, response) = try await OpenRouterTransport.post(
                encodedBody, to: Self.endpoint, key: key, over: makeSession(prompt.deadline)
            )
        } catch let error as URLError {
            let failure = Self.transportFailure(error)
            Self.logFailure(
                failureKind: failure.logToken,
                failureStatus: "none",
                failureMs: Self.elapsedMs(since: requestStartUptime)
            )
            throw failure
        }
        let requestMs = Self.elapsedMs(since: requestStartUptime)
        Self.diagnosticLog.info(
            """
            cleanup.request ms=\(requestMs, privacy: .public)
            """
        )

        guard let http = response as? HTTPURLResponse else {
            let failure = CleanupError.badResponse
            Self.logFailure(failureKind: failure.logToken, failureStatus: "none", failureMs: requestMs)
            throw failure
        }

        if http.statusCode == 429 {
            let retryAfter = http.value(forHTTPHeaderField: "retry-after").flatMap(TimeInterval.init)
            let failure = CleanupError.rateLimited(retryAfter: retryAfter)
            Self.logFailure(failureKind: failure.logToken, failureStatus: "\(http.statusCode)", failureMs: requestMs)
            throw failure
        }
        if http.statusCode >= 400 {
            let failure = http.statusCode == 404 ? CleanupError.modelUnavailable : CleanupError.refused
            Self.logFailure(failureKind: failure.logToken, failureStatus: "\(http.statusCode)", failureMs: requestMs)
            throw failure
        }

        guard let decoded = try? JSONDecoder().decode(OpenRouterResponse.self, from: data),
              let cleaned = decoded.firstText
        else {
            // Its own word, not `.noText`'s "apiError": the readable line tells an
            // unreadable reply from a refusal.
            Self.logFailure(failureKind: "undecodable", failureStatus: "\(http.statusCode)", failureMs: requestMs)
            throw CleanupError.noText
        }
        if decoded.answerChoice?.breakOff != nil {
            let failure = CleanupError.incomplete
            Self.logFailure(failureKind: failure.logToken, failureStatus: "\(http.statusCode)", failureMs: requestMs)
            throw failure
        }

        return CleanupReply(text: cleaned, costUSD: decoded.cost)
    }

    // Anthropic models cache only at a cache_control marker. An OpenAI model's implicit
    // breakpoint stands at the end of the user message, so without a marker it writes a new entry on every
    // dictation and reads none. OpenRouter turns the marker into an explicit breakpoint after
    // the system message (explicit OpenAI caching covers GPT-5.6 and later). Other vendors get
    // no marker. In a run through OpenRouter with the vocabulary still in the system message,
    // six calls per model, a
    // marked qwen/qwen3.8-flash request wrote about 3,480 cache tokens on every call and read
    // none, while an unmarked one read 3,328; deepseek/deepseek-v4.1-flash and
    // xiaomi/mimo-v2.6-flash read theirs with or without a marker; an older OpenAI model,
    // openai/gpt-4.1-mini, accepted the marked request and read its own cache. Pull request
    // 277 holds the full record.
    // Sources: OpenRouter documentation, "Prompt Caching", "Anthropic Claude" and "OpenAI"
    // sections (https://openrouter.ai/docs/guides/best-practices/prompt-caching.md; no
    // published revision); OpenAI documentation, "Prompt caching"
    // (https://developers.openai.com/api/docs/guides/prompt-caching.md; no published revision).
    private static func sendsCacheMarker(_ model: String) -> Bool {
        model.hasPrefix("anthropic/") || model.hasPrefix("openai/")
    }

    private static func messages(for prompt: CleanupPrompt) -> [OpenRouterRequest.Message] {
        let first = [
            OpenRouterRequest.Message(role: "system", content: systemContent(for: prompt)),
            OpenRouterRequest.Message(role: "user", content: .text(prompt.userText)),
        ]
        guard let revision = prompt.revision else { return first }
        return first + [
            OpenRouterRequest.Message(role: "assistant", content: .text(revision.previousAnswer)),
            OpenRouterRequest.Message(role: "user", content: .text(revision.message)),
        ]
    }

    /// The system message holds nothing of the dictation, so the whole of it is the marked part.
    private static func systemContent(for prompt: CleanupPrompt) -> OpenRouterRequest.Content {
        guard sendsCacheMarker(prompt.model) else {
            return .text(prompt.systemText)
        }
        return .parts([OpenRouterRequest.Part(text: prompt.systemText, cacheControl: OpenRouterRequest.CacheControl())])
    }

    /// Names a cleanup failure on the readable log: which failure, the provider's
    /// HTTP status when it answered, and how long the attempt took. The route's
    /// outcome lines are redacted, and `cleanup.request` is emitted before the
    /// status is known, so without this a refused or rate-limited request reads
    /// exactly like a fast success. The response body, the prompt, the transcript
    /// and the key never reach here.
    private static func logFailure(failureKind: String, failureStatus: String, failureMs: Int) {
        diagnosticLog.error(
            """
            cleanup.failure kind=\(failureKind, privacy: .public) \
            status=\(failureStatus, privacy: .public) ms=\(failureMs, privacy: .public)
            """
        )
    }

    private static func transportFailure(_ error: URLError) -> CleanupError {
        switch error.code {
        case .timedOut:
            .timedOut
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
             .internationalRoamingOff, .callIsActive:
            .offline
        case .secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
             .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid, .clientCertificateRejected:
            .tls
        default:
            .transport
        }
    }

    private static func elapsedMs(since startUptime: TimeInterval) -> Int {
        Int((ProcessInfo.processInfo.systemUptime - startUptime) * 1_000)
    }
}
