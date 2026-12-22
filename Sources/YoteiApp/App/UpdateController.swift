import AppKit
import Foundation
import Observation
import Sparkle

struct AvailableUpdate: Equatable, Sendable {
    let version: String
    let isDownloadedReadyToInstall: Bool
}

/// Coordinates Sparkle 2 automatic updates while staying inert and dialog-free
/// in unsigned/source-built dev builds, `--mock` runs, and `--snapshot-dir` renders.
///
/// Implements Sparkle 2's gentle scheduled update reminders for menu bar (`LSUIElement`)
/// apps so background update checks surface subtle, non-intrusive indicators in the
/// menu bar, popover, context menu, and Settings instead of interrupting with modal alerts.
@MainActor
@Observable
final class UpdateController {
    static let releasesURL = URL(string: "https://github.com/AboulEinein/yotei/releases")!

    /// `true` when `SUPublicEDKey` is populated in the app bundle's `Info.plist`.
    let isConfiguredForAutoUpdates: Bool
    private(set) var canCheckForUpdates: Bool
    private(set) var availableUpdate: AvailableUpdate?
    var isBannerDismissed: Bool = false

    var hasAvailableUpdate: Bool {
        availableUpdate != nil
    }

    var shouldShowUpdateBanner: Bool {
        availableUpdate != nil && !isBannerDismissed
    }

    private var automaticallyChecksStorage: Bool
    private var automaticallyDownloadsStorage: Bool

    var automaticallyChecksForUpdates: Bool {
        get { automaticallyChecksStorage }
        set {
            guard let updater = updaterController?.updater else { return }
            updater.automaticallyChecksForUpdates = newValue
            automaticallyChecksStorage = newValue
            if !newValue && automaticallyDownloadsStorage {
                updater.automaticallyDownloadsUpdates = false
                automaticallyDownloadsStorage = false
            }
        }
    }

    var automaticallyDownloadsUpdates: Bool {
        get { automaticallyDownloadsStorage }
        set {
            guard let updater = updaterController?.updater else { return }
            if newValue && !automaticallyChecksStorage {
                updater.automaticallyChecksForUpdates = true
                automaticallyChecksStorage = true
            }
            updater.automaticallyDownloadsUpdates = newValue
            automaticallyDownloadsStorage = newValue
        }
    }

