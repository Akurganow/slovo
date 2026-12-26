import Foundation
import Synchronization
import Testing

@testable import SlovoCore
import SlovoTestSupport

// Each effect of AppState is a subscriber wired in SlovoCore. Every test wires a
// store to fake targets, changes one slice, and observes the target. The one
// dictation test runs a real orchestrator over the store's settings provider.
@Suite("App store effects")
@MainActor
struct AppStoreEffectsTests {

    private static func makeStore() -> AppStore {
        AppStore(state: AppState(config: Config(), isOpenRouterKeyPresent: true))
    }

    private static func targets(
        defaults: FakeUserDefaults = FakeUserDefaults(),
        reconfigureHotkeys: @escaping (HotkeyConfiguration) -> Void = { _ in },
        cueController: (any DictationCueController)? = nil,
        updaterSwitch: (any UpdaterSwitch)? = nil,
        updateInputDevice: @escaping (InputDevice?) -> Void = { _ in },
        fetchScopeIds: @escaping @Sendable () async throws -> Set<String> = { [] },
        pronounce: @escaping @Sendable (_ term: String, _ model: String) async throws -> String = { _, _ in "" },
        storePronunciation: @escaping (_ pronunciation: String, _ id: Int64) throws -> Void = { _, _ in }
    ) -> AppStoreEffectTargets {
        AppStoreEffectTargets(
            defaults: defaults,
            reconfigureHotkeys: reconfigureHotkeys,
            cueController: { cueController },
            updaterSwitch: { updaterSwitch },
            updateInputDevice: updateInputDevice,
            fetchScopeIds: fetchScopeIds,
            pronounce: pronounce,
            storePronunciation: storePronunciation
        )
    }

    /// Stated sensitivity: `subscribe` instead of `listen` for the persistence
    /// subscriber → RED.
    @Test
    func configChangeIsSavedAndLaunchIsNot() {
        let defaults = FakeUserDefaults()
        let store = Self.makeStore()
        AppStoreEffects.wire(store, to: Self.targets(defaults: defaults))
        #expect(defaults.data(forKey: ConfigStore.defaultKey) == nil, "wiring must not save the loaded config")
        store.update { $0.config.writingStyle = .formal }
        #expect(ConfigStore.load(from: defaults).writingStyle == .formal)
    }

    /// A dictation reads the store's state when its recording begins, not the state
    /// the orchestrator was built from: every change made after composition
    /// reaches its consumer without a push.
    /// Stated sensitivity: a provider that captures the state when it is made
    /// (`let snapshot = state.dictationSettings; return { snapshot }`) → every
    /// assertion fails.
    @Test
    func aDictationReadsTheStoreAsItIsWhenItsRecordingBegins() async {
        let store = Self.makeStore()
        let transcriber = FakeTranscriber(outcome: .success("raw words"))
        let cleaner = FakeCleaner(outcome: .success("CLEANED"))
        let audio = FakeSystemAudioController(muteReturns: .fakeDevice42)
        let orchestrator = Orchestrator(
            dependencies: .fakes(
                transcriber: transcriber,
                cleaner: cleaner,
                audio: audio,
                log: RedactionSafeLog(subsystem: "slovo", category: "store-effects-test"),
                settings: store.dictationSettingsProvider
            )
        )
        let chosen = "anthropic/claude-haiku-5.5"
        store.update {
            $0.config.openRouterModel = chosen
            $0.config.mutesSystemAudioWhileDictating = false
            $0.config.language = .ru
        }

        await orchestrator.handle(.startRequested)
        // A release that beats the readiness cue never mutes, so `muteCount == 0`
        // would hold with the switch still on.
        await orchestrator.awaitReadinessCue()
        await orchestrator.handle(.stopRequested(.plain))
        await orchestrator.awaitPipelineDrain()

        #expect(cleaner.calls.last?.config.model == chosen, "the dictation must clean with the effective model")
        #expect(audio.muteCount == 0, "the dictation after switching mute off must not mute")
        #expect(transcriber.languages.last == .ru, "the session must decode the language the store holds")
    }

