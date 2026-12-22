/// The single updater control the automatic-update preference drives, named to
/// match `SPUUpdater.automaticallyChecksForUpdates` so the app target can conform
/// Sparkle's updater to it retroactively. Declared in `SlovoCore` with no Sparkle
/// import, keeping the activation policy pure and unit-testable.
public protocol UpdaterSwitch: AnyObject {
    /// Whether the updater runs its scheduled background checks. The preference
    /// toggles this one property. Off stops those checks only: **Check for Updates…**
    /// still asks the feed and downloads a found update (`SPUUpdater.m` and
    /// `SPUUpdaterSettings.m`, Sparkle 2.10.1).
    var automaticallyChecksForUpdates: Bool { get set }
}

/// Applies the user's automatic-update preference to an `UpdaterSwitch`, so the
/// "off ⇒ no scheduled check" rule lives in one pure, testable place rather than
/// in the app's Sparkle wiring.
public enum UpdaterActivation {
    /// Configures `updater` from the stored preference in a single assignment, so
    /// "off ⇒ no scheduled check" holds with no transient on-then-off window that
    /// would leak one.
    public static func apply(automaticUpdatesEnabled: Bool, to updater: UpdaterSwitch) {
        updater.automaticallyChecksForUpdates = automaticUpdatesEnabled
    }
}
