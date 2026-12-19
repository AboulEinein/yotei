import SwiftUI
import YoteiCore

struct EventRowView: View {
    let item: DayScheduleItem
    let now: Date
    let calendar: Calendar
    let accountSymbolName: String?
    var calendarNameDisplay: CalendarNameDisplayMode = .onHover
    var colorStyle: CalendarColorStyle = .vibrant
    let onSelect: () -> Void
    let onJoin: (MeetingLink) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    private var event: CalendarEvent { item.event }
    private var isDeclined: Bool { event.currentUserStatus == .declined }
    private var isLive: Bool { item.timeState == .inProgress }
    private var location: String? { YoteiDateFormatting.eventLocation(for: event) }
    private var adjustedCalendarColor: CalendarColor {
        event.calendarColor.adjusted(for: colorStyle, isDarkMode: colorScheme == .dark)
    }
    private var markerColor: Color {
        adjustedCalendarColor.swiftUIColor
    }

    private var shouldShowJoinButton: Bool {
        guard event.meetingLink != nil else { return false }
        switch item.timeState {
        case .inProgress:
            return true
        case .imminent, .upcoming:
            return isHovering
        case .past:
            return false
        }
    }

    /// The hover-only badge leaves the row layout while hidden, so it never truncates the location.
    private var showsCalendarNameBadge: Bool {
        switch calendarNameDisplay {
        case .always:
            return true
        case .onHover:
            return isHovering
        case .never:
            return false
        }
    }

    /// Elapsed share of a live event, drawn as the progress line under its row.
    private var liveProgress: Double {
        let total = event.endDate.timeIntervalSince(event.startDate)
        guard total > 0 else { return 0 }
        return min(1, max(0, now.timeIntervalSince(event.startDate) / total))
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .top, spacing: 9) {
                EventMarkerView(
                    color: markerColor,
                    symbolName: accountSymbolName,
                    isReminder: event.isReminderEvent
                )
                .padding(.top, 1)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(event.title)
                        .font(.system(size: 13, weight: isLive ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .strikethrough(isDeclined, color: .secondary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)

                    metaLine

                    if isLive {
                        liveProgressLine
                            .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if shouldShowJoinButton, let meetingLink = event.meetingLink {
                JoinCapsuleButton(isLive: isLive) {
                    onJoin(meetingLink)
                }
                .transition(.opacity)
                .help("Join \(meetingLink.displayLabel)")
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, isLive ? 7 : 4)
        .background(rowBackground)
        .opacity(item.timeState == .past ? 0.45 : (isDeclined ? 0.6 : 1.0))
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
        .help("\(event.calendarTitle) · \(event.accountTitle)")
    }

    @ViewBuilder
    private var rowBackground: some View {
        if isLive {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(markerColor.opacity(colorScheme == .dark ? (isHovering ? 0.17 : 0.12) : (isHovering ? 0.13 : 0.09)))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(markerColor.opacity(colorScheme == .dark ? 0.26 : 0.20), lineWidth: 0.5)
                )
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovering ? YoteiPalette.hover : Color.clear)
        }
    }

    private var metaLine: some View {
        HStack(spacing: 5) {
            Text(YoteiDateFormatting.timeRange(for: event, calendar: calendar))
                .font(.system(size: 11, weight: .regular))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .layoutPriority(2)

            if let meetingLink = event.meetingLink {
                Image(systemName: "video.fill")
                    .font(.system(size: 9, weight: .regular))
                    .foregroundStyle(.tertiary)
                    .help(meetingLink.displayLabel)
                    .layoutPriority(2)
            }

            stateLabel
                .layoutPriority(2)

            if let location {
                Text(location)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            if showsCalendarNameBadge {
                Spacer(minLength: 4)
                calendarNameBadge
                    .layoutPriority(1)
            }
        }
        .frame(height: 15)
    }

    private var liveProgressLine: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.10))

                Capsule()
                    .fill(markerColor)
                    .frame(width: max(3, geometry.size.width * liveProgress))
            }
        }
        .frame(height: 2.5)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var calendarNameBadge: some View {
        switch calendarNameDisplay {
        case .always:
            ZStack(alignment: .trailing) {
                Text(event.calendarTitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .opacity(isHovering ? 0 : 1)

                calendarNamePill
                    .opacity(isHovering ? 1 : 0)
            }
        case .onHover:
            calendarNamePill
                .transition(.opacity)
        case .never:
            EmptyView()
        }
    }

    private var calendarNamePill: some View {
        Text(event.calendarTitle)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(adjustedCalendarColor.pillForegroundColor(for: colorScheme))
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 6)
            .frame(height: 15)
            .background(
                Capsule()
                    .fill(
                        adjustedCalendarColor.swiftUIColor.opacity(
                            colorStyle == .subtle ? 0.18 : (colorStyle == .balanced ? 0.22 : 0.26)
                        )
                    )
            )
    }

    @ViewBuilder
    private var stateLabel: some View {
        switch item.timeState {
        case .inProgress:
            HStack(spacing: 4) {
                Circle()
                    .fill(YoteiPalette.live)
                    .frame(width: 5, height: 5)

                Text("\(ScheduleEngine.formatDurationMinutes(event.endDate.timeIntervalSince(now))) left")
                    .font(.system(size: 10.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(YoteiPalette.live)
            }
            .fixedSize()
        case .imminent:
            Text(YoteiDateFormatting.imminentCountdown(for: event, now: now))
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(YoteiPalette.imminent)
                .fixedSize()
        case .past, .upcoming:
            EmptyView()
        }
    }
}
