import AppKit
import Settings
import SlovoCore
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let logger: Logger
    let defaults: any UserDefaultsWriting
    /// Injected like `defaults`, with the live system reader as the default, so this
    /// layer names the capability instead of hard-wiring a preferences call. Read
    /// afresh on every menu open — the macOS setting changes while Slovo runs.
    let fnKeyAssignmentReader: FnKeyAssignmentReading
    /// Key presence is an APP fact, not a pipeline fact: the app owns the provider
    /// and injects it into the pipeline, so has-key / save-key / cleanup
    /// availability never depend on whether the pipeline composite exists yet.
    let openRouterKeyProvider: KeychainOpenRouterKeyProvider
    /// The app's state and its one mutation path, seeded once in `init`. A stored
    /// `let`: a computed form would hand every reader a different store.
    let store: AppStore
    /// Built once per launch and handed to every composition, like the key provider: the
    /// pipeline is rebuilt on a permission grant, on Retry Setup and on the hotkey retry,
    /// and no rebuild may download the speech model again, open a second database
    /// connection, or lose the clipboard restore a dictation left pending.
    private let shared: AppComposition.Shared
    var personalization: GRDBPersonalizationSource? { shared.personalization }
    var statusItem: NSStatusItem?
    var statusTextItem: NSMenuItem?
    var composition: AppComposition.Live?
    var settingsWindowController: SettingsWindowController?
    // Set with the controller by the Settings opener in its own file. Releasing it
    // would stop recording which pane the user views.
    var settingsPaneObservation: NSKeyValueObservation?
    private lazy var vocabularyQuickAddWindow = TextEntryWindow(content: .vocabulary) { [weak self] terms in
        self?.addVocabulary(terms)
    }
    private lazy var openRouterKeyWindow = TextEntryWindow(content: .openRouterKey) { [weak self] key in
        self?.saveOpenRouterKey(key)
    }
    private var didShowPipelineStatus = false
    // The live dictation, for the glyph a repaint gives back to it: nil between
    // dictations. A notice that ended the dictation keeps the glyph until it settles,
    // so no repaint brings the recording or processing glyph back over it.
    var liveDictation: LiveDictation?
    var isPipelineActive: Bool { liveDictation != nil }
    // A brief self-clearing failure glyph is on screen; settleToIdle must not stomp
    // it back to idle mid-window.
    var isShowingBriefStatus = false
    // Every write repaints the resting glyph, so the loading glyph, its pulse and
    // the idle glyph always follow the gate.
    var modelGate = ModelGate.notGated { didSet { paintRestingGlyph() } }
    private var briefStatusResetTask: Task<Void, Never>?
    // Sibling of briefStatusResetTask: the pending reset of the user-action-failure
    // glyph flash, cancelled before a new flash so overlaps don't stack.
    var userActionFailureResetTask: Task<Void, Never>?
    private var hotkeyEdgeSequencer: HotkeyEdgeSequencer?
    var isRebuildingPipeline = false
    // Strong reference is load-bearing: Sparkle holds the updater and user-driver
    // delegates weakly, so the coordinator would deallocate without this.
    var updaterCoordinator: UpdaterCoordinator?
    // The one persistent update-line item, built by DictationMenuBuilder and mutated
    // in place by the update renderer; never rebuilt on a transition.
    var updateMenuItem: NSMenuItem?
    // The one persistent fn-conflict row, built by DictationMenuBuilder only while fn
    // is bound in some role; the fn listener shows or hides it as the verdict in
    // state changes. Nil for every other trigger, which cannot collide.
    var fnConflictMenuItem: NSMenuItem?
    // The one persistent keyboard control request row of the dictation menu. The
    // status listener shows it while the status line offers it.
    var keyboardControlRequestMenuItem: NSMenuItem?
    /// The request's title in the setup menu and the dictation menu, so both name it alike.
    static let keyboardControlRequestTitle = "Request Keyboard Control Access"
    // The dictation menu's mute item, stored by DictationMenuBuilder on every
    // dictation build; renderMuteAvailability enables or disables it in place.
    var muteMenuItem: NSMenuItem?
    // The dictation menu's Microphone item, stored by DictationMenuBuilder on every
    // dictation build; renderMicrophoneMenu refills its submenu in place.
    var microphoneMenuItem: NSMenuItem?

    init(
        logger: Logger,
        defaults: any UserDefaultsWriting = UserDefaults.standard,
        fnKeyAssignmentReader: FnKeyAssignmentReading = SystemFnKeyAssignmentReader(),
        openRouterKeyProvider: KeychainOpenRouterKeyProvider = KeychainOpenRouterKeyProvider(),
        personalization: GRDBPersonalizationSource? = AppComposition.openPersonalization()
    ) {
        self.logger = logger
        self.defaults = defaults
        self.fnKeyAssignmentReader = fnKeyAssignmentReader
        self.openRouterKeyProvider = openRouterKeyProvider
        store = AppStore(state: AppState(
            config: ConfigStore.load(from: defaults),
            isOpenRouterKeyPresent: openRouterKeyProvider.hasConfiguredKey(),
            isFnKeySystemAssigned: fnKeyAssignmentReader.isFnKeySystemAssigned
        ))
        shared = AppComposition.Shared(
            speechModel: SharedSpeechModel(config: store.state.config),
            injector: ClipboardPasteInjector(
                pasteboard: NSPasteboardAdapter(),
                secureInput: CarbonSecureInput(),
                keystroke: CGEventPasteKeystroke(),
                observer: CaretInsertionObserver(reader: AXFocusedCaretReader())
            ),
            personalization: personalization
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // AppKit resolves the stored position when the item adopts the autosave name,
        // so the seed must already be in place before the item is created and named.
        StatusItemPlacement.seedPreferredPositionIfAbsent(in: defaults)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = StatusItemPlacement.autosaveName
        statusItem = item
        paintRestingGlyph()
        startStoreEffects()
        startObservingOutputMuteAvailability()
        startObservingInputDevices()
        startPipeline()
        startObservingKeyboardAccess()
        startUpdater()
        logger.info("menu bar app ready")
    }

    /// A dictation ends at ⌘V, so a quit can land while the copied clipboard is still
    /// to come back. The restore runs first; a target about to read the paste by then
    /// gets the old clipboard, the accepted cost of quitting.
    func applicationWillTerminate(_ notification: Notification) {
        shared.injector.takePendingRestore()
    }

    func makeMenu(
        _ input: DictationMenuInput,
        rows: DictationMenuRows,
        updateRow: UpdateRow,
        muteAvailability: OutputMuteAvailability,
        inputDeviceChoice: InputDeviceChoice
    ) -> NSMenu {
        let built = DictationMenuBuilder(target: self).make(input, rows: rows)
        statusTextItem = built.statusItem
        renderUpdateRow(updateRow)
        renderMuteAvailability(muteAvailability)
        renderMicrophoneMenu(inputDeviceChoice)
        return built.menu
    }

    private func startPipeline() {
        // The composition is seeded from the store, so a key added or removed
        // outside Slovo must reach it before it is built.
        store.update { $0.isOpenRouterKeyPresent = openRouterKeyProvider.hasConfiguredKey() }
        let live = AppComposition.makeLive(
            state: store.state,
            openRouterKeyProvider: openRouterKeyProvider,
            shared: shared,
            settings: store.dictationSettingsProvider,
            statusReporter: { [weak self] status in
                Task { @MainActor [weak self] in
                    self?.showStatus(status)
                }
            },
            onCleanupFailure: scopeFailureObserver()
        )
        composition = live
        store.update { $0.vocabulary = listVocabulary() }
        guard live.onboardingSteps == [.ready] else {
            presentOnboarding(live.onboardingSteps)
            logger.info("onboarding pending")
            return
        }
        prepareModelGate(for: live)
        let sequencer = HotkeyEdgeSequencer { [weak self, orchestrator = live.orchestrator] edge in
            switch edge.phase {
            // A press stamped busy arrived while an earlier edge still held this
            // sink. Servicing it now would open the microphone after its own key
            // was released, and the repaint below would overwrite the live glyph.
            case .down(let mode): guard !edge.arrivedWhileBusy else { return await MainActor.run { self?.logRefusedPress() } }
                guard await MainActor.run(body: { self?.modelGate == .open }) else { return }
                await MainActor.run { self?.beginHold(mode) }
                await orchestrator.deliver(edge)
            case .translateLatched:
                guard await MainActor.run(body: { self?.isPipelineActive == true }) else { return }
                await MainActor.run { self?.enterHoldPhase(.recording(.translate)) }
            case .up: guard await MainActor.run(body: { self?.isPipelineActive == true }) else { return }
                await MainActor.run {
                    self?.enterHoldPhase(.processing)
                    if self?.didShowPipelineStatus == false {
                        self?.store.update { $0.statusLine = .processing }
                    }
                }
                await orchestrator.deliver(edge)
                await orchestrator.awaitPipelineDrain()
                await MainActor.run { self?.settleToIdle() }
            case .cancel:
                guard await MainActor.run(body: { self?.isPipelineActive == true }) else { return }
                await orchestrator.deliver(edge)
                await orchestrator.awaitPipelineDrain()
                await MainActor.run { self?.settleToIdle() }
            }
        }
        hotkeyEdgeSequencer = sequencer
        live.hotkeyMonitor.onTrigger = { phase in
            sequencer.send(phase)
        }
        live.hotkeyMonitor.onDisable = { [weak self] in
            Task { @MainActor [weak self] in self?.checkKeyboardAccess() }
        }
        do {
            try live.hotkeyMonitor.start()
            store.update { $0.applyScope(.pipelineStarted) }
            logger.info("production composition started")
        } catch {
            presentHotkeyRecovery()
            logger.error("hotkey monitor failed")
        }
    }

    /// A refused press shows the user nothing, since it captured no speech. This line
    /// is the only way to tell it from a press the key tap never delivered. A method,
    /// not an inline call, because the sink closure sits near its length ceiling.
    private func logRefusedPress() {
        logger.info("press refused: earlier key edge still being handled")
    }

    /// A new hold owns the glyph, so a flash left from the previous dictation ends
    /// here: its reset is cancelled and its latch cleared, and the hold glyph is
    /// painted at once. Otherwise the hold's next phase would wait out that flash.
    private func beginHold(_ mode: DictationMode) {
        briefStatusResetTask?.cancel()
        isShowingBriefStatus = false
        didShowPipelineStatus = false
        liveDictation = .hold(.recording(mode))
        paintRestingGlyph()
        store.update { $0.statusLine = .recording }
    }

    /// Repaints through the resting decision, so a failure flash, or a notice that
    /// ended the dictation, keeps the glyph and the new phase shows once it is free.
    private func enterHoldPhase(_ phase: HoldPhase) {
        if case .hold = liveDictation { liveDictation = .hold(phase) }
        paintRestingGlyph()
    }

    /// Return the menu-bar glyph and status line to idle — the hold-to-talk hint —
    /// when a session settles (normal stop or a silent cancel), leaving a
    /// sad-to-fail notice or an already-shown pipeline status untouched.
    private func settleToIdle() {
        liveDictation = nil
        paintRestingGlyph()
        if !didShowPipelineStatus {
            store.update { $0.statusLine = .idle }
        }
    }

    func presentOnboarding(_ steps: [OnboardingStep]) {
        // Setup surfaces through the menu-bar status and the onboarding menu only —
        // no modal alert. Permissions are requested from that menu, which triggers
        // the system prompts (menu-bar-only UX). The old per-permission "Continue
        // Setup" dialog re-appeared once for each permission because its dedup keyed
        // on the shrinking set of still-pending steps.
        // No key tap runs behind this menu, so nothing else would ever stop a loading
        // pulse, inherited or this composition's own: leaving the loading gate
        // repaints idle.
        modelGate = .notGated
        store.update { $0.menuMode = .onboarding(steps) }
    }

    func makeOnboardingMenu(for steps: [OnboardingStep]) -> NSMenu {
        var requests: [NSMenuItem] = []
        if steps.contains(.requestMicrophone) {
            requests.append(actionItem("Request Microphone Access", #selector(openMicrophoneSettings)))
        }
        if steps.contains(.requestAccessibility) {
            requests.append(actionItem(Self.keyboardControlRequestTitle, #selector(openAccessibilitySettings)))
        }
        let menu = makeSetupMenu(title: "Slovo Setup Required", requests: requests)
        menu.delegate = self
        return menu
    }

    private func presentHotkeyRecovery() {
        store.update { $0.menuMode = .hotkeyRecovery }
    }

    func makeHotkeyRecoveryMenu() -> NSMenu {
        makeSetupMenu(
            title: "Slovo Hotkey Setup Required",
            requests: [actionItem("Request Input Monitoring Access", #selector(openInputMonitoringSettings))]
        )
    }

    /// The layout onboarding and hotkey recovery share: a disabled title, the
    /// permission requests, then Retry Setup and Quit.
    private func makeSetupMenu(title: String, requests: [NSMenuItem]) -> NSMenu {
        let menu = NSMenu()
        let titleItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)
        for request in requests {
            menu.addItem(request)
        }
        menu.addItem(.separator())
        menu.addItem(actionItem("Retry Setup", #selector(retrySetup)))
        menu.addItem(NSMenuItem(title: "Quit Slovo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        return menu
    }

    /// Re-reads three system facts into state in one update: the live macOS fn
    /// assignment, the default output device's mute availability and the input
    /// devices. Their row listeners update the fn notice, the mute item and the
    /// Microphone submenu. Then it re-renders the update row from state, which undoes
    /// a highlight swap that left the highlighted title on the row. The reads here keep the
    /// dropdown right even when a CoreAudio listener failed to register or was lost
    /// to an audio service reset. Apple's `NSMenuDelegate` documentation places this
    /// change in `menuNeedsUpdate(_:)`: "the delegate can change the menu by adding,
    /// removing, or modifying menu items". `menuWillOpen(_:)` says: "Don't modify the
    /// structure of the menu or the menu items during this method."
    func menuNeedsUpdate(_ menu: NSMenu) {
        store.update {
            $0.isFnKeySystemAssigned = fnKeyAssignmentReader.isFnKeySystemAssigned
            $0.outputMuteAvailability = CoreAudioOutputMute().outputMuteAvailability()
            $0.inputDevices = CoreAudioInputDevices().inputDevices()
        }
        renderUpdateRow(store.state.updateRow)
        // The dictation dropdown shares this delegate; only the onboarding menu
        // wants the pending-permission refresh.
        guard store.state.menuMode.isOnboarding else { return }
        refreshOnboardingMenuIfNeeded()
    }

    private func refreshOnboardingMenuIfNeeded() {
        let latestSteps = FirstRunFlow.pendingSteps(permissions: SystemPermissionPreflighter().preflight())
        guard store.state.menuMode != .onboarding(latestSteps) else { return }
        if latestSteps == [.ready] {
            retrySetup()
        } else {
            store.update { $0.menuMode = .onboarding(latestSteps) }
        }
    }

    func actionItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func showStatus(_ status: StatusMessage) {
        guard status.isPersistentNotice
            || status.isSadToFailNotice
            || status.isNoSpeechNotice
            || isPipelineActive else {
            return
        }
        // The empty result flashes the red glyph ONLY: no status-line text and no
        // didShowPipelineStatus latch, so settleToIdle still returns the line to the
        // idle hint while the brief glyph rides out its window — the spec wants the
        // flash without a lingering notice ("do not distract the user").
        if status.isNoSpeechNotice {
            flashBriefStatusGlyph(status)
            return
        }
        if status.isPersistentNotice || status.isSadToFailNotice {
            didShowPipelineStatus = true
        }
        if status.holdsGlyph, liveDictation != nil {
            liveDictation = .heldByNotice
        }
        if status.isFailureNotice {
            flashBriefStatusGlyph(status)
        }
        store.update { $0.statusLine = .message(status) }
    }

    /// Flashes the unified red dictation-failure glyph and schedules its self-clear.
    /// Persistent failures retain their status text while the glyph itself resets.
    private func flashBriefStatusGlyph(_ status: StatusMessage) {
        isShowingBriefStatus = true
        setStatusGlyph(status: status, on: statusItem?.button)
        briefStatusResetTask?.cancel()
        briefStatusResetTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            // The order below IS the mechanism; each step is load-bearing.
            // 1. A cancelled sleep resumes by THROWING (SE-0304) and the `try?`
            //    above discards that, so the cancel alone stops nothing: without
            //    this the superseded reset runs on and clears the newer flash.
            guard !Task.isCancelled, let self else { return }
            // 2. Unconditionally, and before any other exit: besides a new hold,
            //    which cancels this task first, this line is the only writer that
            //    clears the latch, and every resting-glyph repaint reads
            //    it as a do-not-repaint veto — a return above it strands the latch
            //    set and suppresses idle indefinitely.
            self.isShowingBriefStatus = false
            // 3. The repaint decides for itself what gets the glyph back: a live
            //    dictation's hold glyph, unless a notice that ended it holds the
            //    glyph, or the resting glyph. The status line is gated here: a
            //    dictation that began inside the window owns it, and idle would
            //    overwrite its status.
            self.paintRestingGlyph()
            guard !self.isPipelineActive else { return }
            // The line on screen decides, not this flash's status: a persistent
            // notice written earlier in the dictation stays until the next one starts.
            if !self.store.state.statusLine.isPersistentNotice {
                self.store.update { $0.statusLine = .idle }
            }
        }
    }

    @objc
    private func openMicrophoneSettings() {
        Task { @MainActor in
            await requestPermission(.microphone, fallbackPane: "Privacy_Microphone")
        }
    }

    @objc
    func openAccessibilitySettings() {
        Task { @MainActor in
            await requestPermission(.accessibility, fallbackPane: "Privacy_Accessibility")
        }
    }

    @objc
    private func openInputMonitoringSettings() {
        Task { @MainActor in
            await requestPermission(.inputMonitoring, fallbackPane: "Privacy_ListenEvent")
        }
    }

    @objc
    func showVocabularyQuickAdd() {
        vocabularyQuickAddWindow.show()
    }

    /// Opens the dedicated Add-OpenRouter-Key window — the no-key menu-bar affordance.
    /// Save routes through the existing key-save path (`saveOpenRouterKey` → provider
    /// store + the store's key-presence write), so every surface repaints as it does
    /// for a pane save; the window closes itself on save or cancel.
    @objc
    func showAddOpenRouterKeyWindow() {
        openRouterKeyWindow.show()
    }

    @objc
    private func retrySetup() {
        // A rebuild is asynchronous (it joins the previous edge consumer first); a
        // second retry arriving before it finishes must not spawn a parallel
        // teardown+rebuild that could leave a mismatched sequencer and composition.
        guard !isRebuildingPipeline else { return }
        isRebuildingPipeline = true
        composition?.hotkeyMonitor.stop()
        store.update {
            $0.menuMode = .dictation
            $0.statusLine = .idle
        }
        // Join the previous edge consumer before a new one is built, so a rebuilt
        // monitor cannot leave two consumers double-handling the same fn edges.
        let previousSequencer = hotkeyEdgeSequencer
        Task { @MainActor in
            await previousSequencer?.stop()
            // startPipeline() through isRebuildingPipeline = false must stay synchronous:
            // an await between them would hold the re-entrancy guard across a suspension,
            // and a Retry Setup arriving there — a permission granted just after this
            // composition read the preflight — would be dropped by the guard above with
            // nothing left to rebuild for it.
            startPipeline()
            isRebuildingPipeline = false
        }
    }

    private func openSettingsPane(_ pane: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)"),
              NSWorkspace.shared.open(url) else {
            flashUserActionFailure()
            return
        }
    }

    private func requestPermission(_ permission: SystemPermission, fallbackPane: String) async {
        guard let permissionRequester = composition?.permissionRequester else {
            openSettingsPane(fallbackPane)
            return
        }
        let granted = await permissionRequester.request(permission)
        if granted {
            retrySetup()
        } else {
            openSettingsPane(fallbackPane)
        }
    }

    @objc
    func toggleCleanupDictation(_ sender: NSMenuItem) {
        store.update { $0.config.cleanupEnabled.toggle() }
    }

    @objc
    func toggleMuteWhileDictating(_ sender: NSMenuItem) {
        store.update { $0.config.mutesSystemAudioWhileDictating.toggle() }
    }
}
