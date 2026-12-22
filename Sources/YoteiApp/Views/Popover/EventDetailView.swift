import AppKit
import SwiftUI
import YoteiCore

struct EventDetailView: View {
    let event: CalendarEvent
    let calendar: Calendar
    var colorStyle: CalendarColorStyle = .vibrant
    let onBack: () -> Void
    let onJoin: (MeetingLink) -> Void
    let onOpenInCalendar: () -> Void
    var openInCalendarLabel: String = "Open in Calendar"

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHoveringOpenCalendar = false
    @State private var isHoveringJoin = false
    @State private var isHoveringLink = false
    @State private var isHoveringURL = false
    @State private var isHoveringLocation = false

    private var markerColor: Color {
        event.calendarColor.swiftUIColor(for: colorStyle, colorScheme: colorScheme)
    }

    /// Location line, minus boilerplate such as "Zoom" that the meeting row already states.
    private var detailLocation: String? {
        if let filtered = YoteiDateFormatting.eventLocation(for: event) {
            return filtered
        }
        guard event.meetingLink == nil,
              let raw = event.location?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        return raw
    }

    /// What a click on the location opens: the link itself when it is a URL, else an Apple Maps
    /// search. `nil` for provider names such as "Zoom", which are not places.
    private func destination(forLocation location: String) -> URL? {
        if let url = URL(string: location), YoteiActions.isClickable(url) {
            return url
        }
        guard EventFormatting.filteredLocation(location: location, hasMeetingLink: true) != nil else {
            return nil
        }
        return YoteiActions.mapsURL(forLocation: location)
    }

    /// The event's own URL, unless the meeting or location row already shows it.
    private var detailURL: URL? {
        guard let url = event.url,
              url != event.meetingLink?.url,
              url.absoluteString != detailLocation else {
            return nil
        }
        return url
    }

