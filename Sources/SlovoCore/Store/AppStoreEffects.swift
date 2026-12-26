import os

/// Where `AppState`'s effects land. Closures and SlovoCore types only, so the
/// wiring stays in SlovoCore and cannot rebuild the pipeline: only the app target
/// can call `retrySetup` or `startPipeline`.
@preconcurrency // required by the strict SwiftLint rule incompatible_concurrency_annotation
@MainActor
public struct AppStoreEffectTargets {
    public var defaults: any UserDefaultsWriting
    public var reconfigureHotkeys: (HotkeyConfiguration) -> Void
    public var cueController: () -> (any DictationCueController)?
    public var updaterSwitch: () -> (any UpdaterSwitch)?
    public var updateInputDevice: (InputDevice?) -> Void
    public var fetchScopeIds: @Sendable () async throws -> Set<String>
    /// Throws `CleanupError.missingKey` when no key can be read.
    public var pronounce: @Sendable (_ term: String, _ model: String) async throws -> String
    /// Stores the pronunciation on the row with this id and reads the vocabulary into the store again.
    public var storePronunciation: (_ pronunciation: String, _ id: Int64) throws -> Void

    @preconcurrency // required by the strict SwiftLint rule incompatible_concurrency_annotation
    public init(
        defaults: any UserDefaultsWriting,
        reconfigureHotkeys: @escaping (HotkeyConfiguration) -> Void,
        cueController: @escaping () -> (any DictationCueController)?,
        updaterSwitch: @escaping () -> (any UpdaterSwitch)?,
        updateInputDevice: @escaping (InputDevice?) -> Void,
        fetchScopeIds: @escaping @Sendable () async throws -> Set<String>,
        pronounce: @escaping @Sendable (_ term: String, _ model: String) async throws -> String,
        storePronunciation: @escaping (_ pronunciation: String, _ id: Int64) throws -> Void
    ) {
        self.defaults = defaults
        self.reconfigureHotkeys = reconfigureHotkeys
        self.cueController = cueController
        self.updaterSwitch = updaterSwitch
        self.updateInputDevice = updateInputDevice
        self.fetchScopeIds = fetchScopeIds
        self.pronounce = pronounce
        self.storePronunciation = storePronunciation
    }
}

/// Every effect that is a function of `AppState`, each a subscriber on the slice
/// it projects. No subscriber writes to the store while it is being notified; the
/// fetch and the pronunciations write later, from their tasks.
public enum AppStoreEffects {
    private static let log = Logger(subsystem: "com.slovo.app", category: "store")

    @preconcurrency // required by the strict SwiftLint rule incompatible_concurrency_annotation
    @MainActor
    public static func wire(
        _ store: AppStore,
        to targets: AppStoreEffectTargets,
        pause: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        // `listen`, never `subscribe`: a save at wire time would overwrite the stored
        // blob with its recovered form before any setting changed.
        store.listen(\.config) { config in
            do {
                try ConfigStore.save(config, to: targets.defaults)
            } catch {
                log.error("config save failed")
            }
        }
        store.listen(\.config.hotkeyConfiguration) { targets.reconfigureHotkeys($0) }
        // Synchronous: the controller snapshots the preference at the next key-down.
        store.listen(\.config.playsDictationSoundCues) { targets.cueController()?.updateEnabled($0) }
        // `listen`: the recorder is built from state. It reads the preference at its
        // next start.
        store.listen(\.config.preferredInputDevice) { targets.updateInputDevice($0) }
        store.listen(\.config.automaticallyInstallsUpdates) { isOn in
            guard let updater = targets.updaterSwitch() else { return }
            UpdaterActivation.apply(automaticUpdatesEnabled: isOn, to: updater)
        }
        // `subscribe`, so a fetch already pending at wire time still runs.
        store.subscribe(\.pendingFetch) { [weak store] generation in
            guard let generation, let store else { return }
            let fetch = targets.fetchScopeIds
            Task { @MainActor in
                let ids = try? await fetch()
                store.update { $0.applyScope(.fetchCompleted(generation: generation, ids: ids)) }
            }
        }
        var asking: Task<Void, Never>?
        store.subscribe(\.pronunciationConditions) { [weak store] conditions in
            asking?.cancel()
            guard let conditions, let store else { return }
            asking = Task { @MainActor in
                await askForPronunciations(in: store, model: conditions.model, through: targets, pause: pause)
            }
        }
    }

    /// Asks for one waiting entry after another. The next one is random, so an entry whose request keeps
    /// failing does not hold up the others.
    @MainActor
    private static func askForPronunciations(
        in store: AppStore, model: String, through targets: AppStoreEffectTargets, pause: @Sendable (Duration) async -> Void
    ) async {
        let firstPause = Duration.seconds(1)
        var nextPause = firstPause
        while !Task.isCancelled,
              let entry = store.state.vocabulary.records.filter({ $0.pronunciation == nil }).randomElement(), let id = entry.id {
            do {
                let pronunciation = try await targets.pronounce(entry.term, model)
                try targets.storePronunciation(pronunciation, id)
                nextPause = firstPause
            } catch CleanupError.missingKey {
                // Each read of a key that macOS withholds can raise its Keychain dialog, which takes the focus.
                return
            } catch {
                await pause(nextPause)
                nextPause = min(nextPause * 2, .seconds(3_600))
            }
        }
    }
}
