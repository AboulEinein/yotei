import AppKit
import CoreGraphics
import Foundation
import Observation

/// Lightweight, permission-free detector for macOS display mirroring and screen sharing sessions.
///
/// Avoids any API that triggers macOS Screen Recording TCC prompts.
@MainActor
@Observable
public final class ScreenSharingMonitor {
    /// Whether macOS display mirroring or a system screen sharing agent is currently detected.
    public private(set) var isSystemScreenSharing: Bool = false

    /// Manual one-click privacy override (e.g. from the menu bar right-click menu).
    public var manualPrivacyMode: Bool = false

    /// Combined privacy flag: `true` if either system screen sharing or manual privacy mode is active.
    public var isPrivacyActive: Bool {
        manualPrivacyMode || isSystemScreenSharing
    }

    private let pollIntervalSeconds: TimeInterval
    private let detector: @MainActor () -> Bool
    private var pollTask: Task<Void, Never>?
    private var notificationTasks: [Task<Void, Never>] = []

    public init(
        pollIntervalSeconds: TimeInterval = 5.0,
        detector: (@MainActor () -> Bool)? = nil
    ) {
        self.pollIntervalSeconds = max(1.0, pollIntervalSeconds)
        self.detector = detector ?? ScreenSharingMonitor.defaultSystemDetector
        self.isSystemScreenSharing = self.detector()
    }

    /// Starts periodic polling, screen-parameter observation, and workspace app launch/terminate observation.
    public func start() {
        stop()
        checkNow()

        let intervalNanos = UInt64(pollIntervalSeconds * 1_000_000_000)
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: intervalNanos)
                guard !Task.isCancelled, let self else { break }
                self.checkNow()
            }
        }

        let screenParamsTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(
                named: NSApplication.didChangeScreenParametersNotification
            ) {
                guard !Task.isCancelled, let self else { break }
                self.checkNow()
            }
        }

        let appLaunchTask = Task { [weak self] in
            for await _ in NSWorkspace.shared.notificationCenter.notifications(
                named: NSWorkspace.didLaunchApplicationNotification
            ) {
                guard !Task.isCancelled, let self else { break }
                self.checkNow()
            }
        }

        let appTerminateTask = Task { [weak self] in
            for await _ in NSWorkspace.shared.notificationCenter.notifications(
                named: NSWorkspace.didTerminateApplicationNotification
            ) {
                guard !Task.isCancelled, let self else { break }
                self.checkNow()
            }
        }

        notificationTasks = [screenParamsTask, appLaunchTask, appTerminateTask]
    }

    /// Stops all background monitoring tasks.
    public func stop() {
        pollTask?.cancel()
        pollTask = nil
        for task in notificationTasks {
            task.cancel()
        }
        notificationTasks.removeAll()
    }

    /// Immediately re-evaluates screen sharing / display mirroring status.
    public func checkNow() {
        let detected = detector()
        if detected != isSystemScreenSharing {
            isSystemScreenSharing = detected
        }
    }

    /// Default non-privileged system detector using CoreGraphics display mirroring and `NSWorkspace` running apps.
    @MainActor
    public static func defaultSystemDetector() -> Bool {
        // 1. Hardware or AirPlay display mirroring check (zero TCC permissions required).
        let mainDisplay = CGMainDisplayID()
        if CGDisplayIsInMirrorSet(mainDisplay) != 0 {
            return true
        }
        if CGDisplayMirrorsDisplay(mainDisplay) != kCGNullDirectDisplay {
            return true
        }

        // 2. Non-privileged check for active macOS Screen Sharing host agents.
        let screenSharingBundleIDs: Set<String> = [
            "com.apple.screensharing.agent",
            "com.apple.ScreenSharingAgent"
        ]
        for app in NSWorkspace.shared.runningApplications {
            if let bundleID = app.bundleIdentifier, screenSharingBundleIDs.contains(bundleID) {
                return true
            }
        }

        return false
    }
}
