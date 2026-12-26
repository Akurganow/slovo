import Foundation
import SlovoCore
import os

enum AppComposition {
    struct Live {
        let orchestrator: Orchestrator
        let hotkeyMonitor: CGEventTapHotkeyMonitor
        let onboardingSteps: [OnboardingStep]
        let permissionRequester: any PermissionRequester
        let modelWarmUp: Task<Void, any Error>
        let cueController: any DictationCueController
        let recorder: AVAudioEngineRecorder
    }

    private static let storageLog = Logger(subsystem: "com.slovo.app", category: "storage")

    /// Nil when the database does not open. The log line names no path and no
    /// error: an error's text may carry SQL or a row's values.
    static func openPersonalization() -> GRDBPersonalizationSource? {
        do {
            let database = try PersonalizationDatabase.open(
                at: personalizationDatabasePath().path,
                passphrase: PersonalizationDatabasePassphrase.derive
            )
            let log = RedactionSafeLog(subsystem: "com.slovo.app", category: "pipeline")
            return GRDBPersonalizationSource(database: database, log: log)
        } catch {
            storageLog.error("personalization database unavailable")
            return nil
        }
    }

    /// What the app builds once per launch and hands to every composition, so a
    /// rebuild never starts a second download, database connection or injector, and
    /// never loses the clipboard restore a dictation left pending. The personalization
    /// is nil when the database did not open.
    struct Shared {
        let speechModel: SharedSpeechModel
        let injector: ClipboardPasteInjector
        let personalization: GRDBPersonalizationSource?
    }

    static func makeLive(
        state: AppState,
        openRouterKeyProvider: KeychainOpenRouterKeyProvider,
        shared: Shared,
        settings: @escaping @Sendable () async -> DictationSettings,
        statusReporter: @escaping @Sendable (StatusMessage) -> Void = { _ in },
        onCleanupFailure: (@Sendable (CleanupError) -> Void)? = nil
    ) -> Live {
        let config = state.config
        let log = RedactionSafeLog(subsystem: "com.slovo.app", category: "pipeline")
        let permissionPreflighter = SystemPermissionPreflighter()
        let vocabulary: any PersonalizationSource = shared.personalization ?? EmptyPersonalizationSource()
        // Every composition preloads the ONE speech model it was handed, so this
        // rebuild joins a load already in flight or retries a failed one, and the
        // app can gate dictation on its own warm-up either way. The dictation gate
        // also waits for the request for the audio component list.
        let modelWarmUp = shared.speechModel.startWarmUp(alongside: AVAudioEngineRecorder.requestAudioComponentList)
        let transcriber = shared.speechModel.transcriber
        let cleaner = CleanupRoute(
            openRouterKeys: openRouterKeyProvider,
            promptBuilder: PromptBuilder(examples: .bundled),
            log: log,
            check: JevCleanupCheck(openRouterKeys: openRouterKeyProvider)
        )
        let cueController = AudioServicesDictationCueController(
            isEnabled: config.playsDictationSoundCues
        )
        let recorder = AVAudioEngineRecorder(authorizer: permissionPreflighter, preferredInputDevice: config.preferredInputDevice)
        var dependencies = Dependencies(
            transcriber: transcriber,
            cleaner: cleaner,
            injector: shared.injector,
            personalization: vocabulary,
            audio: CoreAudioOutputMute(),
            recorder: recorder,
            cueController: cueController,
            log: log,
            settings: settings,
            statusReporter: statusReporter,
            inputSourceLanguage: SystemInputSourceLanguageReader()
        )
        dependencies.onCleanupFailure = onCleanupFailure

        return Live(
            orchestrator: Orchestrator(dependencies: dependencies),
            hotkeyMonitor: CGEventTapHotkeyMonitor(configuration: config.hotkeyConfiguration),
            onboardingSteps: FirstRunFlow.pendingSteps(
                permissions: permissionPreflighter.preflight()
            ),
            permissionRequester: permissionPreflighter,
            modelWarmUp: modelWarmUp,
            cueController: cueController,
            recorder: recorder
        )
    }

    /// The vocabulary while the database is not open: no terms, so the cleanup
    /// prompt carries no vocabulary block.
    private struct EmptyPersonalizationSource: PersonalizationSource {
        func vocabulary() -> [Term] {
            []
        }
    }

    private static func personalizationDatabasePath() throws -> URL {
        let fileManager = FileManager.default
        let applicationSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = applicationSupport.appending(path: "slovo", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "slovo.db", directoryHint: .notDirectory)
    }
}
