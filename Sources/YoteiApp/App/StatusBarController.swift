import AppKit
import Observation
import SwiftUI
import YoteiCore

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate, NSMenuDelegate {
    private let store: YoteiStore
    private let updateController: UpdateController
    private let isMockMode: Bool
    private let onOpenSettings: (SettingsTab) -> Void
    private let onQuit: () -> Void

    private let statusItem: NSStatusItem
    private let popover: NSPopover

    private var isObserving = false
    private var cachedIconDay: Int?
    private var cachedIconBadge: YoteiMenuBarIcon.Badge?
    private var cachedIconImage: NSImage?
    private var keyMonitor: Any?
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?

    init(
        store: YoteiStore,
        updateController: UpdateController,
        isMockMode: Bool,
        onOpenSettings: @escaping (SettingsTab) -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.store = store
        self.updateController = updateController
        self.isMockMode = isMockMode
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit

        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()

        super.init()

        configurePopover()
        configureStatusButton()
        startObserving()
    }

    func stop() {
        isObserving = false
        removePopoverMonitors()
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    // MARK: - Setup

    private func configurePopover() {
        let initialHeight = PopoverLayout.height(forScreen: statusItem.button?.window?.screen ?? NSScreen.main)
        popover.contentSize = NSSize(width: PopoverLayout.width, height: initialHeight)
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        let rootView = PopoverRootView(
            store: store,
            updateController: updateController,
            isMockMode: isMockMode,
            onOpenSettings: { [weak self] tab in
                self?.closePopover()
                self?.onOpenSettings(tab)
            }
        )
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sizingOptions = []
        popover.contentViewController = hostingController
    }

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imageScaling = .scaleNone
        button.imagePosition = .imageOnly
    }

    // MARK: - Observation & Status Item Rendering

    private func startObserving() {
        guard !isObserving else { return }
        isObserving = true
        observeAndUpdateStatusItem()
    }

    private func observeAndUpdateStatusItem() {
        guard isObserving else { return }

        withObservationTracking {
            let ticker = store.menuBarTicker
            let now = store.now
            let colorStyle = store.setStore.preferences.calendarColorStyle
            let tickerStyle = store.setStore.preferences.menuBarTickerStyle
            let availableUpdate = updateController.availableUpdate
            let authorizationStatus = store.authorizationStatus
            _ = tickerStyle
            updateStatusButton(
                ticker: ticker,
                now: now,
                colorStyle: colorStyle,
                availableUpdate: availableUpdate,
                hasLostCalendarAccess: authorizationStatus == .denied || authorizationStatus == .restricted
            )
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeAndUpdateStatusItem()
            }
        }
    }

    private func updateStatusButton(
        ticker: MenuBarTickerState,
        now: Date,
        colorStyle: CalendarColorStyle,
        availableUpdate: AvailableUpdate?,
        hasLostCalendarAccess: Bool
    ) {
        guard let button = statusItem.button else { return }

        let dayNumber = store.calendar.component(.day, from: now)
        let badge: YoteiMenuBarIcon.Badge? = availableUpdate != nil ? .updateAvailable : nil
        let updateTooltipSuffix: String = if let availableUpdate {
            availableUpdate.isDownloadedReadyToInstall
                ? " · Update v\(availableUpdate.version) ready to install"
                : " · Update v\(availableUpdate.version) available"
        } else {
            ""
        }

        if hasLostCalendarAccess {
            showDateIcon(dateBadgeImage(forDay: dayNumber, badge: .calendarAccessNeeded), on: button)
            describe(button, as: "Yotei — Calendar access needed (click to allow)" + updateTooltipSuffix)
            return
        }

        switch ticker {
        case .dateOnly, .hiddenForPrivacy, .noUpcomingEvent:
            showDateIcon(dateBadgeImage(forDay: dayNumber, badge: badge), on: button)
            let baseTip = ticker == .hiddenForPrivacy ? "Yotei (Privacy Mode)" : "Yotei"
            describe(button, as: baseTip + updateTooltipSuffix)

        case .event(let payload):
            if payload.isPrivacyCountdownOnly {
                describe(button, as: "Yotei — \(payload.formattedLabel)" + updateTooltipSuffix)
            } else {
                describe(button, as: "Yotei — \(payload.event.title) (\(payload.countdownText))" + updateTooltipSuffix)
            }

            let usesNativeInlineText = !payload.isPrivacyCountdownOnly
                && (payload.tickerStyle == .fullInline || payload.tickerStyle == .compactInline)

            if usesNativeInlineText {
                let inlineText = payload.tickerStyle == .compactInline
                    ? payload.compactLabel
                    : payload.formattedLabel
                let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font
                ]
                button.image = dateBadgeImage(forDay: dayNumber, badge: badge)
                button.imagePosition = .imageLeading
                button.attributedTitle = NSAttributedString(
                    string: " \(inlineText)",
                    attributes: attributes
                )
            } else {
                button.image = YoteiMenuBarIcon.compositeStatusImage(
                    day: dayNumber,
                    payload: payload,
                    colorStyle: colorStyle,
                    badge: badge,
                    isDevBuild: YoteiBuildEnvironment.isDevBuild
                )
                button.imagePosition = .imageOnly
                button.title = ""
                button.attributedTitle = NSAttributedString(string: "")
            }
        }
    }

    private func showDateIcon(_ image: NSImage, on button: NSStatusBarButton) {
        button.image = image
        button.imagePosition = .imageOnly
        button.title = ""
        button.attributedTitle = NSAttributedString(string: "")
    }

    private func describe(_ button: NSStatusBarButton, as text: String) {
        let fullText = YoteiBuildEnvironment.isDevBuild ? "[DEV] \(text)" : text
        button.toolTip = fullText
        button.setAccessibilityLabel(fullText)
    }

    /// Returns the cached calendar icon for the given day of the month and badge.
    private func dateBadgeImage(forDay day: Int, badge: YoteiMenuBarIcon.Badge?) -> NSImage {
        if cachedIconDay == day, cachedIconBadge == badge, let cached = cachedIconImage {
            return cached
        }
        let image = YoteiMenuBarIcon.dateBadgeImage(
            forDay: day,
            badge: badge,
            isDevBuild: YoteiBuildEnvironment.isDevBuild
        )
        cachedIconDay = day
        cachedIconBadge = badge
        cachedIconImage = image
        return image
    }

    // MARK: - Click Handling

    @objc private func handleStatusItemClick(_ sender: Any?) {
        guard let event = NSApp.currentEvent else {
            togglePopover()
            return
        }

        let isContextClick = event.type == .rightMouseUp
            || (event.type == .leftMouseUp && event.modifierFlags.contains(.control))

        if isContextClick {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            openPopover()
        }
    }

    private func openPopover() {
        guard let button = statusItem.button else { return }
        let targetHeight = PopoverLayout.height(forScreen: button.window?.screen ?? NSScreen.main)
        popover.contentSize = NSSize(width: PopoverLayout.width, height: targetHeight)
        store.selectedEvent = nil
        store.handlePopoverOpened()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        installPopoverMonitors()
        highlightStatusButtonWhilePopoverIsOpen()
    }

    /// The button clears its own highlight when the click that opened the popover ends, so the
    /// highlight is applied on the next main actor turn.
    private func highlightStatusButtonWhilePopoverIsOpen() {
        Task { @MainActor [weak self] in
            guard let self, self.popover.isShown else { return }
            self.statusItem.button?.highlight(true)
        }
    }

    private func closePopover() {
        removePopoverMonitors()
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    // MARK: - NSPopoverDelegate

    func popoverWillClose(_ notification: Notification) {
        statusItem.button?.highlight(false)
    }

    func popoverDidClose(_ notification: Notification) {
        removePopoverMonitors()
        store.selectedEvent = nil
    }

    // MARK: - Right-Click Context Menu

    private func showContextMenu() {
        closePopover()

        let menu = buildContextMenu()
        menu.delegate = self
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        if statusItem.menu === menu {
            statusItem.menu = nil
        }
    }

    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        // Calendar Sets list
        for (index, set) in store.setStore.sets.enumerated() {
            let keyEquivalent = index < 9 ? "\(index + 1)" : ""
            let item = NSMenuItem(
                title: set.name,
                action: #selector(selectCalendarSetFromMenu(_:)),
                keyEquivalent: keyEquivalent
            )
            if !keyEquivalent.isEmpty {
                item.keyEquivalentModifierMask = [.command]
            }
            item.target = self
            item.representedObject = set.id
            item.state = (set.id == store.setStore.activeSetID) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        // Hide Event Text (Privacy)
        let privacyItem = NSMenuItem(
            title: "Hide Event Text (Privacy)",
            action: #selector(toggleManualPrivacy(_:)),
            keyEquivalent: ""
        )
        privacyItem.target = self
        privacyItem.state = store.screenSharingMonitor.manualPrivacyMode ? .on : .off
        menu.addItem(privacyItem)

        // Countdown Only (Hide Title)
        let countdownOnlyItem = NSMenuItem(
            title: "Countdown Only (Hide Title)",
            action: #selector(toggleCountdownOnly(_:)),
            keyEquivalent: ""
        )
        countdownOnlyItem.target = self
        countdownOnlyItem.state = store.setStore.preferences.privacyCountdownOnly ? .on : .off
        menu.addItem(countdownOnlyItem)

        menu.addItem(.separator())

        // Refresh Calendars
        let refreshItem = NSMenuItem(
            title: "Refresh Calendars",
            action: #selector(refreshCalendarsFromMenu(_:)),
            keyEquivalent: "r"
        )
        refreshItem.keyEquivalentModifierMask = [.command]
        refreshItem.target = self
        menu.addItem(refreshItem)

        // Check for Updates… / Install Update…
        let updateTitle: String
        if let available = updateController.availableUpdate {
            updateTitle = available.isDownloadedReadyToInstall
                ? "Install Update (v\(available.version))…"
                : "Update Available (v\(available.version))…"
        } else {
            updateTitle = "Check for Updates…"
        }
        let checkForUpdatesItem = NSMenuItem(
            title: updateTitle,
            action: #selector(checkForUpdatesFromMenu(_:)),
            keyEquivalent: ""
        )
        checkForUpdatesItem.target = self
        checkForUpdatesItem.isEnabled = updateController.hasAvailableUpdate || updateController.canCheckForUpdates
        if updateController.hasAvailableUpdate {
            let symbolConfig = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
                .applying(.init(paletteColors: [.controlAccentColor]))
            checkForUpdatesItem.image = NSImage(
                systemSymbolName: "arrow.down.circle.fill",
                accessibilityDescription: "Update available"
            )?.withSymbolConfiguration(symbolConfig)
        }
        menu.addItem(checkForUpdatesItem)

        // Settings…
        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettingsFromMenu(_:)),
            keyEquivalent: ","
        )
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        menu.addItem(settingsItem)

        // Quit Yotei
        let quitItem = NSMenuItem(
            title: "Quit Yotei",
            action: #selector(quitFromMenu(_:)),
            keyEquivalent: "q"
        )
        quitItem.keyEquivalentModifierMask = [.command]
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    @objc private func selectCalendarSetFromMenu(_ sender: NSMenuItem) {
        guard let setID = sender.representedObject as? UUID else { return }
        store.setStore.selectSet(id: setID)
    }

    @objc private func toggleManualPrivacy(_ sender: NSMenuItem) {
        store.screenSharingMonitor.manualPrivacyMode.toggle()
    }

    @objc private func toggleCountdownOnly(_ sender: NSMenuItem) {
        store.setStore.updatePreferences { $0.privacyCountdownOnly.toggle() }
    }

    @objc private func refreshCalendarsFromMenu(_ sender: NSMenuItem) {
        Task {
            await store.refresh(pullRemoteSources: true)
        }
    }

    @objc private func checkForUpdatesFromMenu(_ sender: NSMenuItem) {
        closePopover()
        updateController.installOrCheckForUpdates()
    }

    @objc private func openSettingsFromMenu(_ sender: NSMenuItem) {
        onOpenSettings(.calendarSets)
    }

    @objc private func quitFromMenu(_ sender: NSMenuItem) {
        onQuit()
    }

    // MARK: - Popover Monitors (Keyboard & Outside-Click Dismissal)

    private func installPopoverMonitors() {
        removePopoverMonitors()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handlePopoverKeyDown(event) ? nil : event
        }

        // Closes popover when clicking anywhere in another app, Desktop, or Dock.
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.closePopover()
            }
        }

        // Closes popover when clicking another Yotei window (e.g. Settings), while
        // ignoring clicks inside the popover, its popup menus, or the status bar button.
        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self, self.popover.isShown else { return event }
            let popoverWindow = self.popover.contentViewController?.view.window
            let statusWindow = self.statusItem.button?.window
            if let eventWindow = event.window,
               eventWindow !== popoverWindow,
               eventWindow !== statusWindow,
               eventWindow.level.rawValue < NSWindow.Level.popUpMenu.rawValue {
                self.closePopover()
            }
            return event
        }

        // Closes popover when switching away via Cmd+Tab or system focus changes.
        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.closePopover()
            }
        }
    }

    private func removePopoverMonitors() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
        if let monitor = localClickMonitor {
            NSEvent.removeMonitor(monitor)
            localClickMonitor = nil
        }
        if let observer = resignActiveObserver {
            NotificationCenter.default.removeObserver(observer)
            resignActiveObserver = nil
        }
    }

    /// Returns `true` if the key event was handled and should be consumed.
    private func handlePopoverKeyDown(_ event: NSEvent) -> Bool {
        guard popover.isShown,
              let popoverWindow = popover.contentViewController?.view.window else {
            return false
        }

        // Only intercept keys directed at the popover window (never steal keys from Settings).
        if let eventWindow = event.window, eventWindow !== popoverWindow {
            return false
        }

        // Never intercept while a text field / text view is actively editing.
        if popoverWindow.firstResponder is NSTextView {
            return false
        }

        guard let command = PopoverKeyCommand.resolve(
            keyCode: event.keyCode,
            charactersIgnoringModifiers: event.charactersIgnoringModifiers,
            modifierFlags: event.modifierFlags,
            hasSelectedEvent: store.selectedEvent != nil
        ) else {
            return false
        }

        switch command {
        case .dismissDetailOrClosePopover:
            if store.selectedEvent != nil {
                store.selectedEvent = nil
            } else {
                closePopover()
            }
            return true

        case .previousMonth:
            store.selectedEvent = nil
            store.navigateMonth(by: -1)
            return true

        case .nextMonth:
            store.selectedEvent = nil
            store.navigateMonth(by: 1)
            return true

        case .selectSet(let digit):
            store.setStore.selectSet(shortcutNumber: digit)
            return true

        case .quickJoin:
            if let viewedLink = store.selectedEvent?.meetingLink {
                YoteiActions.openMeetingLink(viewedLink)
            } else if let eventToJoin = YoteiActions.quickJoinEvent(in: store),
               let meetingLink = eventToJoin.meetingLink {
                YoteiActions.openMeetingLink(meetingLink)
            }
            return true

        case .openSettings:
            closePopover()
            onOpenSettings(.calendarSets)
            return true

        case .refresh:
            Task {
                await store.refresh(pullRemoteSources: true)
            }
            return true

        case .moveSelectedDate(let days):
            store.moveSelectedDate(byDays: days)
            return true

        case .openPrimaryEvent:
            if let primary = YoteiActions.primaryEventOnSelectedDay(in: store) {
                store.selectedEvent = primary
                return true
            }
            return false

        case .jumpToToday:
            store.selectedEvent = nil
            store.jumpToToday()
            return true
        }
    }
}
