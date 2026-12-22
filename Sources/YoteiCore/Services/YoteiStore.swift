import AppKit
import Foundation
import Observation

/// Main application view model connecting calendar data, Calendar Sets, privacy monitoring,
/// month grid generation, and menu bar ticker computation.
@MainActor
@Observable
public final class YoteiStore {
    private struct FetchWindow: Sendable, Equatable {
        let start: Date
        let end: Date

        func contains(start requiredStart: Date, end requiredEnd: Date) -> Bool {
            start <= requiredStart && end >= requiredEnd
        }
    }

    public let calendarProvider: any CalendarProvider
    public let setStore: CalendarSetStore
    public let screenSharingMonitor: ScreenSharingMonitor
    /// Calendar used for all day and month boundaries. Follows the system calendar and time zone
    /// unless a fixed calendar was passed to `init`.
    public private(set) var calendar: Calendar

    public var displayedMonth: Date
    public var selectedDate: Date
    /// Date highlighted in the month grid as the user scrolls through the schedule list,
    /// kept separate from `selectedDate` so scrolling never re-anchors the schedule list.
    public var scrollHighlightedDate: Date? = nil
    /// Incremented on explicit date navigation so the schedule list scrolls back to top even when
    /// re-selecting the already-anchored date (e.g. clicking Today after scrolling down).
    public private(set) var scrollToTopToken: Int = 0
    public private(set) var accounts: [CalendarAccount] = []
    public private(set) var calendars: [YoteiCalendar] = []
    public private(set) var events: [CalendarEvent] = [] {
        didSet { eventsRevision &+= 1 }
    }
    public var selectedEvent: CalendarEvent?
    public private(set) var isLoading: Bool = false
    public private(set) var authorizationStatus: CalendarAuthorizationStatus
    public private(set) var now: Date

    private static let maxMergedWindowGapSeconds: TimeInterval = 60 * 86_400
    private static let remoteSourceSyncThrottleSeconds: TimeInterval = 30
    private static let periodicRefreshIntervalSeconds: TimeInterval = 900

    private let clockTickSeconds: TimeInterval
    private let changeDebounceNanoseconds: UInt64
    private let usesLiveClock: Bool
    private let usesLiveCalendar: Bool
    private var lastKnownToday: Date
    private var lastRefreshDate: Date?
    private var lastRemoteSourceSyncDate: Date?
    private var clockTask: Task<Void, Never>?
    private var changesTask: Task<Void, Never>?
    private var debounceRefreshTask: Task<Void, Never>?
    private var pendingRefreshTask: Task<Void, Never>?
    private var lifecycleTasks: [Task<Void, Never>] = []
    private var fetchedWindows: [FetchWindow] = []
    private var refreshGeneration: UInt64 = 0

    private struct DayIndexCache {
        let eventsRevision: UInt64
        let calendarSet: CalendarSet
        let index: EventDayIndex
    }

    /// Identifies the current `events` value, so the cache check does not compare whole event arrays.
    @ObservationIgnored private var eventsRevision: UInt64 = 0
    @ObservationIgnored private var dayIndexCache: DayIndexCache?

    public init(
        calendarProvider: any CalendarProvider,
        setStore: CalendarSetStore = CalendarSetStore(),
        screenSharingMonitor: ScreenSharingMonitor = ScreenSharingMonitor(),
        calendar fixedCalendar: Calendar? = nil,
        initialDate: Date? = nil,
        clockTickSeconds: TimeInterval = 30.0,
        changeDebounceMilliseconds: UInt64 = 250
    ) {
        self.calendarProvider = calendarProvider
        self.setStore = setStore
        self.screenSharingMonitor = screenSharingMonitor
        let calendar = fixedCalendar ?? .current
        self.calendar = calendar
        self.usesLiveCalendar = (fixedCalendar == nil)
        self.clockTickSeconds = max(1.0, clockTickSeconds)
        self.changeDebounceNanoseconds = changeDebounceMilliseconds * 1_000_000

        let anchor = initialDate ?? Date()
        let anchorDay = calendar.startOfDay(for: anchor)
        self.usesLiveClock = (initialDate == nil)
        self.now = anchor
        self.lastKnownToday = anchorDay
        self.selectedDate = anchorDay
        self.displayedMonth = Self.startOfMonth(for: anchor, calendar: calendar)
        self.authorizationStatus = calendarProvider.authorizationStatus
    }

