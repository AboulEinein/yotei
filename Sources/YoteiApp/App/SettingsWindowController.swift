import AppKit
import SwiftUI
import YoteiCore

enum SettingsTab: Int, CaseIterable {
    case general = 0
    case calendarSets = 1
    case menuBar = 2

    var title: String {
        switch self {
        case .general:
            return "General"
        case .calendarSets:
            return "Calendar Sets"
        case .menuBar:
            return "Menu Bar"
        }
    }

    var symbolName: String {
        switch self {
        case .general:
            return "gearshape"
        case .calendarSets:
            return "calendar"
        case .menuBar:
            return "menubar.rectangle"
        }
    }

    var preferredContentSize: NSSize {
        switch self {
        case .general:
            return NSSize(width: 480, height: 536)
        case .calendarSets:
            return NSSize(width: 640, height: 440)
        case .menuBar:
            return NSSize(width: 480, height: 681)
        }
    }
}

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let store: YoteiStore
    private let updateController: UpdateController
    private var window: NSWindow?
    private var tabViewController: SettingsTabViewController?

    init(store: YoteiStore, updateController: UpdateController) {
        self.store = store
        self.updateController = updateController
        super.init()
    }

    func open(tab: SettingsTab = .calendarSets) {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        let window = ensureWindow()
        tabViewController?.select(tab: tab, animated: window.isVisible)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func showIfOpen() {
        guard let window, window.isVisible || window.isMiniaturized else { return }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        if NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    private func ensureWindow() -> NSWindow {
        if let existing = window {
            return existing
        }

        let tabController = SettingsTabViewController(
            store: store,
            updateController: updateController
        )
        let initialSize = SettingsTab.calendarSets.preferredContentSize

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = SettingsTab.calendarSets.title
        window.toolbarStyle = .preference
        window.contentViewController = tabController
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()

        self.tabViewController = tabController
        self.window = window
        tabController.select(tab: .calendarSets, animated: false)
        return window
    }
}

/// Native macOS `.toolbar` preference `NSTabViewController` with smooth per-pane window resizing.
@MainActor
private final class SettingsTabViewController: NSTabViewController {
    private let store: YoteiStore
    private let updateController: UpdateController

    init(store: YoteiStore, updateController: UpdateController) {
        self.store = store
        self.updateController = updateController
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tabStyle = .toolbar
        transitionOptions = []

        addTabViewItem(
            makeTabItem(
                tab: .general,
                rootView: GeneralSettingsView(store: store, updateController: updateController)
            )
        )
        addTabViewItem(makeTabItem(tab: .calendarSets, rootView: CalendarSetsSettingsView(store: store)))
        addTabViewItem(makeTabItem(tab: .menuBar, rootView: MenuBarSettingsView(store: store)))
    }

    func select(tab: SettingsTab, animated: Bool) {
        guard tabViewItems.indices.contains(tab.rawValue) else { return }
        selectedTabViewItemIndex = tab.rawValue
        updateWindowForSelectedTab(animated: animated)
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        updateWindowForSelectedTab(animated: true)
    }

    private func makeTabItem<V: View>(tab: SettingsTab, rootView: V) -> NSTabViewItem {
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.preferredContentSize = tab.preferredContentSize

        let item = NSTabViewItem(viewController: hostingController)
        item.label = tab.title
        item.identifier = tab.title
        item.image = NSImage(systemSymbolName: tab.symbolName, accessibilityDescription: tab.title)
        return item
    }

    private func updateWindowForSelectedTab(animated: Bool) {
        guard let tab = SettingsTab(rawValue: selectedTabViewItemIndex),
              let window = view.window else {
            return
        }

        window.title = tab.title
        let targetContentSize = resolvedContentSize(for: tab)
        let currentFrame = window.frame
        let newFrameSize = window.frameRect(forContentRect: NSRect(origin: .zero, size: targetContentSize)).size
        let newOriginY = currentFrame.maxY - newFrameSize.height
        let targetFrame = NSRect(
            x: currentFrame.origin.x,
            y: newOriginY,
            width: newFrameSize.width,
            height: newFrameSize.height
        )

        if animated && window.isVisible {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                window.animator().setFrame(targetFrame, display: true)
            }
        } else {
            window.setFrame(targetFrame, display: true)
        }
    }

    private func resolvedContentSize(for tab: SettingsTab) -> NSSize {
        if tab == .calendarSets {
            return tab.preferredContentSize
        }
        guard tabViewItems.indices.contains(tab.rawValue),
              let contentView = tabViewItems[tab.rawValue].viewController?.view else {
            return tab.preferredContentSize
        }
        contentView.layoutSubtreeIfNeeded()
        let fitting = contentView.fittingSize
        let width = tab.preferredContentSize.width
        let height = fitting.height > 80 ? fitting.height : tab.preferredContentSize.height
        return NSSize(width: width, height: height)
    }
}
