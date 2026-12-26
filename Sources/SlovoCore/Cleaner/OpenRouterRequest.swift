import Foundation

/// How a cleanup, a check or a pronunciation request reaches OpenRouter. The callers write the log lines.
enum OpenRouterTransport {
    // One session per request: the resource timer bounds the whole request, and it belongs to
    // the session's configuration. An idle timer alone lets a trickling reply hold the
    // pipeline, and every press is refused until it ends. Both timers take the one number so
    // it states the request's limit; the resource timer alone already fires first.
    // Apple's NSURLSession.h (macOS 27.2 SDK),
    // timeoutIntervalForResource: "This property determines the resource timeout interval for
    // all tasks within sessions based on this configuration." and "The resource timer starts
    // when the request is initiated and counts until either the request completes or this
    // timeout interval is reached, whichever comes first."
    // No disk cache: a cleanup reply holds the user's words.
    static func session(timeLimit: TimeInterval) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeLimit
        configuration.timeoutIntervalForResource = timeLimit
        return URLSession(configuration: configuration)
    }

    /// Sends `body` once and invalidates `session` when the request ends, however it ends.
    static func post(_ body: Data, to endpoint: URL, key: String, over session: URLSession) async throws -> (Data, URLResponse) {
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "authorization")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue("https://github.com/Akurganow/slovo", forHTTPHeaderField: "HTTP-Referer")
        request.setValue("Slovo", forHTTPHeaderField: "X-Title")
        request.httpBody = body
        return try await session.data(for: request)
    }
}

/// OpenRouter Chat Completions request body for text alone.
struct OpenRouterRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: Content
    }

    /// A message's content: one string, or the text parts a provider can cache on.
    enum Content: Encodable {
        case text(String)
        case parts([Part])

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .text(let text):
                try container.encode(text)
            case .parts(let parts):
                try container.encode(parts)
            }
        }
    }

    struct Part: Encodable {
        let type = "text"
        let text: String
        let cacheControl: CacheControl?

        private enum CodingKeys: String, CodingKey {
            case type, text
            case cacheControl = "cache_control"
        }
    }

    struct CacheControl: Encodable {
        let type = "ephemeral"
        // The one-hour lifetime is the owner's choice: a pause of up to an hour between dictations
        // keeps the cache on Anthropic models. OpenRouter drops the ttl toward OpenAI (OpenRouter
        // documentation, "Prompt Caching", https://openrouter.ai/docs/guides/best-practices/prompt-caching.md;
        // no published revision).
        let ttl = "1h"
    }

    struct Reasoning: Encodable {
        let effort: String
    }

    let model: String
    let messages: [Message]
    let temperature: Double
    let reasoning: Reasoning
    /// The sticky-routing key; nil sends none.
    let sessionID: String?

    private enum CodingKeys: String, CodingKey {
        case model, messages, temperature, reasoning
        case sessionID = "session_id"
    }
}

/// Minimal tolerant decoder for OpenRouter Chat Completions text output.
struct OpenRouterResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }

        /// The `finish_reason` values after which the text is not a whole answer: the provider
        /// failed (`error`), the text hit a limit (`length`), or a filter or a refusal ended it
        /// (`content_filter`). Slovo sends no `max_tokens`, so `length` is never a limit it set.
        /// Sources: OpenRouter documentation, no published revision. "API Reference", "Finish
        /// reason" (https://openrouter.ai/docs/api/reference/overview.md) lists the values.
        /// "Errors and Debugging" (https://openrouter.ai/docs/api/reference/errors-and-debugging.md)
        /// gives their meaning, in "Chat Completions" (`error`), "Error code transformations"
        /// (`length`) and "Content policy" (`content_filter`).
        enum BreakOff: String, Decodable {
            case error, length
            case contentFilter = "content_filter"
        }

        private enum CodingKeys: String, CodingKey {
            case message, error
            case finishReason = "finish_reason"
        }

        let message: Message?
        /// Nil when the reply ended normally. A missing, unknown or malformed reason alone counts as
        /// a normal end, so it never costs the user the answer.
        let breakOff: BreakOff?

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            message = try container.decodeIfPresent(Message.self, forKey: .message)
            // "errors during generation can still appear in the body of a 200 response, at the top
            // level or on the choice next to partial content" ("Errors and Debugging"). The choice
            // type ("API Reference", `NonStreamingChoice`) ties `error` to no `finish_reason`, so it
            // counts by itself. A non-streaming reply with a top-level one has no `choices`, so no text.
            let hasError = (try? container.decodeNil(forKey: .error)) == false
            breakOff = (try? container.decodeIfPresent(BreakOff.self, forKey: .finishReason)) ?? (hasError ? .error : nil)
        }
    }

    private struct Usage: Decodable {
        let cost: Double?
    }

    private enum CodingKeys: String, CodingKey {
        case choices, usage
    }

    let choices: [Choice]?
    /// `usage.cost`, the amount charged for the request. Nil when `usage` or its `cost` is
    /// absent or not a number: the cost never decides whether a reply is usable.
    /// Source: OpenRouter documentation, "Usage Accounting", Cost Breakdown
    /// (https://openrouter.ai/docs/guides/guides/usage-accounting.md; no published revision):
    /// "The total amount charged to your account", returned with every response.
    let cost: Double?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        choices = try container.decodeIfPresent([Choice].self, forKey: .choices)
        cost = (try? container.decodeIfPresent(Usage.self, forKey: .usage))?.cost
    }

    /// The choice whose text is the answer. Whitespace-only is no reply.
    var answerChoice: Choice? {
        choices?.first { $0.message?.content?.hasVisibleCharacter == true }
    }

    // Never trim: the model's text is returned as it is.
    var firstText: String? { answerChoice?.message?.content }
}