    // MARK: - Computed State

    public var activeSet: CalendarSet {
        setStore.activeSet
    }

    /// Returns `true` when events from `calendarID` are hidden from the menu bar upcoming ticker
    /// for the given Calendar Set (while remaining visible inside the popover).
    public func isExcludedFromMenuBar(calendarID: String, in set: CalendarSet) -> Bool {
        set.menuBarExcludedCalendarIDs.contains(calendarID)
    }

    /// Toggles whether a specific calendar is excluded from the menu bar upcoming-event ticker in `setID`.
    public func setExcludedFromMenuBar(_ excluded: Bool, forCalendarID calendarID: String, inSetID setID: UUID) {
        setStore.setMenuBarExcluded(excluded, calendarID: calendarID, inSetID: setID)
    }

    /// Single source of truth for whether the menu bar upcoming event is currently hidden for privacy.
    public var isMenuBarHiddenForPrivacy: Bool {
        screenSharingMonitor.manualPrivacyMode
            || (screenSharingMonitor.isSystemScreenSharing && setStore.preferences.hideEventWhenScreenSharing)
    }

    /// Events of the active Calendar Set indexed by day. Reused until `events`, `activeSet`, or
    /// `calendar` changes, so scroll-driven highlight updates do not scan every event again.
    internal var dayIndex: EventDayIndex {
        // Reading all three here also registers them with Observation on a cache hit.
        let (events, calendarSet, calendar) = (events, activeSet, calendar)
        if let cache = dayIndexCache,
           cache.eventsRevision == eventsRevision,
           cache.calendarSet == calendarSet,
           cache.index.calendar == calendar {
            return cache.index
        }
        let index = EventDayIndex(events: events, calendarSet: calendarSet, calendar: calendar)
        dayIndexCache = DayIndexCache(eventsRevision: eventsRevision, calendarSet: calendarSet, index: index)
        return index
    }

    public var monthGrid: MonthGrid {
        MonthGridBuilder.build(
            monthDate: displayedMonth,
            selectedDate: scrollHighlightedDate ?? selectedDate,
            today: now,
            firstWeekday: setStore.preferences.firstWeekday,
            dayIndex: dayIndex
        )
    }

    public var scheduleSections: [DayScheduleSection] {
        ScheduleEngine.buildSections(
            selectedDate: selectedDate,
            now: now,
            horizonDays: 14,
            dayIndex: dayIndex
        )
    }

    public var menuBarTicker: MenuBarTickerState {
        ScheduleEngine.selectMenuBarNextEvent(
            events: events,
            sets: setStore.sets,
            activeSetID: setStore.activeSetID,
            preferences: setStore.preferences,
            now: now,
            isScreenSharing: false,
            manualPrivacyHide: isMenuBarHiddenForPrivacy,
            calendar: calendar
        )
    }

    /// Returns `true` when the active Calendar Set includes calendars from 2 or more distinct accounts.
    public var shouldShowAccountIcons: Bool {
        let activeIDs = activeSet.resolvedCalendarIDs(from: calendars)
        let distinctAccountIDs = Set(
            calendars
                .filter { activeIDs.contains($0.id) }
                .map(\.accountID)
        )
        return distinctAccountIDs.count > 1
    }

    /// Returns `true` when calendar names should be displayed on event rows
    /// (enabled in preferences and the active Calendar Set spans 2+ calendars).
    public var shouldShowCalendarNames: Bool {
        setStore.preferences.calendarNameDisplay != .never
            && activeSet.resolvedCalendarIDs(from: calendars).count > 1
    }

    /// Resolves the SF Symbol name for a given account, returning `nil` if explicitly hidden.
    public func accountSymbolName(forAccountID accountID: String, accountTitle: String) -> String? {
        let accountType = accounts.first(where: { $0.id == accountID })?.type
        return AccountIconCatalog.resolvedSymbol(
            accountID: accountID,
            accountTitle: accountTitle,
            accountType: accountType,
            overrides: setStore.preferences.accountIcons
        )
    }

    /// Resolves the SF Symbol name for an event's source account, returning `nil` if explicitly hidden.
    public func accountSymbolName(for event: CalendarEvent) -> String? {
        if let cal = calendars.first(where: { $0.id == event.calendarID }) {
            return accountSymbolName(forAccountID: cal.accountID, accountTitle: cal.accountTitle)
        }
        if let account = accounts.first(where: { $0.title == event.accountTitle }) {
            return accountSymbolName(forAccountID: account.id, accountTitle: account.title)
        }
        return AccountIconCatalog.defaultSymbol(accountTitle: event.accountTitle, accountType: nil)
    }

