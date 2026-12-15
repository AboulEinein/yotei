import SwiftUI
import YoteiCore

struct ScheduleListView: View {
    let store: YoteiStore
    let isMockMode: Bool
    let onSelectEvent: (CalendarEvent) -> Void
    let onJoinMeeting: (MeetingLink) -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var needsCalendarPermission: Bool {
        !isMockMode && store.authorizationStatus != .authorized
    }

    private var colorStyle: CalendarColorStyle {
        store.setStore.preferences.calendarColorStyle
    }

    var body: some View {
        if needsCalendarPermission {
            CalendarAccessView(
                status: store.authorizationStatus,
                onRequestAccess: {
                    Task {
                        await store.requestCalendarAccess()
                    }
                },
                onOpenSystemSettings: {
                    YoteiActions.openCalendarPrivacySettings()
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        ForEach(store.scheduleSections) { section in
                            Section {
                                daySectionBody(section)
                                    .padding(.horizontal, 12)
                                    .padding(.bottom, 8)
                                    .background(
                                        GeometryReader { geo in
                                            Color.clear.preference(
                                                key: ScheduleSectionTopOffsetsKey.self,
                                                value: [section.date: geo.frame(in: .named("yoteiScheduleScroll")).minY]
                                            )
                                        }
                                    )
                            } header: {
                                daySectionHeader(section)
                            }
                            .id(section.id)
                        }
                    }
                    .padding(.bottom, 4)
                }
                .coordinateSpace(name: "yoteiScheduleScroll")
                .onPreferenceChange(ScheduleSectionTopOffsetsKey.self) { offsets in
                    guard !offsets.isEmpty else { return }
                    let sorted = offsets.sorted { $0.key < $1.key }
                    let topDate = sorted.last(where: { $0.value <= 28 })?.key ?? sorted.first?.key
                    store.updateScrollHighlightedDate(topDate)
                }
                .onChange(of: store.scrollToTopToken) { _, _ in
                    guard let firstID = store.scheduleSections.first?.id else { return }
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo(firstID, anchor: .top)
                    }
                }
            }
        }
    }

    private func daySectionHeader(_ section: DayScheduleSection) -> some View {
        let header = YoteiDateFormatting.sectionHeaderParts(
            for: section.date,
            today: store.now,
            calendar: store.calendar
        )

        let backdropOpacity = 1.0 - store.setStore.preferences.clampedPopoverTransparency
        let headerBackingOpacity = backdropOpacity >= 0.99 ? 1.0 : min(1.0, backdropOpacity + 0.06)

        return HStack(spacing: 5) {
            Text(header.lead)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(header.isToday ? Color(nsColor: .systemRed) : .secondary)

            Text(header.dateText)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(.secondary)

            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(nsColor: .windowBackgroundColor)
                .opacity(headerBackingOpacity)
        )
        .background(.regularMaterial)
    }

    @ViewBuilder
    private func daySectionBody(_ section: DayScheduleSection) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if section.isEmpty && section.isSelectedDate {
                emptySelectedDayView
            } else {
                let calendarNameDisplay: CalendarNameDisplayMode = store.shouldShowCalendarNames
                    ? store.setStore.preferences.calendarNameDisplay
                    : .never
                let regularAllDayItems = section.allDayItems.filter { !$0.event.isBirthdayEvent }
                let birthdayItems = section.allDayItems.filter { $0.event.isBirthdayEvent }

                if !regularAllDayItems.isEmpty || !birthdayItems.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        if !regularAllDayItems.isEmpty {
                            FlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                                ForEach(regularAllDayItems) { item in
                                    AllDayEventPillView(
                                        item: item,
                                        accountSymbolName: store.eventSymbolName(for: item.event),
                                        colorStyle: colorStyle
                                    ) {
                                        onSelectEvent(item.event)
                                    }
                                }
                            }
                        }

                        if !birthdayItems.isEmpty {
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(birthdayItems) { item in
                                    AllDayEventPillView(
                                        item: item,
                                        accountSymbolName: nil,
                                        colorStyle: colorStyle
                                    ) {
                                        onSelectEvent(item.event)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }

                if !section.timedItems.isEmpty {
                    VStack(spacing: 1) {
                        ForEach(section.timedItems) { item in
                            EventRowView(
                                item: item,
                                now: store.now,
                                calendar: store.calendar,
                                accountSymbolName: store.eventSymbolName(for: item.event),
                                calendarNameDisplay: calendarNameDisplay,
                                colorStyle: colorStyle,
                                onSelect: { onSelectEvent(item.event) },
                                onJoin: onJoinMeeting
                            )
                        }
                    }
                }
            }
        }
    }

    private var emptySelectedDayView: some View {
        VStack(spacing: 6) {
            Text(emptyDayMessage)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if !store.activeSet.isAllCalendars {
                Button {
                    store.setStore.selectSet(id: store.setStore.allCalendarsSet.id)
                } label: {
                    Text("Show All Calendars")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.75), lineWidth: 0.75)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        )
    }

    private var emptyDayMessage: String {
        if store.activeSet.isAllCalendars {
            return "No events"
        }
        return "No events in \(store.activeSet.name)"
    }
}

