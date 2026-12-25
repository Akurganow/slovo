import Testing

import SlovoCore

// The dropdown's rows in order and its availability-driven cleanup block, verified
// without a running status bar. What a row that follows live state shows is in
// `DictationMenuRowTests` and `DictationMenuHeaderRowTests`.
@Suite("Dictation menu model")
struct DictationMenuTests {
    /// The rows for a config, with a key stored unless told otherwise.
    private func items(
        keyPresent: Bool = true,
        _ configure: (inout Config) -> Void = { _ in }
    ) -> [DictationMenuItem] {
        var config = Config()
        configure(&config)
        return DictationMenu.items(AppState(config: config, isOpenRouterKeyPresent: keyPresent).dictationMenuInput)
    }

    /// With a key and cleanup on, every row is listed once, in the fixed order: the
    /// header (status, keyboard control request, fn notice, translate hint, update),
    /// the cleanup block (switch, model, translate — all active), the vocabulary block
    /// (Add Vocabulary, Microphone, Mute, Sound Cues), then Settings, About and Quit.
    /// Stated sensitivity: reorder, drop, repeat or misposition any row, or feed the
    /// model or translate row from another field → RED.
    @Test
    func onStateListsEveryRowOnceInOrder() {
        let list = items {
            $0.openRouterModel = "openai/gpt-6-luna"
            $0.translationTargetLanguage = Language(rawValue: "de")
        }
        #expect(list == [
            .status,
            .keyboardControlRequest,
            .fnConflictNotice,
            .translateHint("Add ⌃ to translate"),
            .update,
            .separator,
            .cleanupToggle(isOn: true),
            .cleanupModel(selectedModelId: "openai/gpt-6-luna", enabled: true),
            .translationLanguage(selected: "de", enabled: true),
            .separator,
            .addVocabulary,
            .microphone,
            .muteWhileDictating(isOn: true),
            .soundCues(isOn: true),
            .separator,
            .settings,
            .about,
            .quit,
        ])
    }

    /// With a key but cleanup toggled off, the switch stays (the way back on), and the
    /// model and translate rows read as unavailable. The translate hint goes, since no
    /// hold can translate then. The rest of the menu stays.
    /// Stated sensitivity: hide the switch, mark translate or model `enabled: true`
    /// when off, keep the hint, or drop another row in this state → RED.
    @Test
    func offByChoiceDisablesModelAndTranslateAndDropsTheHint() {
        #expect(items { $0.cleanupEnabled = false } == [
            .status,
            .keyboardControlRequest,
            .fnConflictNotice,
            .update,
            .separator,
            .cleanupToggle(isOn: false),
            .cleanupModel(selectedModelId: Config.defaultOpenRouterModel, enabled: false),
            .translationLanguage(selected: "en", enabled: false),
            .separator,
            .addVocabulary,
            .microphone,
            .muteWhileDictating(isOn: true),
            .soundCues(isOn: true),
            .separator,
            .settings,
            .about,
            .quit,
        ])
    }

    /// With no key, the three-row cleanup block is replaced by the single add-key row in
    /// the same slot, because there is nothing to configure. The translate hint goes as
    /// in the other raw state. The rest of the menu stays.
    /// Stated sensitivity: keep any of switch, translate, model or the hint without a
    /// key, or drop the add-key row → RED.
    @Test
    func offNoKeyShowsAddKeyAloneAndDropsTheHint() {
        #expect(items(keyPresent: false) == [
            .status,
            .keyboardControlRequest,
            .fnConflictNotice,
            .update,
            .separator,
            .addOpenRouterKey,
            .separator,
            .addVocabulary,
            .microphone,
            .muteWhileDictating(isOn: true),
            .soundCues(isOn: true),
            .separator,
            .settings,
            .about,
            .quit,
        ])
    }

    /// The Mute and Sound Cues rows carry their own settings.
    /// Stated sensitivity: hard-code either row's `isOn`, or feed one from the other's
    /// setting → RED.
    @Test
    func muteAndSoundCuesRowsCarryTheirSettings() {
        let muteOff = items { $0.mutesSystemAudioWhileDictating = false }
        #expect(muteOff.contains(.muteWhileDictating(isOn: false)))
        #expect(muteOff.contains(.soundCues(isOn: true)))

        let cuesOff = items { $0.playsDictationSoundCues = false }
        #expect(cuesOff.contains(.muteWhileDictating(isOn: true)))
        #expect(cuesOff.contains(.soundCues(isOn: false)))
    }

    /// The fn notice is in the menu exactly while fn holds a key role: no other key can
    /// collide with the macOS assignment. Its copy names the setting that resolves it.
    /// Stated sensitivity: list the notice for every key, gate it on the main key alone,
    /// or change the copy → RED.
    @Test
    func fnConflictNoticeFollowsTheFnKeyIntoEitherRole() {
        #expect(items().contains(.fnConflictNotice))
        #expect(items { $0.trigger = .rightOption; $0.translateTrigger = .fn }.contains(.fnConflictNotice))
        #expect(!items { $0.trigger = .rightOption }.contains(.fnConflictNotice))
        #expect(DictationMenu.fnConflictRemedy
            == "fn also triggers a macOS action — set “Press 🌐 key to” to “Do Nothing” in System Settings ▸ Keyboard")
    }

    /// The translate hint is the header's second idle line, and it names the
    /// configured translate key and its mode: "Add" while the key rides on top of a
    /// main-key hold, "Hold" while it dictates on its own (matching the main key's
    /// line). It is built from the key's display name, never its wire value.
    /// Stated sensitivity: hardcode either the key (⌃) or the mode word, build the
    /// line from `rawValue` ("Add left-shift to translate"), or swap the two mode
    /// words → RED.
    @Test
    func translateHintNamesTheConfiguredKeyAndMode() {
        #expect(items { $0.translateTrigger = .leftShift }.contains(.translateHint("Add Left ⇧ to translate")))
        #expect(items { $0.translateTrigger = .leftShift; $0.translateKeyIsAdditional = false }
            .contains(.translateHint("Hold Left ⇧ to translate")))
        // Main-key-independent: the additional line names the translate key alone.
        #expect(items { $0.trigger = .rightOption; $0.translateTrigger = .fn }
            .contains(.translateHint("Add fn to translate")))
    }
}
