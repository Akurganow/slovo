import Carbon.HIToolbox

/// Real `InputSourceLanguageReading` backed by the active keyboard input source
/// (Text Input Sources). Reads on demand each dictation; needs no permission or
/// entitlement. Stateless, so `Sendable` is safe. The read must happen on the main
/// actor (the caller hops there).
public struct SystemInputSourceLanguageReader: InputSourceLanguageReading {
    public init() {}

    public func currentPrimaryLanguage() -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else {
            return nil
        }
        guard let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else {
            return nil
        }
        let languages = Unmanaged<CFArray>.fromOpaque(value).takeUnretainedValue() as? [String]
        return Self.primaryLanguage(of: languages ?? [])
    }

    /// The first code, or nil when it is empty. macOS gives an empty first code for a
    /// layout intended for no language, such as Unicode Hex Input
    /// (`kTISPropertyInputSourceLanguages` in `TextInputSources.h`, macOS 27.0 SDK); the
    /// codes after it are the languages the layout can type, not the one it is for.
    static func primaryLanguage(of languages: [String]) -> String? {
        guard let first = languages.first, !first.isEmpty else {
            return nil
        }
        return first
    }
}