    /// Updates the SF Symbol override for an account:
    /// - `nil`: removes override (reverts to Auto default)
    /// - `""`: explicitly hides icon ("None")
    /// - non-empty string: pins that SF Symbol
    public func setAccountIcon(_ symbolName: String?, forAccountID accountID: String) {
        setStore.updatePreferences { prefs in
            if let symbolName {
                prefs.accountIcons[accountID] = symbolName
            } else {
                prefs.accountIcons.removeValue(forKey: accountID)
            }
        }
    }

    /// Returns the per-calendar SF Symbol override:
    /// - `nil`: inherit account icon
    /// - `""`: force colored dot only
    /// - non-empty string: explicit SF Symbol name
    public func calendarIconOverride(forCalendarID calendarID: String) -> String? {
        setStore.preferences.calendarIcons[calendarID]
    }

    /// Updates the SF Symbol override for a single calendar:
    /// - `nil`: removes override (inherits account icon)
    /// - `""`: explicitly forces colored dot only
    /// - non-empty string: pins that SF Symbol
    public func setCalendarIcon(_ symbolName: String?, forCalendarID calendarID: String) {
        setStore.updatePreferences { prefs in
            if let symbolName {
                prefs.calendarIcons[calendarID] = symbolName
            } else {
                prefs.calendarIcons.removeValue(forKey: calendarID)
            }
        }
    }

    /// Resolves the final SF Symbol for an event, prioritizing per-calendar overrides
    /// over account-level icons:
    /// - Calendar override `""` -> `nil` (explicit colored dot)
    /// - Calendar override non-empty -> that SF Symbol (works even in single-account sets)
    /// - No calendar override -> account icon when `shouldShowAccountIcons` is true, else `nil`
    public func eventSymbolName(for event: CalendarEvent) -> String? {
        if let override = setStore.preferences.calendarIcons[event.calendarID] {
            return override.isEmpty ? nil : override
        }
        guard shouldShowAccountIcons else {
            return nil
        }
        return accountSymbolName(for: event)
    }

    // MARK: - Lifecycle