    var appVersionString: String {
        let info = Bundle.main.infoDictionary
        let shortVersion = (info?["CFBundleShortVersionString"] as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "0.1.0"
        let buildNumber = (info?["CFBundleVersion"] as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "1"
        return "\(shortVersion) (\(buildNumber))"
    }

    @ObservationIgnored
    private var updaterController: SPUStandardUpdaterController?
    @ObservationIgnored
    private var delegateProxy: SparkleDelegateProxy?
    @ObservationIgnored
    private var immediateInstallHandler: (() -> Void)?
    @ObservationIgnored
    private var canCheckObservation: NSKeyValueObservation?
    @ObservationIgnored
    private var autoCheckObservation: NSKeyValueObservation?
    @ObservationIgnored
    private var autoDownloadObservation: NSKeyValueObservation?

    init(
        isMockMode: Bool = false,
        isSnapshotMode: Bool = false,
        previewAvailableUpdate: AvailableUpdate? = nil
    ) {
        let publicKey = (Bundle.main.infoDictionary?["SUPublicEDKey"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let configured = !publicKey.isEmpty
        self.isConfiguredForAutoUpdates = configured
        self.availableUpdate = previewAvailableUpdate

        if configured && !isMockMode && !isSnapshotMode {
            let proxy = SparkleDelegateProxy()
            self.delegateProxy = proxy

            let controller = SPUStandardUpdaterController(
                startingUpdater: false,
                updaterDelegate: proxy,
                userDriverDelegate: proxy
            )
            self.updaterController = controller
            self.canCheckForUpdates = false
            self.automaticallyChecksStorage = false
            self.automaticallyDownloadsStorage = false

            proxy.owner = self
            controller.startUpdater()

            // Sparkle reports `canCheckForUpdates == false` until the updater has started.
            self.canCheckForUpdates = controller.updater.canCheckForUpdates
            self.automaticallyChecksStorage = controller.updater.automaticallyChecksForUpdates
            self.automaticallyDownloadsStorage = controller.updater.automaticallyDownloadsUpdates

            self.canCheckObservation = controller.updater.observe(
                \.canCheckForUpdates,
                options: [.initial, .new]
            ) { [weak self] _, change in
                guard let newValue = change.newValue else { return }
                Task { @MainActor [weak self] in
                    self?.canCheckForUpdates = newValue
                }
            }

            self.autoCheckObservation = controller.updater.observe(
                \.automaticallyChecksForUpdates,
                options: [.initial, .new]
            ) { [weak self] _, change in
                guard let newValue = change.newValue else { return }
                Task { @MainActor [weak self] in
                    self?.automaticallyChecksStorage = newValue
                }
            }

            self.autoDownloadObservation = controller.updater.observe(
                \.automaticallyDownloadsUpdates,
                options: [.initial, .new]
            ) { [weak self] _, change in
                guard let newValue = change.newValue else { return }
                Task { @MainActor [weak self] in
                    self?.automaticallyDownloadsStorage = newValue
                }
            }
        } else {
            self.updaterController = nil
            self.delegateProxy = nil
            self.canCheckForUpdates = true
            self.automaticallyChecksStorage = false
            self.automaticallyDownloadsStorage = false
        }
    }

    func checkForUpdates() {
        if let updaterController {
            NSApp.activate(ignoringOtherApps: true)
            updaterController.checkForUpdates(nil)
        } else {
            NSWorkspace.shared.open(Self.releasesURL)
        }
    }

    /// Immediately installs a downloaded update if ready, or opens Sparkle's update sheet.
    func installOrCheckForUpdates() {
        if let immediateInstallHandler {
            NSApp.activate(ignoringOtherApps: true)
            immediateInstallHandler()
            return
        }
        checkForUpdates()
    }

    func dismissUpdateBanner() {
        isBannerDismissed = true
    }

    // MARK: - Sparkle Delegate Callbacks

    fileprivate func handleFoundUpdate(version: String, isDownloaded: Bool) {
        let trimmed = version.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedVersion = trimmed.isEmpty ? "new" : trimmed
        let next = AvailableUpdate(
            version: resolvedVersion,
            isDownloadedReadyToInstall: isDownloaded
        )
        if availableUpdate?.version != next.version || (isDownloaded && availableUpdate?.isDownloadedReadyToInstall != true) {
            isBannerDismissed = false
        }
        availableUpdate = next
    }

    fileprivate func handleDownloadedUpdateReadyOnQuit(
        version: String,
        immediateInstallHandler: @escaping () -> Void
    ) {
        self.immediateInstallHandler = immediateInstallHandler
        handleFoundUpdate(version: version, isDownloaded: true)
    }

    fileprivate func handleNoUpdateFound() {
        immediateInstallHandler = nil
        availableUpdate = nil
        isBannerDismissed = false
    }

    fileprivate func handleUpdateSessionFinished() {
        // Keep indicator visible if Sparkle already staged an install-on-quit update.
        guard immediateInstallHandler == nil else { return }
        availableUpdate = nil
        isBannerDismissed = false
    }
}

/// `NSObject` bridge conforming to Sparkle's Objective-C delegate protocols
/// and forwarding events cleanly onto `UpdateController` on `@MainActor`.
@MainActor
private final class SparkleDelegateProxy: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    weak var owner: UpdateController?

    // MARK: - SPUStandardUserDriverDelegate (Gentle Reminders)

    nonisolated var supportsGentleScheduledUpdateReminders: Bool {
        true
    }

    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        // Always surface scheduled background updates via Yotei's gentle indicator
        // rather than popping a modal dialog over the user's work.
        false
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        let version = update.displayVersionString
        MainActor.assumeIsolated {
            owner?.handleFoundUpdate(version: version, isDownloaded: false)
        }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated {
            owner?.handleUpdateSessionFinished()
        }
    }

    // MARK: - SPUUpdaterDelegate

    nonisolated func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let version = item.displayVersionString
        MainActor.assumeIsolated {
            owner?.handleFoundUpdate(version: version, isDownloaded: false)
        }
    }

    nonisolated func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
        MainActor.assumeIsolated {
            owner?.handleNoUpdateFound()
        }
    }

    nonisolated func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        MainActor.assumeIsolated {
            owner?.handleNoUpdateFound()
        }
    }

    nonisolated func updater(
        _ updater: SPUUpdater,
        willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        let version = item.displayVersionString
        nonisolated(unsafe) let installBlock = immediateInstallHandler
        MainActor.assumeIsolated {
            owner?.handleDownloadedUpdateReadyOnQuit(
                version: version,
                immediateInstallHandler: installBlock
            )
        }
        return true
    }
}
