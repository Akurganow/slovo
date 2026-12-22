import Foundation
import SlovoCore
import notify

// Keyboard control (the Accessibility permission) can be switched off while Slovo runs.
// The key tap must then go, or it blocks typing in every app
// (`docs/references/macos-fn-hotkey.md`, "slovo gotchas"). The permission is read on
// events, never on a timer: the three below, and each disable the monitor reports.
extension AppDelegate {
    func startObservingKeyboardAccess() {
        var token = NOTIFY_TOKEN_INVALID
        let status = notify_register_dispatch("com.apple.tcc.access.changed", &token, .main) { [weak self] _ in
            self?.checkKeyboardAccess()
        }
        if status != NOTIFY_STATUS_OK {
            logger.error("permission change listener failed")
        }
        // Immediately, because AppKit suspends distributed notifications while the app is
        // not active (`NSDistributedNotificationCenter.h`, the comment on `suspended`,
        // macOS 27.3 SDK), and Slovo seldom is.
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(accessibilityListChanged),
            name: Notification.Name("com.apple.accessibility.api"),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        checkKeyboardAccess()
    }

    @objc
    private func accessibilityListChanged(_ notification: Notification) {
        checkKeyboardAccess()
    }

    /// With the permission, enables a tap macOS disabled. Without it, removes the tap and
    /// shows the setup menu.
    func checkKeyboardAccess() {
        // Only while a tap runs. A setup or recovery menu has none behind it, and reading
        // the trust answer at the moment of a grant can pin the old one (commit message
        // `977608da`, handy-computer/handy-keys). A rebuild reads the permission itself,
        // and nothing would take down a setup menu shown while it runs.
        guard store.state.menuMode == .dictation, !isRebuildingPipeline,
              let monitor = composition?.hotkeyMonitor else { return }
        let steps = FirstRunFlow.pendingSteps(permissions: SystemPermissionPreflighter().preflight())
        guard steps.contains(.requestAccessibility) else {
            monitor.enableIfDisabled()
            return
        }
        monitor.stop()
        presentOnboarding(steps)
    }
}
