import Testing

import SlovoCore

// The status row's copy, owned by SlovoCore so a menu rebuild renders the line the
// user is looking at.
@Suite("Status line")
struct StatusLineTests {
    /// Each status message renders its fixed title.
    /// Stated sensitivity: change one title → RED; exactness is the requirement
    /// (the copy is user-facing).
    @Test
    func messagesKeepTheirTitles() {
        let titles: [(StatusMessage, String)] = [
            (.cleanupUnavailableInsertedAsSpoken, "Inserted as Spoken"),
            (.accessibilityDenied, "Keyboard Control Denied"),
            (.transcriptionFailed, "Transcription Failed"),
            (.secureFieldActive, "Secure Field Active"),
            (.injectionFailed, "Insertion Failed"),
            (.microphoneUnavailable, "Microphone Unavailable"),
            (.noSpeechDetected, "No Speech"),
            (.outputMuteFailed, "Sound Not Muted"),
            (.outputRestoreFailed, "Could Not Restore Sound"),
        ]
        for (message, title) in titles {
            #expect(StatusLine.message(message).text(idleTrigger: .fn) == title)
        }
    }

    /// Only "Keyboard Control Denied" offers the request row, so the dictation menu
    /// shows a way to grant the permission exactly while the line names it.
    /// Stated sensitivity: return false for every line, or true for another
    /// message → RED.
    @Test
    func onlyKeyboardControlDeniedOffersTheRequest() {
        #expect(StatusLine.message(.accessibilityDenied).offersKeyboardControlRequest)
        #expect(!StatusLine.idle.offersKeyboardControlRequest)
        #expect(!StatusLine.message(.injectionFailed).offersKeyboardControlRequest)
    }

    /// Only a line that shows a persistent notice counts as one, so a flash's reset
    /// keeps "Sound Not Muted" and still clears "Inserted as Spoken".
    /// Stated sensitivity: return false for every line, or true for every message
    /// → RED.
    @Test
    func onlyAPersistentMessageLineIsPersistent() {
        #expect(StatusLine.message(.outputMuteFailed).isPersistentNotice)
        #expect(StatusLine.message(.outputRestoreFailed).isPersistentNotice)
        #expect(StatusLine.message(.microphoneUnavailable).isPersistentNotice)
        #expect(!StatusLine.message(.cleanupUnavailableInsertedAsSpoken).isPersistentNotice)
        #expect(!StatusLine.message(.noSpeechDetected).isPersistentNotice)
        #expect(!StatusLine.idle.isPersistentNotice)
        #expect(!StatusLine.recording.isPersistentNotice)
        #expect(!StatusLine.processing.isPersistentNotice)
    }

    /// The progress words the row shows while the speech model loads and while a
    /// dictation runs. With `messagesKeepTheirTitles` it pins every non-idle line
    /// exactly.
    /// Stated sensitivity: add a "Status: " prefix, or change any of them → RED.
    @Test
    func progressWordsKeepTheirCopy() {
        #expect(StatusLine.preparingSpeechModel.text(idleTrigger: .fn) == "Preparing Speech Model")
        #expect(StatusLine.recording.text(idleTrigger: .fn) == "Recording")
        #expect(StatusLine.processing.text(idleTrigger: .fn) == "Processing")
    }

    /// The idle line IS the hold-to-talk hint, built from the configured key's
    /// display name, not its wire value.
    /// Stated sensitivity: render a fixed key, or the wire value → RED.
    @Test
    func idleLineUsesTriggerDisplayName() {
        #expect(StatusLine.idle.text(idleTrigger: .rightCommand) == "Hold Right ⌘ to talk")
        #expect(StatusLine.idle.text(idleTrigger: .rightOption) == "Hold Right ⌥ to talk")
        #expect(StatusLine.idle.text(idleTrigger: .leftOption) == "Hold Left ⌥ to talk")
        #expect(DictationMenu.idleStatusLine(trigger: .rightCommand) == "Hold Right ⌘ to talk")
    }
}