    /// Stated sensitivity: drop the hotkey listener → RED.
    @Test
    func hotkeyChangeReconfiguresTheTap() {
        let store = Self.makeStore()
        var received: [HotkeyConfiguration] = []
        AppStoreEffects.wire(store, to: Self.targets(reconfigureHotkeys: { received.append($0) }))
        store.update { $0.config.trigger = .rightCommand }
        #expect(received == [store.state.config.hotkeyConfiguration], "the tap must receive the new keys once")
    }

    /// The recorder reads the preference at its next start, so a choice must reach it
    /// without a pipeline rebuild.
    /// Stated sensitivity: drop the listener, or key it on another field → RED.
    @Test
    func inputDeviceChangeReachesTheRecorder() {
        let store = Self.makeStore()
        var received: [InputDevice?] = []
        AppStoreEffects.wire(store, to: Self.targets(updateInputDevice: { received.append($0) }))
        let interface = InputDevice(uid: "example-uid-1", name: "Example Interface")
        store.update { $0.config.preferredInputDevice = interface }
        #expect(received == [interface], "the recorder must receive the new preference once")
    }

    /// The controller snapshots the preference at key-down, so the update must land
    /// before `update` returns.
    /// Stated sensitivity: wrap the controller call in a `Task` → RED.
    @Test
    func soundCueChangeUpdatesTheControllerSynchronously() {
        let store = Self.makeStore()
        let cues = FakeDictationCueController()
        AppStoreEffects.wire(store, to: Self.targets(cueController: cues))
        store.update { $0.config.playsDictationSoundCues = false }
        #expect(cues.events == [.updateEnabled(false)])
    }

    /// Stated sensitivity: drop the updater listener → RED.
    @Test
    func automaticUpdatesChangeDrivesTheSwitch() {
        let store = Self.makeStore()
        let updater = FakeUpdaterSwitch()
        AppStoreEffects.wire(store, to: Self.targets(updaterSwitch: updater))
        store.update { $0.config.automaticallyInstallsUpdates = false }
        #expect(updater.assignments == [false])
    }

    /// One fetch per pending generation. While a fetch is in flight, a second 404 and
    /// an unrelated write start no second fetch: `pendingFetch` keeps its value, so
    /// the slice comparison holds the subscriber back. The fetched ids exclude the
    /// stored preference, and folding them leaves `config` unchanged (K1).
    /// Stated sensitivity: drop the fetch subscriber, skip `.fetchCompleted`, deliver
    /// without the slice comparison, or write `config` in the fetch subscriber → RED.
    @Test
    func pendingFetchRunsOneFetchAndFoldsTheResult() async {
        let ids: Set<String> = ["anthropic/claude-haiku-5.5"]
        let fetches = Mutex(0)
        let gate = FetchGate()
        let store = Self.makeStore()
        AppStoreEffects.wire(store, to: Self.targets(fetchScopeIds: {
            fetches.withLock { $0 += 1 }
            await gate.wait()
            return ids
        }))
        store.update { $0.applyScope(.pipelineStarted) }
        #expect(await waitUntil { fetches.withLock { $0 } == 1 })
        store.update { $0.applyScope(.cleanupFailed(.modelUnavailable)) }
        store.update { $0.config.writingStyle = .formal }
        let configBeforeFold = store.state.config
        await gate.open()
        #expect(await waitUntil { store.state.cleanupScope.scope == .known(ids) })
        #expect(fetches.withLock { $0 } == 1, "a model-unavailable failure while a fetch is in flight must start no second fetch")
        #expect(store.state.config == configBeforeFold, "ids that exclude the preference must not rewrite it (K1)")
        store.update { $0.applyScope(.keySaved) }
        #expect(await waitUntil { fetches.withLock { $0 } == 2 && store.state.cleanupScope.scope == .known(ids) })
        #expect(fetches.withLock { $0 } == 2, "one fetch per pending generation")
    }

