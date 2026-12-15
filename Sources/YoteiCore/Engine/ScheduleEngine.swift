import Foundation

/// A single event item positioned within a day's schedule section.
public struct DayScheduleItem: Identifiable, Sendable, Hashable {
    public let id: String
    public let event: CalendarEvent
    public let timeState: EventTimeState
    /// Populated for multi-day all-day events (e.g. `"Dec 13–15"`).
    public let multiDayRangeLabel: String?

    public init(
        id: String,
        event: CalendarEvent,
        timeState: EventTimeState,
        multiDayRangeLabel: String? = nil
    ) {
        self.id = id
        self.event = event
        self.timeState = timeState
        self.multiDayRangeLabel = multiDayRangeLabel
    }
}

/// Schedule items grouped under a single calendar day.
public struct DayScheduleSection: Identifiable, Sendable, Hashable {
    public var id: Date { date }
    public let date: Date
    public let isSelectedDate: Bool
    public let isToday: Bool
    public let allDayItems: [DayScheduleItem]
    public let timedItems: [DayScheduleItem]

    public var isEmpty: Bool {
        allDayItems.isEmpty && timedItems.isEmpty
    }

    public init(
        date: Date,
        isSelectedDate: Bool,
        isToday: Bool,
        allDayItems: [DayScheduleItem],
        timedItems: [DayScheduleItem]
    ) {
        self.date = date
        self.isSelectedDate = isSelectedDate
        self.isToday = isToday
        self.allDayItems = allDayItems
        self.timedItems = timedItems
    }
}

/// Resolved next-event payload for the menu bar status item.
public struct MenuBarTickerEvent: Sendable, Hashable {
    public let event: CalendarEvent
    public let displayTitle: String
    public let countdownText: String
    public let shortCountdownText: String
    public let stackedSubtitle: String
    public let formattedLabel: String
    public let compactLabel: String
    public let timeState: EventTimeState
    /// `true` when the event is live or starts within 30 minutes (drives `autoCompact` expansion).
    public let isWithinProximityWindow: Bool
    /// `true` when the event is live or imminent (within 15 minutes; drives `dotBadge` pill).
    public let isImminentOrLive: Bool
    public let tickerStyle: MenuBarTickerStyle
    /// `true` when the menu bar is pinned to a different Calendar Set and this event is not visible in the active popover set.
    public let isHiddenFromActivePopoverSet: Bool
    public let isPrivacyCountdownOnly: Bool

    public init(
        event: CalendarEvent,
        displayTitle: String,
        countdownText: String,
        shortCountdownText: String? = nil,
        stackedSubtitle: String? = nil,
        formattedLabel: String,
        compactLabel: String? = nil,
        timeState: EventTimeState,
        isWithinProximityWindow: Bool = true,
        isImminentOrLive: Bool = false,
        tickerStyle: MenuBarTickerStyle = .stacked,
        isHiddenFromActivePopoverSet: Bool,
        isPrivacyCountdownOnly: Bool
    ) {
        self.event = event
        self.displayTitle = displayTitle
        self.countdownText = countdownText
        self.shortCountdownText = shortCountdownText ?? countdownText
        self.stackedSubtitle = stackedSubtitle ?? countdownText
        self.formattedLabel = formattedLabel
        self.compactLabel = compactLabel ?? formattedLabel
        self.timeState = timeState
        self.isWithinProximityWindow = isWithinProximityWindow
        self.isImminentOrLive = isImminentOrLive
        self.tickerStyle = tickerStyle
        self.isHiddenFromActivePopoverSet = isHiddenFromActivePopoverSet
        self.isPrivacyCountdownOnly = isPrivacyCountdownOnly
    }
}

