import ApplicationServices
import AVFoundation
import CoreGraphics

/// Real TCC implementation of `PermissionPreflighter`.
///
/// The grant prompts are exercised on a clean machine via the runbook.
public struct SystemPermissionPreflighter: PermissionPreflighter {
    private static let accessibilityPromptOption = "AXTrustedCheckOptionPrompt"

    public init() {}

    public func preflight() -> PermissionStatus {
        PermissionStatus(
            accessibility: isAccessibilityTrusted(),
            inputMonitoring: isInputMonitoringGranted(),
            microphone: isMicrophoneAuthorized()
        )
    }

    private func isAccessibilityTrusted() -> Bool {
        // Query only — never passes the prompt option here (preflight must not
        // surface a dialog as a side effect).
        AXIsProcessTrustedWithOptions(nil) && mayRunActiveTap()
    }

    /// Asks macOS afresh whether Slovo may run an active event tap. The trust answer can
    /// stay true in a running process after the permission is gone (source code, the
    /// comment on `may_run_active_tap` in handy-computer/handy-keys at `00e49cc0`; its
    /// pull request 43 names macOS 27.2). Ask only after that answer is true, so a Mac
    /// that never granted the permission is not probed.
    ///
    /// A tap is normally enabled when created (`CGEvent.h`, the comment on
    /// `CGEventTapEnable`, macOS 27.3 SDK) and no run loop serves this one, so it sits at
    /// the tail and matches no real event: it can hold up no input.
    private func mayRunActiveTap() -> Bool {
        guard let probe = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .tailAppendEventTap,
            options: .defaultTap,
            eventsOfInterest: 1 << CGEventType.null.rawValue,
            callback: { _, _, event, _ in Unmanaged.passUnretained(event) },
            userInfo: nil
        ) else { return false }
        CFMachPortInvalidate(probe)
        return true
    }

    private func isInputMonitoringGranted() -> Bool {
        CGPreflightListenEventAccess()
    }

    private func isMicrophoneAuthorized() -> Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }
}

/// The production `MicrophoneAuthorizer` conformer, so the live
/// `AVAudioEngineRecorder` can be constructed with a real authorizer (the narrow
/// seam previously had only a test fake). Not exercised in CI.
extension SystemPermissionPreflighter: MicrophoneAuthorizer {
    public func isMicrophoneAuthorized() async -> Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }
}

extension SystemPermissionPreflighter: PermissionRequester {
    public func request(_ permission: SystemPermission) async -> Bool {
        switch permission {
        case .microphone:
            await requestMicrophoneAccess()
        case .accessibility:
            requestAccessibilityAccess()
        case .inputMonitoring:
            requestInputMonitoringAccess()
        }
    }

    private func requestMicrophoneAccess() async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    private func requestAccessibilityAccess() -> Bool {
        let options = [Self.accessibilityPromptOption: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options) && mayRunActiveTap()
    }

    private func requestInputMonitoringAccess() -> Bool {
        CGRequestListenEventAccess()
    }
}