    /// Stated sensitivity: `listen` instead of `subscribe` for the fetch subscriber → RED.
    @Test
    func aFetchPendingAtWireTimeRunsOnce() async {
        let ids: Set<String> = ["anthropic/claude-haiku-5.5"]
        let fetches = Mutex(0)
        let store = Self.makeStore()
        store.update { $0.applyScope(.pipelineStarted) }
        #expect(store.state.pendingFetch != nil)
        AppStoreEffects.wire(store, to: Self.targets(fetchScopeIds: {
            fetches.withLock { $0 += 1 }
            return ids
        }))
        #expect(await waitUntil { store.state.cleanupScope.scope == .known(ids) })
        #expect(fetches.withLock { $0 } == 1)
    }

    /// Stated sensitivity: drop any one of the three conditions, or let an empty answer wait again → its row is RED.
    @Test(arguments: [
        (true, true, [nil, "ɑ"], true), (false, true, [nil], false), (true, false, [nil], false), (true, true, ["", "ɑ"], false),
    ] as [(Bool, Bool, [String?], Bool)])
    func aPronunciationIsAskedForOnlyWhileCleanupIsOnAndThePipelineStarted(
        cleanupIsOn: Bool, hasStarted: Bool, pronunciations: [String?], isAskedFor: Bool
    ) {
        let store = Self.makeStore()
        store.update {
            $0.config.cleanupEnabled = cleanupIsOn
            if hasStarted { $0.applyScope(.pipelineStarted) }
            $0.vocabulary = Self.vocabulary(pronunciations)
        }
        #expect((store.state.pronunciationConditions != nil) == isAskedFor)
    }

    /// Requests 1, 2 and 4 fail.
    /// Stated sensitivity: ask for several entries at once → the waiting counts are RED; pause alike every
    /// time, or go on doubling after a success → the pauses are RED.
    @Test
    func theWaitingEntriesAreAskedForOneByOneAndAFailureIsAskedAgainAfterAPause() async {
        let store = Self.makeStore()
        let waiting = Mutex<[Int]>([])
        let pauses = Mutex<[Duration]>([])
        AppStoreEffects.wire(store, to: Self.targets(
            pronounce: { _, _ in
                let count = await store.state.vocabulary.records.count { $0.pronunciation == nil }
                let request = waiting.withLock {
                    $0.append(count)
                    return $0.count
                }
                if [1, 2, 4].contains(request) { throw URLError(.timedOut) }
                return "ɑ"
            },
            storePronunciation: Self.storing(in: store)
        ), pause: { duration in pauses.withLock { $0.append(duration) } })

        store.update(Self.startsWithEntries(3))

        #expect(await waitUntil { store.state.pronunciationConditions == nil })
        #expect(waiting.withLock { $0 } == [3, 3, 3, 2, 2, 1])
        #expect(pauses.withLock { $0 } == [1, 2, 1].map { .seconds($0) })
    }

    /// Requests 1 and 2 fail, and the second switches cleanup off while it runs.
    /// Stated sensitivity: keep the task when cleanup goes off → its second pause is not cancelled → RED.
    @Test
    func theAskingEndsWhenCleanupGoesOffAndGoesOnWhenItIsBack() async {
        let store = Self.makeStore()
        let requests = Mutex(0)
        let cancelled = Mutex<[Bool]>([])
        AppStoreEffects.wire(store, to: Self.targets(
            pronounce: { _, _ in
                #expect(await store.state.cleanupAvailability.isOn)
                let request = requests.withLock { $0 += 1; return $0 }
                if request == 2 { await store.update { $0.config.cleanupEnabled = false } }
                if request < 3 { throw URLError(.timedOut) }
                return "ɑ"
            },
            storePronunciation: Self.storing(in: store)
        ), pause: { _ in cancelled.withLock { $0.append(Task.isCancelled) } })
        store.update(Self.startsWithEntries(1))
        #expect(await waitUntil { cancelled.withLock { $0.count } == 2 })

        store.update { $0.config.cleanupEnabled = true }

        #expect(await waitUntil { store.state.pronunciationConditions == nil })
        #expect(cancelled.withLock { $0 } == [false, true])
        #expect(requests.withLock { $0 } == 3)
    }