/// State machine driving the menu bar status item text next to the date badge.
public enum MenuBarTickerState: Sendable, Hashable {
    /// User configured Date Only mode.
    case dateOnly
    /// Event title/details hidden due to screen sharing or manual privacy toggle.
    case hiddenForPrivacy
    /// No eligible event within the lookahead window for the configured menu bar Calendar Set.
    case noUpcomingEvent
    /// Eligible live or upcoming event to display.
    case event(MenuBarTickerEvent)

    public var tickerEvent: MenuBarTickerEvent? {
        if case let .event(payload) = self {
            return payload
        }
        return nil
    }
}

/// Pure schedule and menu-bar ticker computation engine.
public enum ScheduleEngine {
    public static let defaultImminentThresholdMinutes = 30
    public static let menuBarUpcomingPriorityMinutes = 15

    /// Computes an event's relative timing state compared to `now`.
    public static func eventTimeState(
        for event: CalendarEvent,
        now: Date,
        imminentThresholdMinutes: Int = defaultImminentThresholdMinutes,
        calendar: Calendar = .current
    ) -> EventTimeState {
        if event.isAllDay {
            let bounds = EventDateSpan.allDayDayBounds(for: event, calendar: calendar)
            if now < bounds.startDay {
                return .upcoming
            } else if now >= bounds.exclusiveEndDay {
                return .past
            } else {
                return .inProgress
            }
        }

        if event.endDate <= now {
            return .past
        }
        if event.startDate <= now && event.endDate > now {
            return .inProgress
        }
        let imminentCutoff = now.addingTimeInterval(Double(max(0, imminentThresholdMinutes)) * 60.0)
        if event.startDate <= imminentCutoff {
            return .imminent
        }
        return .upcoming
    }

    /// Builds day schedule sections starting at `selectedDate` and extending `horizonDays` forward.
    ///
    /// Multi-day all-day events include a formatted `multiDayRangeLabel` (e.g. `"Dec 13–15"`) and are shown
    /// on the first visible day in the list without repeating under subsequent days. Clicking directly on a
    /// spanned day still displays the event on that selected day.
    public static func buildSections(
        selectedDate: Date,
        now: Date,
        horizonDays: Int = 7,
        events: [CalendarEvent],
        calendarSet: CalendarSet? = nil,
        calendar: Calendar = .current
    ) -> [DayScheduleSection] {
        let filteredEvents: [CalendarEvent]
        if let calendarSet {
            filteredEvents = events.filter { calendarSet.includes(calendarID: $0.calendarID) }
        } else {
            filteredEvents = events
        }

        let selectedDay = calendar.startOfDay(for: selectedDate)
        let todayDay = calendar.startOfDay(for: now)
        let clampedHorizon = max(0, horizonDays)

        var sections: [DayScheduleSection] = []
        var seenMultiDayAllDayIDs = Set<String>()

        for offset in 0...clampedHorizon {
            let rawDay = calendar.date(byAdding: .day, value: offset, to: selectedDay) ?? selectedDay
            let dayStart = calendar.startOfDay(for: rawDay)

            let dayEvents = filteredEvents.filter {
                EventDateSpan.overlaps(event: $0, day: dayStart, calendar: calendar)
            }

            let allDayRaw = dayEvents
                .filter(\.isAllDay)
                .sorted(by: compareAllDayEvents)

            var allDayItems: [DayScheduleItem] = []
            for event in allDayRaw {
                let spanDays = EventDateSpan.allDaySpanDays(for: event, calendar: calendar)
                let rangeLabel: String?
                if spanDays >= 2 {
                    if seenMultiDayAllDayIDs.contains(event.id) {
                        continue
                    }
                    seenMultiDayAllDayIDs.insert(event.id)
                    rangeLabel = formatMultiDayRange(for: event, calendar: calendar)
                } else {
                    rangeLabel = nil
                }

                let state = eventTimeState(for: event, now: now, calendar: calendar)
                allDayItems.append(
                    DayScheduleItem(
                        id: "\(Int(dayStart.timeIntervalSince1970)):\(event.id)",
                        event: event,
                        timeState: state,
                        multiDayRangeLabel: rangeLabel
                    )
                )
            }

            let timedItems: [DayScheduleItem] = dayEvents
                .filter { !$0.isAllDay }
                .sorted(by: compareEvents)
                .map { event in
                    let state = eventTimeState(for: event, now: now, calendar: calendar)
                    return DayScheduleItem(
                        id: "\(Int(dayStart.timeIntervalSince1970)):\(event.id)",
                        event: event,
                        timeState: state,
                        multiDayRangeLabel: nil
                    )
                }

            let isSelected = offset == 0
            if isSelected || !allDayItems.isEmpty || !timedItems.isEmpty {
                sections.append(
                    DayScheduleSection(
                        date: dayStart,
                        isSelectedDate: isSelected,
                        isToday: dayStart == todayDay,
                        allDayItems: allDayItems,
                        timedItems: timedItems
                    )
                )
            }
        }

        return sections
    }

