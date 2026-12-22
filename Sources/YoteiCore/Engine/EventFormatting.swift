import Foundation

/// Pure formatting and filtering utilities for calendar event times and locations.
public enum EventFormatting {
    private static let boilerplateMeetingLocations: Set<String> = [
        "microsoft teams meeting",
        "microsoft teams",
        "teams meeting",
        "teams",
        "zoom",
        "zoom meeting",
        "google meet",
        "meet",
        "webex",
        "webex meeting",
        "facetime"
    ]

    /// Formats a single timestamp using the locale's short time style (respecting 12h vs 24h locales).
    public static func compactTime(
        _ date: Date,
        calendar: Calendar = .current,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate("jmm")
        return formatter.string(from: date)
    }

    /// Formats an event time range cleanly:
    /// - Zero-duration / point-in-time events (`< 60s`, common for reminders) format as a single time
    ///   (e.g. `"1:00 PM"` instead of `"1:00 – 1:00 PM"`).
    /// - Same-day ranges use `DateIntervalFormatter` so repeated AM/PM markers collapse naturally
    ///   (e.g. `"9:00 – 10:30 AM"`, `"11:20 AM – 12:20 PM"`, or `"14:00–15:30"` in 24-hour locales).
    /// - Cross-midnight ranges format as `"<start> – <end>"` without injecting dates into the time line.
    public static func timeRange(
        startDate: Date,
        endDate: Date,
        calendar: Calendar = .current,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        if abs(endDate.timeIntervalSince(startDate)) < 60 {
            return compactTime(startDate, calendar: calendar, locale: locale)
        }
        let normalizedEnd = max(startDate, endDate)
        if calendar.isDate(startDate, inSameDayAs: normalizedEnd) {
            let formatter = DateIntervalFormatter()
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.locale = locale
            formatter.dateStyle = .none
            formatter.timeStyle = .short
            return formatter.string(from: startDate, to: normalizedEnd)
        }
        let startText = compactTime(startDate, calendar: calendar, locale: locale)
        let endText = compactTime(normalizedEnd, calendar: calendar, locale: locale)
        return "\(startText) – \(endText)"
    }

    /// Formats an event's time as it applies to one calendar day.
    ///
    /// A timed event that lasts at least a full day and touches several calendar days reads
    /// `"Starts 9:00 AM"` on its first day, `"All day"` on days it covers completely (including a last
    /// day that ends exactly at midnight), and `"Ends 9:00 PM"` on its last day. Every other timed event,
    /// including one that merely crosses midnight, uses the plain time range.
    public static func timeRange(
        for event: CalendarEvent,
        onDay day: Date,
        calendar: Calendar = .current,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        if event.isAllDay {
            return "All day"
        }

        let fullRange = timeRange(
            startDate: event.startDate,
            endDate: event.endDate,
            calendar: calendar,
            locale: locale
        )
        let dayStart = calendar.startOfDay(for: day)
        let firstDay = calendar.startOfDay(for: event.startDate)
        guard let oneDayAfterStart = calendar.date(byAdding: .day, value: 1, to: event.startDate),
              let dayAfterFirst = calendar.date(byAdding: .day, value: 1, to: firstDay),
              let nextDay = calendar.date(byAdding: .day, value: 1, to: dayStart),
              event.endDate >= oneDayAfterStart,
              event.endDate > dayAfterFirst,
              EventDateSpan.overlaps(event: event, day: dayStart, calendar: calendar) else {
            return fullRange
        }

        if dayStart == firstDay {
            return "Starts \(compactTime(event.startDate, calendar: calendar, locale: locale))"
        }
        if event.endDate >= calendar.startOfDay(for: nextDay) {
            return "All day"
        }
        return "Ends \(compactTime(event.endDate, calendar: calendar, locale: locale))"
    }

    /// Filters raw event locations for display:
    /// - Trims whitespace and returns `nil` for empty strings.
    /// - Strips raw `http://` and `https://` URLs.
    /// - Strips boilerplate video-provider labels (e.g. `"Zoom"`, `"Microsoft Teams Meeting"`)
    ///   only when `hasMeetingLink` is `true` so redundant labels aren't shown alongside a Join button.
    public static func filteredLocation(
        location: String?,
        hasMeetingLink: Bool
    ) -> String? {
        guard let trimmed = location?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            return nil
        }
        if hasMeetingLink, boilerplateMeetingLocations.contains(lower) {
            return nil
        }
        return trimmed
    }
}
