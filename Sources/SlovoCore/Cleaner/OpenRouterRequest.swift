/// OpenRouter Chat Completions request body for text-only cleanup.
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
    let sessionID: String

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

        let message: Message?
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

    // Whitespace-only is no reply. Never trim: the model's text is returned as it is.
    var firstText: String? {
        for choice in choices ?? [] {
            if let content = choice.message?.content, content.hasVisibleCharacter {
                return content
            }
        }
        return nil
    }
}
