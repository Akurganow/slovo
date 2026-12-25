/// The dropdown's live status line as data. A menu rebuild renders it again, so
/// the line the user is looking at survives the rebuild.
public enum StatusLine: Equatable, Sendable {
    /// The hold-to-talk hint, which doubles as the idle status.
    case idle
    /// The gate is `ModelGate.loading`, and presses are refused.
    case preparingSpeechModel
    case recording
    case processing
    case message(StatusMessage)

    /// Whether the line shows a persistent notice, which stays until the next
    /// dictation starts. Key-up, a brief notice, settling and a flash's reset read this
    /// from the line on screen, so a no-speech flash after a failed mute does not wipe
    /// "Sound Not Muted".
    public var isPersistentNotice: Bool {
        if case .message(let message) = self { return message.isPersistentNotice }
        return false
    }

    /// Whether the dictation menu shows its keyboard control request: only while the
    /// line says that permission is denied, so the way to grant it appears with the reason.
    public var offersKeyboardControlRequest: Bool {
        self == .message(.accessibilityDenied)
    }

    /// The row's text. `idleTrigger` is the key the idle hint tells the user to hold.
    public func text(idleTrigger: HotkeyTrigger) -> String {
        switch self {
        case .idle:
            return DictationMenu.idleStatusLine(trigger: idleTrigger)
        case .preparingSpeechModel:
            return "Preparing Speech Model"
        case .recording:
            return "Recording"
        case .processing:
            return "Processing"
        case .message(let message):
            return Self.title(for: message)
        }
    }

    private static func title(for message: StatusMessage) -> String {
        switch message {
        case .cleanupUnavailableInsertedAsSpoken:
            return "Inserted as Spoken"
        case .accessibilityDenied:
            return "Keyboard Control Denied"
        case .transcriptionFailed:
            return "Transcription Failed"
        case .secureFieldActive:
            return "Secure Field Active"
        case .injectionFailed:
            return "Insertion Failed"
        case .microphoneUnavailable:
            return "Microphone Unavailable"
        case .noSpeechDetected:
            // The empty-result surface is glyph-only; this title exists for switch
            // exhaustiveness and is never placed on the status line (see
            // AppDelegate.showStatus).
            return "No Speech"
        case .outputMuteFailed:
            return "Sound Not Muted"
        case .outputRestoreFailed:
            return "Could Not Restore Sound"
        }
    }
}
