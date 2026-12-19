/// One top-level entry in the status-menu dropdown, AppKit-free so the item order
/// and the dynamic status line are unit-testable. The app target renders each case
/// into an `NSMenuItem`.
public enum DictationMenuItem: Equatable, Sendable {
    /// The disabled live status line. When idle it carries the push-to-talk hint
    /// ("Hold <key> to talk") — the hint IS the idle status, so a separate "Idle"
    /// row would add nothing; non-idle states retitle the same row at runtime
    /// (e.g. "Recording").
    case status(String)
    /// A disabled informational line warning that macOS also claims the fn key, so
    /// the user can see why an fn hold misbehaves; the argument is the remedy text.
    case fnConflictNotice(String)
    /// The request for keyboard control: asks macOS for the permission, or opens its
    /// list in System Settings. Placed under the status line while that line says the
    /// permission is denied.
    case keyboardControlRequest
    /// The disabled second idle line, naming what the translate key does. It is its
    /// own case rather than more text on `status`: that row is retitled at runtime
    /// ("Recording"), which would wipe a shared line.
    case translateHint(String)
    case separator
    /// The Cleanup Model submenu; `selectedModelId` is the currently selected model
    /// id so the builder can check the right catalog row. `enabled` is false whenever
    /// cleanup is toggled off with a key present (`offByChoice`): the selector reads
    /// as unavailable — there IS a selection, it just cannot take effect — mirroring
    /// `translationLanguage`. In the no-key state the selector is not shown at all
    /// (replaced by `addOpenRouterKey`): with no key there is nothing to select.
    case cleanupModel(selectedModelId: String, enabled: Bool)
    /// The Translation Language submenu; `selected` is the currently selected
    /// target code so the renderer checks the right catalog row — mirrors
    /// `cleanupModel(selectedModelId:enabled:)`. `enabled` is false whenever cleanup
    /// is toggled off with a key present: a translate hold cannot run then, so the
    /// picker must read as unavailable rather than silently ignored. In the no-key
    /// state it is not shown at all (replaced by `addOpenRouterKey`).
    case translationLanguage(selected: String, enabled: Bool)
    /// The Clean Up Dictation switch; `isOn` drives its checkmark. Emitted only when a
    /// key is present (`on`/`offByChoice`), where the switch is always actionable — it
    /// is the way to turn cleanup on or off. In the no-key state the whole cleanup
    /// block is replaced by `addOpenRouterKey`, so an off-and-disabled toggle is
    /// unrepresentable by construction: without a key there is nothing to switch on.
    case cleanupToggle(isOn: Bool)
    /// Replaces the entire cleanup block in the no-key state: an action that opens
    /// a dedicated key-entry window so the user can add an OpenRouter key. With no
    /// key there is nothing to configure, so the switch, translate, and model items
    /// are omitted and this single affordance takes their separator-delimited slot.
    case addOpenRouterKey
    case addVocabulary
    /// The Microphone submenu. It carries no data: its rows follow the input devices
    /// and the choice in state through their own listener, so a device event never
    /// rebuilds the menu.
    case microphone
    /// The Mute Audio While Dictating switch; the argument is the current setting so the
    /// builder renders the checkmark.
    case muteWhileDictating(isOn: Bool)
    /// Audible dictation boundaries and failures; adjacent to Mute because both
    /// switches shape the session's audio behavior.
    case soundCues(isOn: Bool)
    case settings
    case quit
    /// The About Slovo entry, which opens Settings on the About pane.
    case about
}

/// The cleanup values that shape one menu build. Grouping them keeps the model's
/// boundary data-driven as new independent audio switches are added.
public struct DictationMenuCleanupConfiguration: Equatable, Sendable {
    public let selectedModelId: String
    public let translationLanguage: String
    public let availability: CleanupAvailability

    public init(
        selectedModelId: String,
        translationLanguage: String,
        availability: CleanupAvailability
    ) {
        self.selectedModelId = selectedModelId
        self.translationLanguage = translationLanguage
        self.availability = availability
    }
}

/// The header rows that follow live state rather than configuration: the status
/// line the user is looking at, whether macOS also claims the fn key, and whether
/// the line offers the keyboard control request. One value keeps `items` at five
/// parameters.
public struct DictationMenuRows: Equatable, Sendable {
    public let statusLine: String
    public let isFnKeySystemAssigned: Bool
    public let offersKeyboardControlRequest: Bool

    public init(statusLine: String, isFnKeySystemAssigned: Bool, offersKeyboardControlRequest: Bool) {
        self.statusLine = statusLine
        self.isFnKeySystemAssigned = isFnKeySystemAssigned
        self.offersKeyboardControlRequest = offersKeyboardControlRequest
    }
}

