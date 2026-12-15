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
