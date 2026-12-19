import AppKit
import SlovoCore

/// Renders the pure `DictationMenu` model into an `NSMenu`. Menu construction lives
/// here rather than in `AppDelegate` so the dropdown is assembled in one place and
/// its order/hint are driven by the unit-tested model.
@MainActor
struct DictationMenuBuilder {
    /// The delegate that owns the menu's selectors and the reused model submenu.
    unowned let target: AppDelegate

    /// The built menu plus the live status item the delegate keeps updating.
    struct Built {
        let menu: NSMenu
        let statusItem: NSMenuItem
    }

    func make(_ input: DictationMenuInput, rows: DictationMenuRows) -> Built {
        let hotkeys = input.hotkeyConfiguration
        let menu = NSMenu()
        // Explicit enable/disable control: auto-enablement would re-enable the
        // translate submenu and the no-key toggle that this builder disables.
        menu.autoenablesItems = false
        // The status dropdown is its own menu delegate: the hybrid update row needs
        // the willHighlight swap and the menuNeedsUpdate re-sync.
        menu.delegate = target
        // Each build owns its rows: drop the previous menu's notice so a key change
        // away from fn cannot leave the open-time re-sync holding a row that is no
        // longer in any menu.
        target.fnConflictMenuItem = nil
        target.keyboardControlRequestMenuItem = nil
        var statusItem = NSMenuItem()
        // The config arguments exceed the strict 160-char line, so the call
        // is multiline per multiline_arguments_brackets.
        for item in DictationMenu.items(
            hotkeys: hotkeys,
            cleanup: DictationMenuCleanupConfiguration(
                selectedModelId: input.cleanupModelSelection.effective,
                translationLanguage: input.translationTargetLanguage.rawValue,
                availability: input.cleanupAvailability
            ),
            mutesSystemAudioWhileDictating: input.mutesSystemAudioWhileDictating,
            playsDictationSoundCues: input.playsDictationSoundCues,
            rows: rows
        ) {
            if let entry = render(item, into: menu, input: input) {
                statusItem = entry
            }
        }
        return Built(menu: menu, statusItem: statusItem)
    }