/// Builds the ordered dropdown model from the current configuration.
public enum DictationMenu {
    /// The dropdown's top-level items in display order, grouped by role so each part
    /// reads where it is expected: the header (the status line, then the keyboard
    /// control request and the fn conflict notice when each applies), then the untitled cleanup block (see
    /// `cleanupBlock`), the vocabulary block (Add Vocabulary, the Microphone submenu,
    /// then the availability-independent Mute and Sound Cues switches), and the bottom section
    /// holding Settings, then About, then Quit — each group fenced by a separator.
    /// The status row is seeded with `rows.statusLine`, the line the app shows now,
    /// so a rebuild keeps it.
    public static func items(
        hotkeys: HotkeyConfiguration,
        cleanup: DictationMenuCleanupConfiguration,
        mutesSystemAudioWhileDictating: Bool,
        playsDictationSoundCues: Bool,
        rows: DictationMenuRows
    ) -> [DictationMenuItem] {
        let notices = keyboardControlRequest(offered: rows.offersKeyboardControlRequest)
            + fnConflictNotice(hotkeys: hotkeys, isFnKeySystemAssigned: rows.isFnKeySystemAssigned)
        let header: [DictationMenuItem] = [.status(rows.statusLine)] + notices + [
            .translateHint(translateHintLine(hotkeys: hotkeys)),
        ]
        let rest: [DictationMenuItem] = [
            .separator,
        ] + cleanupBlock(
            selectedModelId: cleanup.selectedModelId,
            translationLanguage: cleanup.translationLanguage,
            availability: cleanup.availability
        ) + [
            .separator,
            .addVocabulary,
            .microphone,
            .muteWhileDictating(isOn: mutesSystemAudioWhileDictating),
            .soundCues(isOn: playsDictationSoundCues),
            .separator,
            .settings,
            .about,
            .quit,
        ]
        return header + rest
    }

    /// The idle status line — the push-to-talk hint doubling as the "ready" word.
    /// `StatusLine.idle` renders it.
    public static func idleStatusLine(trigger: HotkeyTrigger) -> String {
        "Hold \(trigger.displayName) to talk"
    }

    /// The second idle line: what the translate key does. An additional key joins a
    /// main-key hold, so it reads "Add"; a standalone key opens its own dictation, so
    /// it reads "Hold" like the main key's line. Either way the line names only the
    /// translate key — the main key already has a line of its own.
    private static func translateHintLine(hotkeys: HotkeyConfiguration) -> String {
        let key = hotkeys.translate.displayName
        switch hotkeys.translateGesture {
        case .additional: return "Add \(key) to translate"
        case .standalone: return "Hold \(key) to translate"
        }
    }

    /// Names the collision and the one setting that resolves it, so the user can act
    /// without hunting through System Settings. Public because the renderer builds
    /// the notice row up front and re-shows it as the system setting changes, so it
    /// needs the text even on a build where the notice starts out absent.
    public static let fnConflictRemedy =
        "fn also triggers a macOS action — set “Press 🌐 key to” to “Do Nothing” in System Settings ▸ Keyboard"

    private static func keyboardControlRequest(offered: Bool) -> [DictationMenuItem] {
        offered ? [.keyboardControlRequest] : []
    }

    /// The header's conflict warning, present only when an fn hold — in either role —
    /// meets a macOS assignment of the same key, the case where the hold fires the
    /// system action instead of dictating. With fn bound to neither key that
    /// assignment is harmless, so the menu never warns about a conflict the user does
    /// not have.
    private static func fnConflictNotice(
        hotkeys: HotkeyConfiguration,
        isFnKeySystemAssigned: Bool
    ) -> [DictationMenuItem] {
        guard hotkeys.usesFnKey, isFnKeySystemAssigned else { return [] }
        return [.fnConflictNotice(fnConflictRemedy)]
    }

    /// The untitled, separator-delimited cleanup block. With a key present it holds
    /// the three cleanup controls in top-down order — the on/off switch, the model
    /// selector, then the translate target (matching the Settings pane's Cleanup
    /// section); the switch stays active even in `offByChoice` (it is the way back
    /// on), while model and translate read as unavailable there (enabled only when
    /// cleanup is on). With no key there is nothing to configure, so the whole block
    /// collapses to the single add-key affordance — the switch, model, and translate
    /// items are omitted, not shown disabled.
    private static func cleanupBlock(
        selectedModelId: String,
        translationLanguage: String,
        availability: CleanupAvailability
    ) -> [DictationMenuItem] {
        switch availability {
        case .offNoKey:
            return [.addOpenRouterKey]
        case .on, .offByChoice:
            return [
                .cleanupToggle(isOn: availability.isOn),
                .cleanupModel(selectedModelId: selectedModelId, enabled: availability.isOn),
                .translationLanguage(selected: translationLanguage, enabled: availability.isOn),
            ]
        }
    }
}
