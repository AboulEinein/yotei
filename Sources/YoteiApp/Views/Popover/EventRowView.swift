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
    @State private var isHoveringJoin = false

    private var event: CalendarEvent { item.event }
    private var isDeclined: Bool { event.currentUserStatus == .declined }
    private var location: String? { YoteiDateFormatting.eventLocation(for: event) }
    private var adjustedCalendarColor: CalendarColor {
        event.calendarColor.adjusted(for: colorStyle, isDarkMode: colorScheme == .dark)
    }
    private var markerColor: Color {
        adjustedCalendarColor.swiftUIColor
    }

    private var hasInteractiveJoinSlot: Bool {
        event.meetingLink != nil && item.timeState != .past
    }

    private var shouldShowJoinButton: Bool {
        guard hasInteractiveJoinSlot else { return false }
        switch item.timeState {
        case .inProgress:
            return true
        case .imminent, .upcoming:
            return isHovering
        case .past:
            return false
        }
    }

    private var isFilledGreenJoin: Bool {
        item.timeState == .inProgress
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                leadingMarker

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(YoteiDateFormatting.timeRange(for: event, calendar: calendar))
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .layoutPriority(1)

                        if let meetingLink = event.meetingLink {
                            Image(systemName: "video.fill")
                                .font(.system(size: 10, weight: .regular))
                                .foregroundStyle(.tertiary)
                                .help(meetingLink.displayLabel)
                                .layoutPriority(1)
                        }

                        stateLabel
                            .layoutPriority(1)

                        if calendarNameDisplay != .never {
                            Spacer(minLength: 4)
                            calendarNameBadge
                        }
                    }
                    .frame(height: 14)

                    Text(event.title)
                        .font(.system(size: 13, weight: item.timeState == .inProgress ? .medium : .regular))
                        .foregroundStyle(.primary)
                        .strikethrough(isDeclined, color: .secondary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)

                    if let location {
                        Text(location)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if shouldShowJoinButton, let meetingLink = event.meetingLink {
                Button {
                    onJoin(meetingLink)
                } label: {
                    Text("Join")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isFilledGreenJoin ? Color.white : Color(nsColor: .linkColor))
                        .padding(.horizontal, 8)
                        .frame(height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(joinFill)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .transition(.opacity)
                .onHover { isHoveringJoin = $0 }
                .help("Join \(meetingLink.displayLabel)")
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isHovering ? Color.primary.opacity(0.06) : .clear)
        )
        .opacity(item.timeState == .past ? 0.48 : (isDeclined ? 0.62 : 1.0))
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
    private var leadingMarker: some View {
        Group {
            if event.isReminderEvent {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(markerColor, lineWidth: 1.6)
                    .frame(width: 10.5, height: 10.5)
            } else if let accountSymbolName {
                Image(systemName: accountSymbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(markerColor)
            } else {
                Circle()
                    .fill(markerColor)
                    .frame(width: 8, height: 8)
            }
        }
        .frame(width: 12, height: 14, alignment: .center)
    }

    private var joinFill: Color {
        if isFilledGreenJoin {
            let base = Color(nsColor: .systemGreen)
            return isHoveringJoin ? base.opacity(0.88) : base
        }
        return Color.accentColor.opacity(isHoveringJoin ? 0.22 : 0.14)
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
                .opacity(isHovering ? 1 : 0)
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
            .padding(.horizontal, 5)
            .frame(height: 15)
            .background(
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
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
            Text("Now")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color(nsColor: .systemGreen))
                .fixedSize()
        case .imminent:
            Text(YoteiDateFormatting.imminentCountdown(for: event, now: now))
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
        case .past, .upcoming:
            EmptyView()
        }
    }
}
