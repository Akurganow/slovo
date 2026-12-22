/// The update-indication state shown in the always-visible status-menu update row,
/// owned by `SlovoCore` so the whole check → download → ready lifecycle is
/// unit-testable without the Sparkle updater. The row is never hidden: `idle` shows
/// an actionable "Check for Updates…" line, `checking` a transient "Checking…",
/// the download/ready states the silent-update progress, `needsInstaller` an update
/// that waits for Sparkle's own window, and `checkFailed` the failure of the last
/// check, download or installation from that window.
public enum UpdateIndication: Equatable, Sendable {
    /// No check in flight and no update staged: the row offers a manual check.
    case idle
    /// A check is in flight (scheduled OR user-initiated); the row reads "Checking…"
    /// and is not actionable until the check finishes.
    case checking
    /// A newer version is downloading silently; the argument is that version.
    case downloading(version: String)
    /// A downloaded update is validated and ready to install; the argument is
    /// that version.
    case ready(version: String)
    /// An update waits that only Sparkle's own window can install, such as one for
    /// which macOS needs an administrator; the argument is that version.
    case needsInstaller(version: String)
    /// The last check, download or installation from Sparkle's window failed; the row
    /// says so until the next check starts.
    case checkFailed

    /// The next indication state after an updater event, keeping the whole
    /// check → download → ready lifecycle a pure reduction the menu can test
    /// without Sparkle.
    ///
    /// Total over every (state, event) pair (house idiom: `DictationFsm`).
    /// `downloadStarted` and `downloaded` carry the EVENT's version, never the
    /// current state's, so the indication always names what the updater reported.
    /// A `ready` update NEVER regresses to a check or idle row — only a fresh
    /// `downloadStarted` or an `installerNeeded` moves it on. `needsInstaller` lasts
    /// as long as Sparkle's session: its end returns the row to idle, or to
    /// `checkFailed` after an error.
    public func applying(_ event: UpdaterEvent) -> UpdateIndication {
        switch event {
        case .checkStarted:
            // Any check began (scheduled or manual): show Checking… — but never regress
            // a staged update (a background re-check must not hide the Restart row) nor
            // an in-flight download.
            switch self {
            case .ready, .downloading, .needsInstaller:
                return self
            case .idle, .checking, .checkFailed:
                return .checking
            }
        case .found:
            // Found ≠ downloading: indication advances only when bytes move, so a
            // found-but-not-yet-downloading update keeps the current state (a check that
            // found something stays "Checking…" until the download actually starts).
            return self
        case .downloadStarted(let version):
            return .downloading(version: version)
        case .downloaded(let version):
            // The event names what was downloaded, so a validated update is ready from
            // any state.
            return .ready(version: version)
        case .installerNeeded(let version):
            return .needsInstaller(version: version)
        case .notFound:
            // A check found no update: back to the idle "Check for Updates…" row, but
            // never regress a staged update, an in-flight download or a failure.
            switch self {
            case .ready, .downloading, .checkFailed:
                return self
            case .idle, .checking, .needsInstaller:
                return .idle
            }
        case .checkFinished:
            // The cycle is over: no check runs, and Sparkle no longer holds an update
            // for its window. Downloading/ready are mid/post-download states the
            // finished CHECK must not disturb, and it must not erase a recorded failure;
            // idle stays idle.
            switch self {
            case .checking, .needsInstaller:
                return .idle
            case .idle, .downloading, .ready, .checkFailed:
                return self
            }
        case .aborted:
            // A downloaded update never regresses — a failed immediate install from
            // `ready` keeps the Restart row for another try. A stop without a failure
            // returns to the idle check row but never erases a recorded failure.
            switch self {
            case .ready, .checkFailed:
                return self
            case .idle, .checking, .downloading, .needsInstaller:
                return .idle
            }
        case .failed:
            // The same never-regress rule: a failed immediate install from `ready` keeps
            // the Restart row. Every other state shows the failure until the next check.
            if case .ready = self {
                return self
            }
            return .checkFailed
        }
    }
}

/// An updater lifecycle signal the indication state reduces over, mirroring the
/// silent Sparkle pipeline (check started → found → downloading → ready, or
/// not-found / finished / aborted) without depending on any Sparkle type.
public enum UpdaterEvent: Sendable {
    /// A check session began — scheduled or user-initiated. Fired for EVERY check
    /// (via Sparkle's `mayPerformUpdateCheck` gate), so a scheduled check also shows
    /// "Checking…", not only the manual button.
    case checkStarted
    /// A newer release was found; the silent download is about to start.
    case found
    /// The download of a newer version began; the argument is that version.
    case downloadStarted(version: String)
    /// A newer version finished downloading and validating; the argument is that
    /// version.
    case downloaded(version: String)
    /// Sparkle holds an update it cannot install silently and leaves showing it to
    /// the app; the argument is that version.
    case installerNeeded(version: String)
    /// A check finished finding no newer version (Sparkle's `updaterDidNotFindUpdate`).
    case notFound
    /// A check cycle finished, whatever its outcome (Sparkle's `didFinishUpdateCycle`).
    /// `UpdaterCoordinator` says when Sparkle skips it.
    case checkFinished
    /// The check or the download stopped without a failure, such as Sparkle's no-update
    /// abort or a cancelled download.
    case aborted
    /// A check, a download or an installation failed.
    case failed
}
