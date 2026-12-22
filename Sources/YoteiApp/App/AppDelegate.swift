import AppKit
import Foundation
import YoteiCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: YoteiStore?
    private var updateController: UpdateController?
    private var statusBarController: StatusBarController?
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let snapshotDir = Self.snapshotDirectoryArgument() {
            Task { @MainActor in
                await SnapshotRenderer.run(outputDirectoryPath: snapshotDir)
            }
            return
        }

        configureMinimalEditMenu()

        let useMock = Self.shouldUseMockMode()
        let store: YoteiStore
        if useMock {
            let mockProvider = MockCalendarProvider()
            let setStore = CalendarSetStore(storageURL: nil)
            setStore.seedMockDefaultsIfNeeded(calendars: MockCalendarProvider.mockCalendars)
            store = YoteiStore(calendarProvider: mockProvider, setStore: setStore)
        } else {
            let eventKitProvider = EventKitCalendarProvider()
            let setStore = CalendarSetStore()
            store = YoteiStore(calendarProvider: eventKitProvider, setStore: setStore)
        }

        let updateController = UpdateController(isMockMode: useMock, isSnapshotMode: false)
        let settingsController = SettingsWindowController(
            store: store,
            updateController: updateController
        )
        let statusController = StatusBarController(
            store: store,
            updateController: updateController,
            isMockMode: useMock,
            onOpenSettings: { [weak settingsController] tab in
                settingsController?.open(tab: tab)
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        self.store = store
        self.updateController = updateController
        self.settingsWindowController = settingsController
        self.statusBarController = statusController

        store.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        statusBarController?.stop()
        store?.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if flag {
            settingsWindowController?.showIfOpen()
        } else {
            // Relaunching the app is the only way into Settings when the notch hides the menu bar icon.
            settingsWindowController?.open(tab: .general)
        }
        return true
    }

    private static func shouldUseMockMode() -> Bool {
        if CommandLine.arguments.contains("--mock") {
            return true
        }
        if ProcessInfo.processInfo.environment["YOTEI_USE_MOCK"] == "1" {
            return true
        }
        return false
    }

    private static func snapshotDirectoryArgument() -> String? {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--snapshot-dir"),
              args.indices.contains(index + 1) else {
            return nil
        }
        let path = args[index + 1]
        return path.isEmpty ? nil : path
    }

    /// Provides standard macOS text editing shortcuts (`⌘C`, `⌘V`, `⌘X`, `⌘A`, `⌘W`, `⌘Q`)
    /// for Settings fields and selectable notes without adding a Dock icon.
    private func configureMinimalEditMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "Yotei")
        appMenu.addItem(
            withTitle: "Quit Yotei",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }
}
