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
            return NSSize(width: 480, height: 642)
        case .calendarSets:
            return NSSize(width: 680, height: 480)
        case .menuBar:
            return NSSize(width: 480, height: 763)
        }
    }
}

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let store: YoteiStore
    private let updateController: UpdateController
    private var window: NSWindow?
    private var tabViewController: SettingsTabViewController?

    static func windowTitle(for tab: SettingsTab) -> String {
        YoteiBuildEnvironment.isDevBuild ? "\(tab.title) [DEV]" : tab.title
    }

    init(store: YoteiStore, updateController: UpdateController) {
        self.store = store
        self.updateController = updateController
        super.init()
    }

    func open(tab: SettingsTab = .calendarSets) {
        YoteiActions.invalidateCalendarApps()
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

    func windowDidEndLiveResize(_ notification: Notification) {
        tabViewController?.rememberResizedContentSize()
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
        window.title = Self.windowTitle(for: .calendarSets)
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
    /// Content size the user gave the resizable Calendar Sets tab, restored when returning to it.
    private var calendarSetsContentSize = SettingsTab.calendarSets.preferredContentSize

    /// Gap between the content height limit and the screen's visible height, which covers the
    /// title bar and toolbar so the window stays clear of the Dock.
    private static let screenVerticalMargin: CGFloat = 96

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
        // `updateWindowForSelectedTab` owns the window size; tall tabs scroll inside it.
        hostingController.sizingOptions = []

        let item = NSTabViewItem(viewController: hostingController)
        item.label = tab.title
        item.identifier = tab.title
        item.image = NSImage(systemSymbolName: tab.symbolName, accessibilityDescription: tab.title)
        return item
    }

    func rememberResizedContentSize() {
        guard selectedTabViewItemIndex == SettingsTab.calendarSets.rawValue,
              let window = view.window else {
            return
        }
        calendarSetsContentSize = window.contentRect(forFrameRect: window.frame).size
    }

    private func updateWindowForSelectedTab(animated: Bool) {
        guard let tab = SettingsTab(rawValue: selectedTabViewItemIndex),
              let window = view.window else {
            return
        }

        window.title = SettingsWindowController.windowTitle(for: tab)
        if tab == .calendarSets {
            window.styleMask.insert(.resizable)
            window.contentMinSize = tab.preferredContentSize
        } else {
            window.styleMask.remove(.resizable)
            window.contentMinSize = .zero
        }

        let targetFrame = resolvedFrame(for: tab, in: window)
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

    /// Keeps the window's top edge in place, then moves it inside the screen's visible frame.
    private func resolvedFrame(for tab: SettingsTab, in window: NSWindow) -> NSRect {
        let visibleFrame = (window.screen ?? NSScreen.main)?.visibleFrame
        var contentSize = naturalContentSize(for: tab)
        if let visibleFrame {
            contentSize.height = min(contentSize.height, visibleFrame.height - Self.screenVerticalMargin)
        }

        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: contentSize))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        if let visibleFrame {
            frame.origin.x = max(visibleFrame.minX, min(frame.minX, visibleFrame.maxX - frame.width))
            frame.origin.y = max(visibleFrame.minY, min(frame.minY, visibleFrame.maxY - frame.height))
        }
        return frame
    }

    private func naturalContentSize(for tab: SettingsTab) -> NSSize {
        let width = tab.preferredContentSize.width
        switch tab {
        case .calendarSets:
            return calendarSetsContentSize
        case .general:
            let view = GeneralSettingsView(store: store, updateController: updateController)
            return NSSize(width: width, height: Self.naturalHeight(of: view) ?? tab.preferredContentSize.height)
        case .menuBar:
            let view = MenuBarSettingsView(store: store)
            return NSSize(width: width, height: Self.naturalHeight(of: view) ?? tab.preferredContentSize.height)
        }
    }

    /// Height at which a settings form shows all its rows without scrolling.
    private static func naturalHeight<V: View>(of view: V) -> CGFloat? {
        let probe = NSHostingView(rootView: view.fixedSize(horizontal: false, vertical: true))
        let height = ceil(probe.fittingSize.height)
        return height > 80 ? height : nil
    }
}
