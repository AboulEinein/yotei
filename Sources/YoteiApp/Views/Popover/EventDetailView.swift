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
    @State private var isHoveringBack = false
    @State private var isHoveringOpenCalendar = false

    private var markerColor: Color {
        event.calendarColor.swiftUIColor(for: colorStyle, colorScheme: colorScheme)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            Divider()

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 11) {
                    titleSection
                    timeSection

                    if let location = event.location, !location.isEmpty {
                        detailRow(icon: "mappin.and.ellipse", title: "Location") {
                            Text(location)
                                .font(.system(size: 12))
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                        }
                    }

                    if let meetingLink = event.meetingLink {
                        detailRow(icon: "video.fill", title: meetingLink.displayLabel) {
                            Button {
                                onJoin(meetingLink)
                            } label: {
                                Text(meetingLink.url.absoluteString)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Color(nsColor: .linkColor))
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                                    .multilineTextAlignment(.leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if !event.attendees.isEmpty {
                        attendeesSection
                    }

                    if let notes = event.notes, !notes.isEmpty {
                        notesSection(notes)
                    }
                }
                .padding(12)
            }

            Divider()

            bottomActionBar
        }
    }

    private var headerBar: some View {
        HStack {
            Button(action: onBack) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Back")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 8)
                .frame(minHeight: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isHoveringBack ? Color.primary.opacity(0.08) : Color.clear)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHoveringBack = $0 }
            .help("Back to Schedule (Esc)")

            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private var titleSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(event.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            HStack(spacing: 6) {
                if event.isReminderEvent {
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .strokeBorder(markerColor, lineWidth: 1.5)
                        .frame(width: 9.5, height: 9.5)
                } else {
                    Circle()
                        .fill(markerColor)
                        .frame(width: 8, height: 8)
                }

                Text("\(event.calendarTitle) · \(event.accountTitle)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var timeSection: some View {
        detailRow(icon: "clock", title: "When") {
            Text(YoteiDateFormatting.detailDateLine(for: event, calendar: calendar))
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var attendeesSection: some View {
        detailRow(icon: "person.2", title: "Attendees (\(event.attendees.count))") {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(event.attendees) { attendee in
                    HStack(spacing: 7) {
                        Image(systemName: attendeeIconName(for: attendee.status))
                            .font(.system(size: 11))
                            .foregroundStyle(attendeeIconColor(for: attendee.status))
                            .frame(width: 14)

                        VStack(alignment: .leading, spacing: 0.5) {
                            HStack(spacing: 4) {
                                Text(attendee.name)
                                    .font(.system(size: 12, weight: attendee.isCurrentUser ? .medium : .regular))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                if attendee.isCurrentUser,
                                   attendee.name.caseInsensitiveCompare("You") != .orderedSame {
                                    Text("(You)")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.secondary)
                                }
                            }

                            if let email = attendee.email, email.caseInsensitiveCompare(attendee.name) != .orderedSame {
                                Text(email)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
    }

    private func notesSection(_ notes: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label("Notes", systemImage: "note.text")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            ScrollView(.vertical) {
                Text(notes)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(9)
            }
            .frame(maxHeight: 130)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.65), lineWidth: 0.75)
            )
        }
    }

    private var bottomActionBar: some View {
        HStack(spacing: 8) {
            if let meetingLink = event.meetingLink {
                Button {
                    onJoin(meetingLink)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "video.fill")
                            .font(.system(size: 11))
                        Text("Join \(meetingLink.displayLabel)")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.accentColor)
                    )
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 4)

            Button(action: onOpenInCalendar) {
                HStack(spacing: 5) {
                    Image(systemName: "calendar")
                        .font(.system(size: 11))
                    Text(openInCalendarLabel)
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isHoveringOpenCalendar ? Color.primary.opacity(0.10) : Color.primary.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.8), lineWidth: 0.75)
                )
            }
            .buttonStyle(.plain)
            .onHover { isHoveringOpenCalendar = $0 }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func detailRow<Content: View>(
        icon: String,
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            content()
                .padding(.leading, 20)
        }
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
            return "circle"
        }
    }

    private func attendeeIconColor(for status: AttendeeStatus) -> Color {
        switch status {
        case .accepted:
            return Color(nsColor: .systemGreen)
        case .tentative:
            return Color(nsColor: .systemOrange)
        case .declined:
            return Color(nsColor: .systemRed)
        case .pending, .unknown:
            return .secondary
        }
    }
}
