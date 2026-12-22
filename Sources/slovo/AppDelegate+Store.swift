import AppKit
import SlovoCore

extension AppDelegate {
    /// Wires every effect of the store, once per launch. Called after `statusItem`
    /// exists, which gets its menu here. It runs before `startPipeline()`, whose
    /// menu-mode write the build subscriber then draws.
    func startStoreEffects() {
        statusItem?.menu = statusMenu
        let keyProvider = openRouterKeyProvider
        let scopeFetchConfiguration = URLSessionConfiguration.ephemeral
        // No URL cache: fetches under different keys must never share a cached response.
        scopeFetchConfiguration.urlCache = nil
        let scopeFetchSession = URLSession(configuration: scopeFetchConfiguration)
        AppStoreEffects.wire(store, to: AppStoreEffectTargets(
            defaults: defaults,
            reconfigureHotkeys: { [weak self] in self?.composition?.hotkeyMonitor.reconfigure(configuration: $0) },
            cueController: { [weak self] in self?.composition?.cueController },
            updaterSwitch: { [weak self] in self?.updaterCoordinator?.updater },
            updateInputDevice: { [weak self] in self?.composition?.recorder.updatePreferredInputDevice($0) },
            // One session for the app's lifetime; the fetcher is built per fetch over
            // the app's one key provider: no second Keychain read path, no stored
            // fetcher.
            fetchScopeIds: {
                try await OpenRouterModelScopeFetcher(
                    session: scopeFetchSession,
                    keyProvider: keyProvider
                ).fetchScopeIds()
            }
        ))
        // The build runs before the row listeners, so in one update that changes the
        // structure and a row, the listener rewrites the value the build just set.
        store.subscribe(\.menuStructure) { [weak self] structure in
            guard let self else { return }
            switch structure.mode {
            case .dictation:
                statusMenu.items = makeDictationRows(structure.input, state: store.state)
            case .onboarding(let steps):
                statusMenu.items = makeOnboardingRows(for: steps)
            case .hotkeyRecovery:
                statusMenu.items = makeHotkeyRecoveryRows()
            }
        }
        store.listen(\.statusLineText) { [weak self] text in
            self?.renderStatusLine(text)
        }
        store.listen(\.statusLine.offersKeyboardControlRequest) { [weak self] isOffered in
            self?.renderKeyboardControlRequest(isOffered: isOffered)
        }
        store.listen(\.isFnKeySystemAssigned) { [weak self] isAssigned in
            self?.renderFnConflict(isFnKeySystemAssigned: isAssigned)
        }
        store.listen(\.updateRow) { [weak self] row in
            self?.renderUpdateRow(row)
        }
        store.listen(\.outputMuteAvailability) { [weak self] availability in
            self?.renderMuteAvailability(availability)
        }
        store.listen(\.inputDeviceChoice) { [weak self] choice in
            self?.renderMicrophoneMenu(choice)
        }
        // For VoiceOver, which reads the item's label "Slovo" and then this value.
        store.subscribe(\.menuTitle) { [weak self] title in
            self?.statusItem?.button?.setAccessibilityValue(title)
        }
        // Only while a dictation is live: at rest no glyph depends on cleanup, and a
        // repaint would wipe the red flash of a failed key save, which can turn cleanup
        // off.
        store.listen(\.cleanupAvailability) { [weak self] _ in
            guard let self, isPipelineActive else { return }
            paintRestingGlyph()
        }
    }

    /// Builds the dictation menu's rows and writes the live ones with the renderers
    /// their listeners call.
    func makeDictationRows(_ input: DictationMenuInput, state: AppState) -> [NSMenuItem] {
        let rows = DictationMenuBuilder(target: self).makeRows(input)
        renderStatusLine(state.statusLineText)
        renderKeyboardControlRequest(isOffered: state.statusLine.offersKeyboardControlRequest)
        renderFnConflict(isFnKeySystemAssigned: state.isFnKeySystemAssigned)
        renderUpdateRow(state.updateRow)
        renderMuteAvailability(state.outputMuteAvailability)
        renderMicrophoneMenu(state.inputDeviceChoice)
        return rows
    }

    private func renderStatusLine(_ text: String) {
        statusTextItem?.title = text
    }

    private func renderKeyboardControlRequest(isOffered: Bool) {
        keyboardControlRequestMenuItem?.isHidden = !isOffered
    }

    private func renderFnConflict(isFnKeySystemAssigned: Bool) {
        fnConflictMenuItem?.isHidden = !isFnKeySystemAssigned
    }
}