    private var acceptedCount: Int {
        event.attendees.filter { $0.status == .accepted }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    heroSection
                        .padding(.bottom, 14)

                    if let location = detailLocation {
                        detailRow(icon: "mappin.and.ellipse") {
                            locationContent(location)
                        }
                    }

                    if let meetingLink = event.meetingLink {
                        detailRow(icon: "video") {
                            meetingLinkContent(meetingLink)
                        }
                    }

                    if let url = detailURL {
                        detailRow(icon: "link") {
                            eventURLContent(url)
                        }
                    }

                    if !event.attendees.isEmpty {
                        detailRow(icon: "person.2") {
                            attendeesContent
                        }
                    }

                    if let notes = event.notes, !notes.isEmpty {
                        detailRow(icon: "text.alignleft") {
                            LinkedNotesText(notes: notes)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.top, 4)
                .padding(.bottom, 14)
            }

            YoteiHairline()

            bottomActionBar
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 8) {
            YoteiIconButton(systemName: "chevron.left", label: "Back to Schedule", pointSize: 12, side: 26, action: onBack)
                .help("Back to Schedule (Esc)")

            Spacer(minLength: 8)

            HStack(spacing: 5) {
                if event.isReminderEvent {
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .strokeBorder(markerColor, lineWidth: 1.4)
                        .frame(width: 8.5, height: 8.5)
                } else {
                    Circle()
                        .fill(markerColor)
                        .frame(width: 7, height: 7)
                }

                Text(event.calendarTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(YoteiPalette.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(Capsule().fill(YoteiPalette.controlFill))
            .help("\(event.calendarTitle) · \(event.accountTitle)")
        }
        .padding(.leading, 9)
        .padding(.trailing, 12)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    // MARK: - Hero

    private var heroSection: some View {
        HStack(alignment: .top, spacing: 11) {
            Capsule()
                .fill(markerColor)
                .frame(width: 3.5)

            VStack(alignment: .leading, spacing: 5) {
                Text(event.title)
                    .font(.system(size: 18, weight: .semibold))
                    .tracking(-0.3)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                Text(YoteiDateFormatting.detailDateLine(for: event, calendar: calendar))
                    .font(.system(size: 12.5))
                    .lineSpacing(2)
                    .monospacedDigit()
                    .foregroundStyle(YoteiPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 1)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Rows

    private func meetingLinkContent(_ meetingLink: MeetingLink) -> some View {
        Button {
            onJoin(meetingLink)
        } label: {
            VStack(alignment: .leading, spacing: 1.5) {
                Text(meetingLink.displayLabel)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)

                Text(Self.compactLinkText(meetingLink.url))
                    .font(.system(size: 11))
                    .foregroundStyle(Color(nsColor: .linkColor))
                    .underline(isHoveringLink)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHoveringLink = $0 }
        .help(meetingLink.url.absoluteString)
    }

    @ViewBuilder
    private func locationContent(_ location: String) -> some View {
        if let destination = destination(forLocation: location) {
            let isPlace = destination.host() == "maps.apple.com"
            Button {
                NSWorkspace.shared.open(destination)
            } label: {
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(location)
                        .font(.system(size: 12.5))
                        .foregroundStyle(isPlace ? Color.primary : Color(nsColor: .linkColor))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    if isPlace {
                        Text("Open in Maps")
                            .font(.system(size: 11))
                            .foregroundStyle(Color(nsColor: .linkColor))
                            .underline(isHoveringLocation)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHoveringLocation = $0 }
            .contextMenu {
                Button("Copy Location") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(location, forType: .string)
                }
            }
        } else {
            Text(location)
                .font(.system(size: 12.5))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }

    @ViewBuilder
    private func eventURLContent(_ url: URL) -> some View {
        if YoteiActions.isClickable(url) {
            Button {
                NSWorkspace.shared.open(url)
            } label: {
                Text(Self.compactLinkText(url))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color(nsColor: .linkColor))
                    .underline(isHoveringURL)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHoveringURL = $0 }
            .help(url.absoluteString)
        } else {
            Text(url.absoluteString)
                .font(.system(size: 12.5))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }

    private var attendeesContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(attendeeSummary)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.primary)

            VStack(alignment: .leading, spacing: 7) {
                ForEach(event.attendees) { attendee in
                    HStack(spacing: 8) {
                        Text(Self.initials(for: attendee.name))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(YoteiPalette.textSecondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color.primary.opacity(0.08)))

                        VStack(alignment: .leading, spacing: 0.5) {
                            HStack(spacing: 4) {
                                Text(attendee.name)
                                    .font(.system(size: 12, weight: attendee.isCurrentUser ? .medium : .regular))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                if attendee.isCurrentUser,
                                   attendee.name.caseInsensitiveCompare("You") != .orderedSame {
                                    Text("You")
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(YoteiPalette.textSecondary)
                                        .padding(.horizontal, 5)
                                        .frame(height: 14)
                                        .background(Capsule().fill(YoteiPalette.controlFill))
                                }
                            }

                            if let email = attendee.email, email.caseInsensitiveCompare(attendee.name) != .orderedSame {
                                Text(email)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(YoteiPalette.textSecondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }

                        Spacer(minLength: 4)

                        Image(systemName: attendeeIconName(for: attendee.status))
                            .font(.system(size: 12))
                            .foregroundStyle(attendeeIconColor(for: attendee.status))
                            .help(attendeeStatusLabel(for: attendee.status))
                            .accessibilityLabel(attendeeStatusLabel(for: attendee.status))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var attendeeSummary: String {
        let count = event.attendees.count
        let noun = count == 1 ? "attendee" : "attendees"
        return "\(count) \(noun) · \(acceptedCount) accepted"
    }

    private func detailRow<Content: View>(
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 0) {
            YoteiHairline(opacity: 0.08)

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(YoteiPalette.textSecondary)
                    .frame(width: 16, height: 16, alignment: .center)

                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 11)
        }
    }

    // MARK: - Actions

    private var bottomActionBar: some View {
        HStack(spacing: 8) {
            Button(action: onOpenInCalendar) {
                HStack(spacing: 5) {
                    Image(systemName: "calendar")
                        .font(.system(size: 11, weight: .medium))
                    Text(openInCalendarLabel)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isHoveringOpenCalendar ? YoteiPalette.controlFillHover : YoteiPalette.controlFill)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHoveringOpenCalendar = $0 }

            if let meetingLink = event.meetingLink {
                Button {
                    onJoin(meetingLink)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "video.fill")
                            .font(.system(size: 10.5))
                        Text("Join \(meetingLink.displayLabel)")
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isHoveringJoin ? YoteiPalette.accentFill.mix(with: .black, by: 0.14) : YoteiPalette.accentFill)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isHoveringJoin = $0 }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Helpers

    /// Host and path of a meeting URL without the scheme or query, for a one-line link label.
    private static func compactLinkText(_ url: URL) -> String {
        guard let host = url.host(), !host.isEmpty else {
            return url.absoluteString
        }
        let path = url.path()
        return path == "/" ? host : host + path
    }

    private static func initials(for name: String) -> String {
        let letters = name
            .split(whereSeparator: { $0 == " " || $0 == "@" || $0 == "." })
            .prefix(2)
            .compactMap(\.first)
        return String(letters).uppercased()
    }

    private func attendeeIconName(for status: AttendeeStatus) -> String {
        switch status {
        case .accepted:
            return "checkmark.circle.fill"
        case .tentative:
            return "questionmark.circle.fill"
        case .declined:
            return "xmark.circle.fill"
        case .pending, .unknown:
            return "circle.dotted"
        }
    }

    private func attendeeIconColor(for status: AttendeeStatus) -> Color {
        switch status {
        case .accepted:
            return YoteiPalette.live
        case .tentative:
            return YoteiPalette.imminent
        case .declined:
            return Color(nsColor: .systemRed)
        case .pending, .unknown:
            return YoteiPalette.textSecondary
        }
    }

    private func attendeeStatusLabel(for status: AttendeeStatus) -> String {
        switch status {
        case .accepted:
            return "Accepted"
        case .tentative:
            return "Maybe"
        case .declined:
            return "Declined"
        case .pending, .unknown:
            return "No response"
        }
    }
}

/// Event notes with web and email links detected and clickable. A separate view so that
/// hover changes in the detail view do not rescan long notes.
private struct LinkedNotesText: View {
    let notes: String

    var body: some View {
        Text(Self.linked(notes))
            .font(.system(size: 12))
            .lineSpacing(2)
            .foregroundStyle(.primary.opacity(0.86))
            .tint(Color(nsColor: .linkColor))
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    private static let detector = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue
    )

    private static func linked(_ notes: String) -> AttributedString {
        var text = AttributedString(notes)
        let matches = detector?.matches(in: notes, range: NSRange(notes.startIndex..., in: notes)) ?? []
        for match in matches {
            guard let url = match.url, YoteiActions.isClickable(url),
                  let stringRange = Range(match.range, in: notes),
                  let range = Range(stringRange, in: text) else {
                continue
            }
            text[range].link = url
        }
        return text
    }
}