    /// Selects the menu bar next-event ticker state honoring Calendar Set pinning, strict privacy, and lookahead rules.
    public static func selectMenuBarNextEvent(
        events: [CalendarEvent],
        sets: [CalendarSet],
        activeSetID: UUID,
        preferences: YoteiPreferences,
        now: Date,
        isScreenSharing: Bool,
        manualPrivacyHide: Bool = false,
        calendar: Calendar = .current
    ) -> MenuBarTickerState {
        if preferences.menuBarDisplayMode == .dateOnly {
            return .dateOnly
        }

        if manualPrivacyHide || (isScreenSharing && preferences.hideEventWhenScreenSharing) {
            return .hiddenForPrivacy
        }

        let activePopoverSet = sets.first { $0.id == activeSetID }
            ?? sets.first { $0.isAllCalendars }

        // Resolve menu bar source set with STRICT PRIVACY:
        // When pinned to a specific set, NEVER fall back to other calendars if empty or missing.
        let menuBarSet: CalendarSet?
        switch preferences.menuBarSource {
        case .followActiveSet:
            menuBarSet = activePopoverSet
        case .set(let pinnedID):
            menuBarSet = sets.first { $0.id == pinnedID }
        }

        guard let effectiveSet = menuBarSet else {
            return .noUpcomingEvent
        }

        let lookaheadSeconds = Double(max(1, preferences.menuBarLookaheadHours)) * 3600.0
        let lookaheadEnd = now.addingTimeInterval(lookaheadSeconds)

        var inProgress: [CalendarEvent] = []
        var upcoming: [CalendarEvent] = []

        for event in events {
            guard effectiveSet.includes(calendarID: event.calendarID) else {
                continue
            }
            if preferences.skipAllDayInMenuBar && event.isAllDay {
                continue
            }
            if preferences.skipDeclinedInMenuBar && event.currentUserStatus == .declined {
                continue
            }

            if event.isAllDay {
                let bounds = EventDateSpan.allDayDayBounds(for: event, calendar: calendar)
                if bounds.startDay <= now && now < bounds.exclusiveEndDay {
                    inProgress.append(event)
                } else if bounds.startDay > now && bounds.startDay <= lookaheadEnd {
                    upcoming.append(event)
                }
            } else {
                if event.startDate <= now && event.endDate > now {
                    inProgress.append(event)
                } else if event.startDate > now && event.startDate <= lookaheadEnd {
                    upcoming.append(event)
                }
            }
        }

        upcoming.sort(by: compareEvents)
        inProgress.sort { lhs, rhs in
            if lhs.endDate != rhs.endDate {
                return lhs.endDate < rhs.endDate
            }
            if lhs.startDate != rhs.startDate {
                return lhs.startDate > rhs.startDate
            }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }

        let upcomingPriorityCutoff = now.addingTimeInterval(Double(menuBarUpcomingPriorityMinutes) * 60.0)
        let chosen: CalendarEvent?
        if let soonUpcoming = upcoming.first, soonUpcoming.startDate <= upcomingPriorityCutoff {
            chosen = soonUpcoming
        } else if let current = inProgress.first {
            chosen = current
        } else if let next = upcoming.first {
            chosen = next
        } else {
            chosen = nil
        }

        guard let selected = chosen else {
            return .noUpcomingEvent
        }

        let isHiddenFromPopover: Bool
        if let activePopoverSet {
            isHiddenFromPopover = !activePopoverSet.includes(calendarID: selected.calendarID)
        } else {
            isHiddenFromPopover = false
        }

        let timeState = eventTimeState(for: selected, now: now, calendar: calendar)
        let isLive = selected.isAllDay
            ? timeState == .inProgress
            : (selected.startDate <= now && selected.endDate > now)

        let countdownText: String
        let shortDurationText: String
        let terseCountdownText: String
        let stackedSubtitle: String
        let isWithinProximityWindow: Bool
        let isImminentOrLive: Bool

        if isLive {
            isWithinProximityWindow = true
            isImminentOrLive = true
            if selected.isAllDay {
                countdownText = "now"
                shortDurationText = "now"
                terseCountdownText = "Now"
                stackedSubtitle = "Now"
            } else {
                let remainingSeconds = selected.endDate.timeIntervalSince(now)
                let remaining = formatDurationMinutes(remainingSeconds)
                countdownText = "now · \(remaining) left"
                shortDurationText = "\(remaining) left"
                terseCountdownText = formatTerseDurationMinutes(remainingSeconds)
                stackedSubtitle = "Now · \(remaining) left"
            }
        } else {
            let startAnchor = selected.isAllDay
                ? EventDateSpan.allDayDayBounds(for: selected, calendar: calendar).startDay
                : selected.startDate
            let untilSeconds = startAnchor.timeIntervalSince(now)
            let until = formatDurationMinutes(untilSeconds)
            countdownText = "in \(until)"
            shortDurationText = until
            terseCountdownText = formatTerseDurationMinutes(untilSeconds)
            stackedSubtitle = "in \(until)"
            isWithinProximityWindow = untilSeconds <= Double(defaultImminentThresholdMinutes) * 60.0
            isImminentOrLive = untilSeconds <= Double(menuBarUpcomingPriorityMinutes) * 60.0
        }

        let displayTitle: String
        let formattedLabel: String
        let compactLabel: String
        if preferences.privacyCountdownOnly {
            displayTitle = isLive ? "Now" : "Next"
            if isLive && selected.isAllDay {
                formattedLabel = "Now"
                compactLabel = "Now"
            } else {
                formattedLabel = "\(displayTitle) · \(shortDurationText)"
                compactLabel = terseCountdownText
            }
        } else {
            displayTitle = truncateTitle(selected.title, maxLength: preferences.maxMenuBarTitleLength)
            formattedLabel = "\(displayTitle) · \(countdownText)"
            compactLabel = "\(displayTitle) · \(terseCountdownText)"
        }

        return .event(
            MenuBarTickerEvent(
                event: selected,
                displayTitle: displayTitle,
                countdownText: countdownText,
                shortCountdownText: terseCountdownText,
                stackedSubtitle: stackedSubtitle,
                formattedLabel: formattedLabel,
                compactLabel: compactLabel,
                timeState: timeState,
                isWithinProximityWindow: isWithinProximityWindow,
                isImminentOrLive: isImminentOrLive,
                tickerStyle: preferences.menuBarTickerStyle,
                isHiddenFromActivePopoverSet: isHiddenFromPopover,
                isPrivacyCountdownOnly: preferences.privacyCountdownOnly
            )
        )
    }

