import AppKit
import SlovoCore

/// Renders the pure `DictationMenu` model into an `NSMenu`. Menu construction lives
/// here rather than in `AppDelegate` so the dropdown is assembled in one place and
/// its order/hint are driven by the unit-tested model.
@MainActor
struct DictationMenuBuilder {
    /// The delegate that owns the menu's selectors and the reused model submenu.
    unowned let target: AppDelegate

    func make(_ input: DictationMenuInput) -> NSMenu {
        let menu = NSMenu()
        // Explicit enable/disable control: auto-enablement would re-enable the
        // translate submenu and the no-key toggle that this builder disables.
        menu.autoenablesItems = false
        // The status dropdown is its own menu delegate: the hybrid update row needs
        // the willHighlight swap and the menuNeedsUpdate re-sync.
        menu.delegate = target
        // A build without the fn row must not leave the fn listener a row that is in
        // no menu.
        target.fnConflictMenuItem = nil
        for item in DictationMenu.items(input) {
            menu.addItem(render(item, input: input))
        }
        return menu
    }

    /// The row of one item. A row that follows live state is stored on the delegate,
    /// whose renderer writes what it shows, at the build and on each change.
    private func render(_ item: DictationMenuItem, input: DictationMenuInput) -> NSMenuItem {
        let entry: NSMenuItem
        switch item {
        case .status:
            entry = disabled("")
            target.statusTextItem = entry
        case .keyboardControlRequest:
            entry = target.actionItem(AppDelegate.keyboardControlRequestTitle, #selector(AppDelegate.openAccessibilitySettings))
            target.keyboardControlRequestMenuItem = entry
        case .fnConflictNotice:
            // Informational only: a grey line in the dropdown, never an alert, because
            // Slovo must not steal focus.
            entry = disabled(DictationMenu.fnConflictRemedy)
            target.fnConflictMenuItem = entry
        case .translateHint(let title):
            entry = disabled(title)
        case .update:
            entry = NSMenuItem()
            target.updateMenuItem = entry
        case .separator:
            entry = .separator()
        case .cleanupModel(let modelId, let enabled):
            entry = target.modelMenu(
                title: "Cleanup Model: \(CleanupModelCatalog.displayName(for: modelId))",
                options: input.cleanupModelSelection.options,
                selectedModel: modelId
            )
            // Grayed but visible when cleanup is off with a key present: there is
            // a selection, it just cannot take effect — mirrors translationLanguage.
            entry.isEnabled = enabled
        case .addOpenRouterKey:
            // Replaces the whole cleanup block in the no-key state; opens the
            // dedicated key-entry window so the user can add a key (the way out).
            entry = target.actionItem("Add OpenRouter Key…", #selector(AppDelegate.showAddOpenRouterKeyWindow))
        case .translationLanguage(let selected, let enabled):
            entry = target.translationLanguageMenu(selected: selected)
            entry.isEnabled = enabled
        case .cleanupToggle(let isOn):
            // Always actionable: the switch is emitted only when a key is present,
            // so there is no off-and-disabled path to render — `isOn` only drives
            // the checkmark.
            entry = target.actionItem(
                "Clean Up Dictation",
                #selector(AppDelegate.toggleCleanupDictation(_:))
            )
            entry.state = isOn ? .on : .off
        case .addVocabulary:
            entry = target.actionItem("Add Vocabulary…", #selector(AppDelegate.showVocabularyQuickAdd))
            entry.isEnabled = input.isVocabularyEditable
        case .microphone:
            // The submenu's rows are the renderer's; the item keeps one submenu object
            // so an open dropdown keeps its item.
            entry = NSMenuItem(title: "Microphone", action: nil, keyEquivalent: "")
            entry.submenu = NSMenu(title: "Microphone")
            target.microphoneMenuItem = entry
        case .muteWhileDictating(let isOn):
            entry = target.actionItem(
                "Mute Audio While Dictating",
                #selector(AppDelegate.toggleMuteWhileDictating(_:))
            )
            entry.state = isOn ? .on : .off
            target.muteMenuItem = entry
        case .soundCues(let isOn):
            entry = target.actionItem(
                "Sound Cues",
                #selector(AppDelegate.toggleDictationSoundCues(_:))
            )
            entry.state = isOn ? .on : .off
        case .about:
            entry = target.actionItem("About Slovo", #selector(AppDelegate.showAboutPane))
        case .settings:
            entry = target.actionItem("Settings…", #selector(AppDelegate.showSettingsWindow))
            entry.keyEquivalent = ","
            // HIG-canonical settings symbol; SF Symbols render as template images,
            // so it adapts to the light/dark menu bar automatically.
            entry.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        case .quit:
            entry = NSMenuItem(title: "Quit Slovo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        }
        return entry
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }
}