    /// Starts live clock updates, EventKit change observation, system day/wake/clock/time zone observation,
    /// screen sharing monitoring, and performs an initial refresh.
    public func start() {
        stop()
        screenSharingMonitor.start()

        let tickNanos = UInt64(clockTickSeconds * 1_000_000_000)
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: tickNanos)
                guard !Task.isCancelled, let self else { break }
                if self.usesLiveClock {
                    self.handleClockOrDayUpdate(currentDate: Date(), forceRefresh: false)
                }
            }
        }

        let stream = calendarProvider.changesStream
        let debounceNanos = changeDebounceNanoseconds
        changesTask = Task { [weak self] in
            for await _ in stream {
                guard !Task.isCancelled, let self else { break }
                self.debounceRefreshTask?.cancel()
                self.debounceRefreshTask = Task { [weak self] in
                    if debounceNanos > 0 {
                        try? await Task.sleep(nanoseconds: debounceNanos)
                    }
                    guard !Task.isCancelled, let self else { return }
                    await self.refresh(pullRemoteSources: false)
                }
            }
        }

        let dayChangedTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged) {
                guard !Task.isCancelled, let self else { break }
                if self.usesLiveClock {
                    self.handleClockOrDayUpdate(currentDate: Date(), forceRefresh: true)
                }
            }
        }

        let clockChangedTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .NSSystemClockDidChange) {
                guard !Task.isCancelled, let self else { break }
                if self.usesLiveClock {
                    self.handleClockOrDayUpdate(currentDate: Date(), forceRefresh: true)
                }
            }
        }

        let wakeTask = Task { [weak self] in
            for await _ in NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.didWakeNotification) {
                guard !Task.isCancelled, let self else { break }
                if self.usesLiveClock {
                    self.handleClockOrDayUpdate(currentDate: Date(), forceRefresh: true)
                }
            }
        }

        let timeZoneChangedTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .NSSystemTimeZoneDidChange) {
                guard !Task.isCancelled, let self else { break }
                if self.usesLiveCalendar {
                    self.handleTimeZoneChange(currentDate: self.usesLiveClock ? Date() : self.now)
                }
            }
        }

        lifecycleTasks = [dayChangedTask, clockChangedTask, wakeTask, timeZoneChangedTask]

        scheduleRefresh(pullRemoteSources: true)
    }

    /// Stops all background observation and timer tasks.
    public func stop() {
        clockTask?.cancel()
        clockTask = nil
        changesTask?.cancel()
        changesTask = nil
        debounceRefreshTask?.cancel()
        debounceRefreshTask = nil
        pendingRefreshTask?.cancel()
        pendingRefreshTask = nil
        for task in lifecycleTasks {
            task.cancel()
        }
        lifecycleTasks.removeAll()
        screenSharingMonitor.stop()
    }

    // MARK: - Calendar Access & Data Loading

    @discardableResult
    public func requestCalendarAccess() async -> Bool {
        let granted = await calendarProvider.requestAccess()
        authorizationStatus = calendarProvider.authorizationStatus
        if granted {
            await refresh()
        }
        return granted
    }

    public func refresh(pullRemoteSources: Bool = false) async {
        refreshGeneration &+= 1
        let generation = refreshGeneration

        authorizationStatus = calendarProvider.authorizationStatus
        guard authorizationStatus == .authorized else {
            if generation == refreshGeneration {
                accounts = []
                calendars = []
                events = []
                fetchedWindows = []
                isLoading = false
            }
            return
        }

        isLoading = true
        defer {
            if generation == refreshGeneration {
                isLoading = false
            }
        }

        let refreshReferenceDate = usesLiveClock ? Date() : now
        if pullRemoteSources {
            lastRemoteSourceSyncDate = refreshReferenceDate
        }
        await calendarProvider.prepareForRefresh(pullRemoteSources: pullRemoteSources)

        let windows = computeFetchWindows()

        async let fetchedAccounts = calendarProvider.fetchAccounts()
        async let fetchedCalendars = calendarProvider.fetchCalendars()
        async let fetchedEvents = Self.fetchEvents(in: windows, from: calendarProvider)

        let (newAccounts, newCalendars, newEvents) = await (fetchedAccounts, fetchedCalendars, fetchedEvents)

        // Discard stale overlapping refresh results so newer refreshes always win.
        guard generation == refreshGeneration else {
            return
        }

        accounts = newAccounts
        calendars = newCalendars
        events = newEvents
        fetchedWindows = windows
        lastRefreshDate = refreshReferenceDate

        if calendarProvider is MockCalendarProvider {
            setStore.seedMockDefaultsIfNeeded(calendars: newCalendars)
        }
        setStore.reconcileCalendars(with: newCalendars)

        // Keep selectedEvent synced if it still exists in the refreshed event list.
        if let currentSelected = selectedEvent {
            selectedEvent = newEvents.first(where: { $0.id == currentSelected.id })
        }

        // Navigation during the awaits above may have moved outside the windows just committed.
        ensureFetchedForSelection()
    }

    // MARK: - Navigation Actions

    public func selectDate(_ date: Date) {
        let day = calendar.startOfDay(for: date)
        selectedDate = day
        scrollHighlightedDate = nil
        scrollToTopToken &+= 1
        displayedMonth = Self.startOfMonth(for: day, calendar: calendar)
        ensureFetchedForSelection()
    }

    /// Updates the scroll-synced month grid highlight without mutating `selectedDate` or re-anchoring sections.
    public func updateScrollHighlightedDate(_ date: Date?) {
        guard let date else {
            if scrollHighlightedDate != nil {
                scrollHighlightedDate = nil
            }
            return
        }
        let normalized = calendar.startOfDay(for: date)
        if let current = scrollHighlightedDate, calendar.isDate(current, inSameDayAs: normalized) {
            return
        }
        if calendar.isDate(selectedDate, inSameDayAs: normalized) {
            if scrollHighlightedDate != nil {
                scrollHighlightedDate = nil
            }
            return
        }
        scrollHighlightedDate = normalized
    }

    public func moveSelectedDate(byDays delta: Int) {
        guard let next = calendar.date(byAdding: .day, value: delta, to: selectedDate) else {
            return
        }
        selectDate(next)
    }

    public func navigateMonth(by months: Int) {
        guard let nextMonth = calendar.date(byAdding: .month, value: months, to: displayedMonth) else {
            return
        }
        scrollHighlightedDate = nil
        displayedMonth = Self.startOfMonth(for: nextMonth, calendar: calendar)
        ensureFetchedForDisplayedMonth()
    }

    public func jumpToToday() {
        if usesLiveClock {
            let current = Date()
            now = current
            lastKnownToday = calendar.startOfDay(for: current)
        }
        selectDate(now)
    }

    /// Returns to today, re-syncs `now`, and refreshes events when opening the popover so external deletions/edits
    /// always clear promptly even if macOS coalesced an `.EKEventStoreChanged` notification.
    /// Remote account syncing (`refreshSourcesIfNecessary`) is throttled to avoid redundant traffic.
    public func handlePopoverOpened(currentDate: Date? = nil) {
        let reference = currentDate ?? (usesLiveClock ? Date() : now)
        if usesLiveClock || currentDate != nil {
            now = reference
        }
        let today = calendar.startOfDay(for: reference)
        lastKnownToday = today
        selectedDate = today
        displayedMonth = Self.startOfMonth(for: today, calendar: calendar)
        scrollHighlightedDate = nil
        scrollToTopToken &+= 1

        let shouldPullRemote: Bool
        if let lastSync = lastRemoteSourceSyncDate {
            shouldPullRemote = reference.timeIntervalSince(lastSync) >= Self.remoteSourceSyncThrottleSeconds
        } else {
            shouldPullRemote = true
        }
        scheduleRefresh(pullRemoteSources: shouldPullRemote)
    }

    /// Processes a clock tick, day rollover, or system wake/clock-change event.
    public func handleClockOrDayUpdate(currentDate: Date = Date(), forceRefresh: Bool = false) {
        now = currentDate
        let newToday = calendar.startOfDay(for: currentDate)

        if newToday != lastKnownToday {
            if selectedDate == lastKnownToday {
                selectedDate = newToday
                scrollHighlightedDate = nil
                displayedMonth = Self.startOfMonth(for: newToday, calendar: calendar)
            }
            lastKnownToday = newToday
            scheduleRefresh(pullRemoteSources: true)
            return
        }

        if forceRefresh {
            scheduleRefresh(pullRemoteSources: true)
            return
        }

        let isPeriodicRefreshDue: Bool
        if let lastRefreshDate {
            isPeriodicRefreshDue = currentDate.timeIntervalSince(lastRefreshDate) >= Self.periodicRefreshIntervalSeconds
        } else {
            isPeriodicRefreshDue = false
        }

        if isPeriodicRefreshDue {
            scheduleRefresh(pullRemoteSources: true)
        } else if isLiveWindowStale(for: currentDate) {
            scheduleRefresh(pullRemoteSources: false)
        }
    }

    /// Switches to `newCalendar` after a system time zone change and refreshes events.
    ///
    /// A selection or month that was tracking today moves to today in the new time zone. Any other
    /// date keeps its year, month, and day, so Mar 14 stays Mar 14 instead of shifting with the offset.
    public func handleTimeZoneChange(newCalendar: Calendar = .current, currentDate: Date = Date()) {
        let oldCalendar = calendar
        let newToday = newCalendar.startOfDay(for: currentDate)

        func sameDay(_ date: Date) -> Date {
            var rebased = oldCalendar
            rebased.timeZone = newCalendar.timeZone
            let components = oldCalendar.dateComponents([.era, .year, .month, .day], from: date)
            return newCalendar.startOfDay(for: rebased.date(from: components) ?? date)
        }

        let wasTrackingToday = selectedDate == lastKnownToday
        let wasShowingCurrentMonth = displayedMonth == Self.startOfMonth(for: lastKnownToday, calendar: oldCalendar)
        let monthAnchor = wasTrackingToday && wasShowingCurrentMonth ? newToday : sameDay(displayedMonth)

        selectedDate = wasTrackingToday ? newToday : sameDay(selectedDate)
        displayedMonth = Self.startOfMonth(for: monthAnchor, calendar: newCalendar)
        scrollHighlightedDate = scrollHighlightedDate.map(sameDay)
        calendar = newCalendar
        now = currentDate
        lastKnownToday = newToday
        scheduleRefresh(pullRemoteSources: false)
    }

    /// Allows deterministic clock overrides in tests or previews.
    public func setCurrentTime(_ date: Date) {
        now = date
        lastKnownToday = calendar.startOfDay(for: date)
    }

    /// Awaits any refresh scheduled by navigation or lifecycle updates (used by unit tests).
    internal func waitForScheduledRefresh() async {
        await pendingRefreshTask?.value
    }

    // MARK: - Helpers

    private func scheduleRefresh(pullRemoteSources: Bool = false) {
        pendingRefreshTask?.cancel()
        pendingRefreshTask = Task { [weak self] in
            guard !Task.isCancelled, let self else { return }
            await self.refresh(pullRemoteSources: pullRemoteSources)
        }
    }

    /// Windows to fetch for the displayed month, the menu bar ticker, and the selected day's agenda.
    /// Windows at most `maxMergedWindowGapSeconds` apart are merged; distant ones stay separate because
    /// EventKit truncates any single query spanning more than 4 years.
    private func computeFetchWindows() -> [FetchWindow] {
        let monthStart = Self.startOfMonth(for: displayedMonth, calendar: calendar)
        let required = [
            fetchWindow(around: monthStart, daysBefore: 10, daysAfter: 45),
            fetchWindow(around: calendar.startOfDay(for: now), daysBefore: 1, daysAfter: 15),
            fetchWindow(around: calendar.startOfDay(for: selectedDate), daysBefore: 1, daysAfter: 15)
        ].sorted { $0.start < $1.start }

        var merged: [FetchWindow] = []
        for window in required {
            if let last = merged.last,
               window.start.timeIntervalSince(last.end) <= Self.maxMergedWindowGapSeconds {
                merged[merged.count - 1] = FetchWindow(start: last.start, end: max(last.end, window.end))
            } else {
                merged.append(window)
            }
        }
        return merged
    }

    private func fetchWindow(around day: Date, daysBefore: Int, daysAfter: Int) -> FetchWindow {
        FetchWindow(
            start: calendar.date(byAdding: .day, value: -daysBefore, to: day) ?? day,
            end: calendar.date(byAdding: .day, value: daysAfter, to: day) ?? day
        )
    }

    private nonisolated static func fetchEvents(
        in windows: [FetchWindow],
        from provider: any CalendarProvider
    ) async -> [CalendarEvent] {
        await withTaskGroup(of: (Int, [CalendarEvent]).self) { group in
            for (index, window) in windows.enumerated() {
                group.addTask {
                    (index, await provider.fetchEvents(from: window.start, to: window.end))
                }
            }
            var results = [[CalendarEvent]](repeating: [], count: windows.count)
            for await (index, events) in group {
                results[index] = events
            }
            return deduplicateEvents(results.flatMap { $0 })
        }
    }

    private func ensureFetchedForDisplayedMonth() {
        if !isDisplayedMonthFetched || isLiveWindowStale(for: now) {
            scheduleRefresh(pullRemoteSources: false)
        }
    }

    private func ensureFetchedForSelection() {
        if !isSelectedAgendaFetched || !isDisplayedMonthFetched || isLiveWindowStale(for: now) {
            scheduleRefresh(pullRemoteSources: false)
        }
    }

    private var isDisplayedMonthFetched: Bool {
        let monthStart = Self.startOfMonth(for: displayedMonth, calendar: calendar)
        return isFetched(fetchWindow(around: monthStart, daysBefore: 7, daysAfter: 42))
    }

    private var isSelectedAgendaFetched: Bool {
        isFetched(fetchWindow(around: calendar.startOfDay(for: selectedDate), daysBefore: 1, daysAfter: 15))
    }

    private func isFetched(_ required: FetchWindow) -> Bool {
        fetchedWindows.contains { $0.contains(start: required.start, end: required.end) }
    }

    private func isLiveWindowStale(for date: Date) -> Bool {
        !isFetched(fetchWindow(around: calendar.startOfDay(for: date), daysBefore: 0, daysAfter: 2))
    }

    private nonisolated static func deduplicateEvents(_ events: [CalendarEvent]) -> [CalendarEvent] {
        var seen = Set<String>()
        var unique: [CalendarEvent] = []
        unique.reserveCapacity(events.count)
        for event in events {
            if seen.insert(event.id).inserted {
                unique.append(event)
            }
        }
        return unique
    }

    private static func startOfMonth(for date: Date, calendar: Calendar) -> Date {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return calendar.startOfDay(for: calendar.date(from: comps) ?? date)
    }
}