    // MARK: - Formatting Helpers

    /// Formats a multi-day all-day event range (e.g. `"Dec 13–15"`, `"Dec 30 – Jan 2"`).
    public static func formatMultiDayRange(
        for event: CalendarEvent,
        calendar: Calendar = .current,
        locale: Locale = Locale(identifier: "en_US_POSIX")
    ) -> String {
        let bounds = EventDateSpan.allDayDayBounds(for: event, calendar: calendar)
        let startDay = bounds.startDay
        let endDay = calendar.date(byAdding: .day, value: -1, to: bounds.exclusiveEndDay) ?? startDay

        let startComps = calendar.dateComponents([.year, .month, .day], from: startDay)
        let endComps = calendar.dateComponents([.year, .month, .day], from: endDay)

        let monthDayFormatter = DateFormatter()
        monthDayFormatter.calendar = calendar
        monthDayFormatter.locale = locale
        monthDayFormatter.timeZone = calendar.timeZone
        monthDayFormatter.dateFormat = "MMM d"

        if startComps.year == endComps.year && startComps.month == endComps.month {
            let startStr = monthDayFormatter.string(from: startDay)
            let endDayNum = endComps.day ?? 1
            return "\(startStr)–\(endDayNum)"
        }

        if startComps.year == endComps.year {
            let startStr = monthDayFormatter.string(from: startDay)
            let endStr = monthDayFormatter.string(from: endDay)
            return "\(startStr) – \(endStr)"
        }

        let monthDayYearFormatter = DateFormatter()
        monthDayYearFormatter.calendar = calendar
        monthDayYearFormatter.locale = locale
        monthDayYearFormatter.timeZone = calendar.timeZone
        monthDayYearFormatter.dateFormat = "MMM d, yyyy"
        return "\(monthDayYearFormatter.string(from: startDay)) – \(monthDayYearFormatter.string(from: endDay))"
    }