    /// Adds one item to the menu and returns the status row, which `make` hands back.
    /// Holds the per-item switch so `make` stays within `function_body_length`.
    private func render(_ item: DictationMenuItem, into menu: NSMenu, input: DictationMenuInput) -> NSMenuItem? {
        let hotkeys = input.hotkeyConfiguration
        var statusItem: NSMenuItem?
        switch item {
        case .status(let title):
            // Header order, pinned by headerRowsKeepTheirOrder: the status line,
            // then the keyboard control request under the denial it answers, then
            // the fn-conflict notice under the line whose key it warns about. Both
            // claim their slots while hidden. The update row is appended after the
            // translate hint instead, so the two key hints stay adjacent.
            let entry = disabled(title)
            statusItem = entry
            menu.addItem(entry)
            menu.addItem(makeKeyboardControlRequestItem())
            if hotkeys.usesFnKey {
                menu.addItem(makeFnConflictItem())
            }
        case .keyboardControlRequest:
            // The model's build-time verdict reveals the row; the status listener
            // follows the line between rebuilds.
            target.keyboardControlRequestMenuItem?.isHidden = false
        case .fnConflictNotice(let text):
            // The model's build-time verdict seeds the row; every later open
            // re-syncs it from the live system setting.
            target.fnConflictMenuItem?.title = text
            target.fnConflictMenuItem?.isHidden = false
        case .translateHint(let title):
            menu.addItem(disabled(title))
            // The update row sits below both key hints: it is the last header row,
            // and it claims its slot here even while hidden.
            menu.addItem(makeUpdateItem())
        case .separator:
            menu.addItem(.separator())
        case .cleanupModel(let modelId, let enabled):
            let entry = target.modelMenu(
                title: "Cleanup Model: \(CleanupModelCatalog.displayName(for: modelId))",
                options: input.cleanupModelSelection.options,
                selectedModel: modelId
            )
            // Grayed but visible when cleanup is off with a key present: there is
            // a selection, it just cannot take effect — mirrors translationLanguage.
            entry.isEnabled = enabled
            menu.addItem(entry)
        case .addOpenRouterKey:
            // Replaces the whole cleanup block in the no-key state; opens the
            // dedicated key-entry window so the user can add a key (the way out).
            menu.addItem(target.actionItem("Add OpenRouter Key…", #selector(AppDelegate.showAddOpenRouterKeyWindow)))
        case .translationLanguage(let selected, let enabled):
            let entry = target.translationLanguageMenu(selected: selected)
            entry.isEnabled = enabled
            menu.addItem(entry)
        case .cleanupToggle(let isOn):
            // Always actionable: the switch is emitted only when a key is present,
            // so there is no off-and-disabled path to render — `isOn` only drives
            // the checkmark.
            let entry = target.actionItem(
                "Clean Up Dictation",
                #selector(AppDelegate.toggleCleanupDictation(_:))
            )
            entry.state = isOn ? .on : .off
            menu.addItem(entry)
        case .addVocabulary:
            let entry = target.actionItem("Add Vocabulary…", #selector(AppDelegate.showVocabularyQuickAdd))
            entry.isEnabled = input.isVocabularyEditable
            menu.addItem(entry)
        case .microphone:
            // The submenu's rows are the renderer's; the item keeps one submenu object
            // so an open dropdown keeps its item.
            let entry = NSMenuItem(title: "Microphone", action: nil, keyEquivalent: "")
            entry.submenu = NSMenu(title: "Microphone")
            target.microphoneMenuItem = entry
            menu.addItem(entry)
        case .muteWhileDictating(let isOn):
            let entry = target.actionItem(
                "Mute Audio While Dictating",
                #selector(AppDelegate.toggleMuteWhileDictating(_:))
            )
            entry.state = isOn ? .on : .off
            target.muteMenuItem = entry
            menu.addItem(entry)
        case .soundCues(let isOn):
            let entry = target.actionItem(
                "Sound Cues",
                #selector(AppDelegate.toggleDictationSoundCues(_:))
            )
            entry.state = isOn ? .on : .off
            menu.addItem(entry)
        case .about:
            menu.addItem(target.actionItem("About Slovo", #selector(AppDelegate.showAboutPane)))
        case .settings:
            let entry = target.actionItem("Settings…", #selector(AppDelegate.showSettingsWindow))
            entry.keyEquivalent = ","
            // HIG-canonical settings symbol; SF Symbols render as template images,
            // so it adapts to the light/dark menu bar automatically.
            entry.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
            menu.addItem(entry)
        case .quit:
            menu.addItem(NSMenuItem(
                title: "Quit Slovo",
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            ))
        }
        return statusItem
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    /// The one persistent fn-conflict row, created only when fn is bound in some role
    /// — no other key can collide with the system's fn assignment. Informational only: it
    /// reads as a grey line in the dropdown, never an alert, because Slovo must not
    /// steal focus. Starts hidden and carries its text from the outset, so the
    /// open-time re-sync can reveal it on a build where the conflict did not yet exist.
    private func makeFnConflictItem() -> NSMenuItem {
        let item = disabled(DictationMenu.fnConflictRemedy)
        item.isHidden = true
        target.fnConflictMenuItem = item
        return item
    }

    /// The one persistent keyboard control request row, directly under the status line
    /// that names the denial. It starts hidden, so the status listener can reveal it on
    /// a build made before the denial.
    private func makeKeyboardControlRequestItem() -> NSMenuItem {
        let item = target.actionItem(AppDelegate.keyboardControlRequestTitle, #selector(AppDelegate.openAccessibilitySettings))
        item.isHidden = true
        target.keyboardControlRequestMenuItem = item
        return item
    }

    /// The one persistent update-line item, handed to the target so the update
    /// renderer mutates it in place. Hidden until the coordinator reports activity;
    /// this renderer-owned item is the single runtime path for the update line.
    private func makeUpdateItem() -> NSMenuItem {
        let item = NSMenuItem()
        item.isHidden = true
        target.updateMenuItem = item
        return item
    }
}