/// Tracks the vertical position of each day section body inside the schedule scroll view
/// so the month grid highlight smoothly follows the top-pinned day while scrolling.
private struct ScheduleSectionTopOffsetsKey: PreferenceKey {
    static let defaultValue: [Date: CGFloat] = [:]

    static func reduce(value: inout [Date: CGFloat], nextValue: () -> [Date: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct AllDayEventPillView: View {
    let item: DayScheduleItem
    let accountSymbolName: String?
    let colorStyle: CalendarColorStyle
    let onSelect: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    private var event: CalendarEvent { item.event }

    private var tooltipText: String {
        if let range = item.multiDayRangeLabel {
            return "\(event.title) · \(range) (All-day) · \(event.calendarTitle) · \(event.accountTitle)"
        }
        return "\(event.title) · All-day · \(event.calendarTitle) · \(event.accountTitle)"
    }

    private var displayTitle: String {
        guard event.isBirthdayEvent else { return event.title }
        if event.title.hasPrefix("🎂") {
            return event.title
        }
        return "🎂 \(event.title)"
    }

    private var pillForeground: Color {
        event.calendarColor.allDayPillForeground(for: colorStyle, colorScheme: colorScheme)
    }

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 4) {
                if event.isReminderEvent {
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .strokeBorder(pillForeground.opacity(0.9), lineWidth: 1.3)
                        .frame(width: 9, height: 9)
                } else if !event.isBirthdayEvent, let accountSymbolName {
                    Image(systemName: accountSymbolName)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(
                            colorStyle == .subtle
                                ? AnyShapeStyle(.secondary)
                                : AnyShapeStyle(pillForeground.opacity(0.88))
                        )
                }

                Text(displayTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(pillForeground)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(
                        event.calendarColor.allDayPillBackground(
                            for: colorStyle,
                            colorScheme: colorScheme,
                            isHovering: isHovering
                        )
                    )
            )
        }
        .buttonStyle(.plain)
        .opacity(item.timeState == .past ? 0.55 : 1.0)
        .onHover { isHovering = $0 }
        .help(tooltipText)
    }
}

/// Lightweight wrapping flow layout for compact all-day event pills.
private struct FlowLayout: Layout {
    var horizontalSpacing: CGFloat = 4
    var verticalSpacing: CGFloat = 4

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            usedWidth = max(usedWidth, currentX + size.width)
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }

        let totalHeight = subviews.isEmpty ? 0 : (currentY + rowHeight)
        return CGSize(width: min(maxWidth, usedWidth), height: totalHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height)
            )
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

struct CalendarAccessView: View {
    let status: CalendarAuthorizationStatus
    let onRequestAccess: () -> Void
    let onOpenSystemSettings: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(.secondary)

            Text(titleText)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)

            Text(descriptionText)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 250)

            if status == .notDetermined {
                Button(action: onRequestAccess) {
                    Text("Allow Calendar Access")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.accentColor)
                        )
                }
                .buttonStyle(.plain)
            } else {
                Button(action: onOpenSystemSettings) {
                    Text("Open System Settings")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.primary.opacity(0.07))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.75)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(24)
    }

    private var titleText: String {
        switch status {
        case .notDetermined:
            return "Calendar Access Needed"
        case .denied:
            return "Calendar Access Denied"
        case .restricted:
            return "Calendar Access Restricted"
        case .authorized:
            return "Connected"
        }
    }

    private var descriptionText: String {
        switch status {
        case .notDetermined:
            return "Yotei reads your macOS calendars locally to show your month overview and upcoming events in the menu bar."
        case .denied:
            return "Enable Calendars permission for Yotei in System Settings › Privacy & Security › Calendars."
        case .restricted:
            return "Calendar access is restricted on this Mac by system or organization policy."
        case .authorized:
            return ""
        }
    }
}