    enum Change: CaseIterable {
        case replacedKey, anotherModel, newEntry
    }

    /// The pause here lasts until its task is cancelled.
    /// Stated sensitivity: leave the key generation, the model or the entry count out of the watched value → the
    /// pause goes on in its row → RED; hand the request another model than the chosen one → the models are RED.
    @Test(arguments: Change.allCases)
    func aChangeThatARequestDependsOnEndsAPause(change: Change) async {
        let store = Self.makeStore()
        let chosen = "qwen/qwen3.8-flash"
        let other = "anthropic/claude-haiku-5.5"
        store.update { $0.config.openRouterModel = chosen }
        let models = Mutex<[String]>([])
        let isPausing = Mutex(false)
        AppStoreEffects.wire(store, to: Self.targets(
            pronounce: { _, model in
                if models.withLock({ $0.append(model); return $0.count }) == 1 { throw URLError(.userAuthenticationRequired) }
                return "ɑ"
            },
            storePronunciation: Self.storing(in: store)
        ), pause: { _ in
            isPausing.withLock { $0 = true }
            while !Task.isCancelled { await Task.yield() }
        })
        store.update(Self.startsWithEntries(1))
        #expect(await waitUntil { isPausing.withLock { $0 } })

        store.update {
            switch change {
            case .replacedKey: $0.applyScope(.keySaved)
            case .anotherModel: $0.config.openRouterModel = other
            case .newEntry: $0.vocabulary = Self.vocabulary([nil, nil])
            }
        }

        #expect(await waitUntil { store.state.pronunciationConditions == nil })
        #expect(models.withLock { $0.first } == chosen)
        #expect(models.withLock { $0.last } == (change == .anotherModel ? other : chosen))
    }

    /// The request is the real one, and its key provider gives no key.
    /// Stated sensitivity: treat the missing key like any other failure → a pause and more reads → RED.
    @Test
    func anUnreadableKeyIsReadOnceUntilTheKeyIsReplaced() async {
        let store = Self.makeStore()
        let keys = UnreadableKeyProvider()
        let pauses = Mutex(0)
        AppStoreEffects.wire(store, to: Self.targets(pronounce: { term, model in
            try await TermPronunciationRequest(openRouterKeys: keys).pronunciation(of: term, model: model)
        }), pause: { _ in pauses.withLock { $0 += 1 } })

        store.update(Self.startsWithEntries(2))
        #expect(await waitUntil { keys.reads.withLock { $0 } == 1 })

        store.update { $0.applyScope(.keySaved) }

        #expect(await waitUntil { keys.reads.withLock { $0 } == 2 })
        #expect(pauses.withLock { $0 } == 0)
    }

    private static func vocabulary(_ pronunciations: [String?]) -> VocabularyList {
        .available(pronunciations.enumerated().map { index, pronunciation in
            var record = VocabularyRecord(term: "term-\(index)", category: "term")
            record.id = Int64(index)
            record.pronunciation = pronunciation
            return record
        })
    }

    private static func startsWithEntries(_ count: Int) -> (inout AppState) -> Void {
        { state in
            state.vocabulary = vocabulary(Array(repeating: nil, count: count))
            state.applyScope(.pipelineStarted)
        }
    }

    private static func storing(in store: AppStore) -> (String, Int64) -> Void {
        { pronunciation, id in
            store.update { state in
                state.vocabulary = .available(state.vocabulary.records.map { record in
                    var stored = record
                    if stored.id == id { stored.pronunciation = pronunciation }
                    return stored
                })
            }
        }
    }
}

private final class UnreadableKeyProvider: OpenRouterKeyProvider {
    let reads = Mutex(0)

    func apiKey() throws -> String {
        reads.withLock { $0 += 1 }
        throw CleanupError.missingKey
    }
}

/// Holds every fake fetch until the test opens it, so a fetch stays in flight while
/// the test writes to the store.
private actor FetchGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        for waiter in waiters { waiter.resume() }
        waiters = []
    }
}
