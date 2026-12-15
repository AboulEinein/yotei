import AppKit
import Foundation
import Observation
import Sparkle

/// Coordinates Sparkle 2 automatic updates while staying inert and dialog-free
/// in unsigned/source-built dev builds, `--mock` runs, and `--snapshot-dir` renders.
@MainActor
@Observable
final class UpdateController {
    static let releasesURL = URL(string: "https://github.com/AboulEinein/yotei/releases")!

    /// `true` when `SUPublicEDKey` is populated in the app bundle's `Info.plist`.
    let isConfiguredForAutoUpdates: Bool
    private(set) var canCheckForUpdates: Bool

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
    private var canCheckObservation: NSKeyValueObservation?
    @ObservationIgnored
    private var autoCheckObservation: NSKeyValueObservation?
    @ObservationIgnored
    private var autoDownloadObservation: NSKeyValueObservation?

    init(isMockMode: Bool = false, isSnapshotMode: Bool = false) {
        let publicKey = (Bundle.main.infoDictionary?["SUPublicEDKey"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let configured = !publicKey.isEmpty
        self.isConfiguredForAutoUpdates = configured

        if configured && !isMockMode && !isSnapshotMode {
            let controller = SPUStandardUpdaterController(
                startingUpdater: true,
                updaterDelegate: nil,
                userDriverDelegate: nil
            )
            self.updaterController = controller
            self.canCheckForUpdates = controller.updater.canCheckForUpdates
            self.automaticallyChecksStorage = controller.updater.automaticallyChecksForUpdates
            self.automaticallyDownloadsStorage = controller.updater.automaticallyDownloadsUpdates

            self.canCheckObservation = controller.updater.observe(
                \.canCheckForUpdates,
                options: [.new]
            ) { [weak self] _, change in
                guard let newValue = change.newValue else { return }
                Task { @MainActor [weak self] in
                    self?.canCheckForUpdates = newValue
                }
            }

            self.autoCheckObservation = controller.updater.observe(
                \.automaticallyChecksForUpdates,
                options: [.new]
            ) { [weak self] _, change in
                guard let newValue = change.newValue else { return }
                Task { @MainActor [weak self] in
                    self?.automaticallyChecksStorage = newValue
                }
            }

            self.autoDownloadObservation = controller.updater.observe(
                \.automaticallyDownloadsUpdates,
                options: [.new]
            ) { [weak self] _, change in
                guard let newValue = change.newValue else { return }
                Task { @MainActor [weak self] in
                    self?.automaticallyDownloadsStorage = newValue
                }
            }
        } else {
            self.updaterController = nil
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
}