    /// Formats a positive duration in seconds into compact minutes/hours (`"1m"`, `"18m"`, `"1h"`, `"1h 15m"`).
    public static func formatDurationMinutes(_ seconds: TimeInterval) -> String {
        let totalMinutes = max(1, Int(ceil(seconds / 60.0)))
        if totalMinutes < 60 {
            return "\(totalMinutes)m"
        }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if minutes == 0 {
            return "\(hours)h"
        }
        return "\(hours)h \(minutes)m"
    }

    /// Formats a positive duration into ultra-terse text for compact menu bar badges (`"14m"`, `"1h15m"`, `"2h"`).
    public static func formatTerseDurationMinutes(_ seconds: TimeInterval) -> String {
        let totalMinutes = max(1, Int(ceil(seconds / 60.0)))
        if totalMinutes < 60 {
            return "\(totalMinutes)m"
        }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours >= 2 || minutes == 0 {
            return "\(hours)h"
        }
        return "\(hours)h\(minutes)m"
    }

    /// Safely truncates an event title to `maxLength` characters, appending an ellipsis if shortened.
    public static func truncateTitle(_ title: String, maxLength: Int) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let limit = max(1, maxLength)
        guard trimmed.count > limit else {
            return trimmed
        }
        if limit == 1 {
            return "…"
        }
        let prefixText = String(trimmed.prefix(limit - 1))
            .trimmingCharacters(in: .whitespaces)
        return "\(prefixText)…"
    }

    private static func compareAllDayEvents(_ lhs: CalendarEvent, _ rhs: CalendarEvent) -> Bool {
        if lhs.isBirthdayEvent != rhs.isBirthdayEvent {
            return !lhs.isBirthdayEvent
        }
        let titleOrder = lhs.title.localizedCaseInsensitiveCompare(rhs.title)
        if titleOrder != .orderedSame {
            return titleOrder == .orderedAscending
        }
        return compareEvents(lhs, rhs)
    }

    private static func compareEvents(_ lhs: CalendarEvent, _ rhs: CalendarEvent) -> Bool {
        if lhs.startDate != rhs.startDate {
            return lhs.startDate < rhs.startDate
        }
        if lhs.endDate != rhs.endDate {
            return lhs.endDate < rhs.endDate
        }
        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }
}
