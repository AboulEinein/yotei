import SwiftUI
import YoteiCore

struct ScheduleListView: View {
    let store: YoteiStore
    let isMockMode: Bool
    let onSelectEvent: (CalendarEvent) -> Void
    let onJoinMeeting: (MeetingLink) -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var viewportHeight: CGFloat = 0

    /// Height of the pinned day header plus breathing room, kept clear above the scrolled-to event.
    private static let pinnedHeaderClearance: CGFloat = 34
    private static let typicalRowHeight: CGFloat = 46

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
                                    .padding(.horizontal, 8)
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
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { viewportHeight = $0 }
                .onPreferenceChange(ScheduleSectionTopOffsetsKey.self) { offsets in
                    guard !offsets.isEmpty else { return }
                    let sorted = offsets.sorted { $0.key < $1.key }
                    let topDate = sorted.last(where: { $0.value <= 28 })?.key ?? sorted.first?.key
                    store.updateScrollHighlightedDate(topDate)
                }
                .onChange(of: store.scrollToTopToken) { _, _ in
                    scrollToAnchor(with: proxy)
                }
                .onAppear {
                    if currentEventID != nil {
                        scrollToAnchor(with: proxy, animated: false)
                    }
                }
            }
        }
    }

    /// First live or upcoming timed event of today when at least two past events sit above it.
    private var currentEventID: DayScheduleItem.ID? {
        guard store.calendar.isDate(store.selectedDate, inSameDayAs: store.now),
              let today = store.scheduleSections.first(where: \.isToday),
              let index = today.timedItems.firstIndex(where: { $0.timeState != .past }),
              index >= 2 else {
            return nil
        }
        return today.timedItems[index].id
    }

    /// Scrolls to the current event on a busy today, else to the top of the first day.
    private func scrollToAnchor(with proxy: ScrollViewProxy, animated: Bool = true) {
        guard let firstID = store.scheduleSections.first?.id else { return }
        guard let currentEventID else {
            withAnimation(.easeOut(duration: 0.15)) {
                proxy.scrollTo(firstID, anchor: .top)
            }
            return
        }
        // The lazy stack only knows row IDs of days it has built, so bring today in first.
        proxy.scrollTo(firstID, anchor: .top)
        Task { @MainActor in
            let travel = max(1, viewportHeight - Self.typicalRowHeight)
            let anchor = UnitPoint(x: 0.5, y: min(0.5, Self.pinnedHeaderClearance / travel))
            withAnimation(animated ? .easeOut(duration: 0.2) : nil) {
                proxy.scrollTo(currentEventID, anchor: anchor)
            }
        }
    }

    private func daySectionHeader(_ section: DayScheduleSection) -> some View {
        let header = YoteiDateFormatting.sectionHeaderParts(
            for: section.date,
            today: store.now,
            calendar: store.calendar
        )

        let headerBackingOpacity = reduceTransparency ? 1.0 : 1.0 - store.setStore.preferences.clampedPopoverTransparency

        return HStack(spacing: 6) {
            YoteiCapsLabel(
                text: header.lead,
                color: header.isToday ? YoteiPalette.today : YoteiPalette.textSecondary
            )

            Text(header.dateText)
                .font(.system(size: 10.5, weight: .regular))
                .foregroundStyle(YoteiPalette.textSecondary)

            YoteiHairline(opacity: 0.08)
        }
        .padding(.horizontal, 14)
        .padding(.top, 9)
        .padding(.bottom, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            YoteiPalette.surface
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
                    VStack(alignment: .leading, spacing: 5) {
                        if !regularAllDayItems.isEmpty {
                            FlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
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
                            FlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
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
                    .padding(.horizontal, 6)
                    .padding(.top, 1)
                    .padding(.bottom, 4)
                }

                if !section.timedItems.isEmpty {
                    VStack(spacing: 1) {
                        ForEach(section.timedItems) { item in
                            EventRowView(
                                item: item,
                                day: section.date,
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
        VStack(spacing: 8) {
            Text(emptyDayMessage)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(YoteiPalette.textSecondary)
                .multilineTextAlignment(.center)

            if !store.activeSet.isAllCalendars {
                Button {
                    store.setStore.selectSet(id: store.setStore.allCalendarsSet.id)
                } label: {
                    Text("Show All Calendars")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 11)
                        .frame(height: 22)
                        .background(Capsule().fill(YoteiPalette.controlFill))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(0.10),
                    style: StrokeStyle(lineWidth: 0.75, dash: [3, 3])
                )
        )
        .padding(.horizontal, 6)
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

    /// Birthday titles drop a leading cake emoji because the pill draws its own gift glyph.
    private var displayTitle: String {
        guard event.isBirthdayEvent, event.title.hasPrefix("🎂") else { return event.title }
        return String(event.title.dropFirst()).trimmingCharacters(in: .whitespaces)
    }

    private var isPast: Bool { item.timeState == .past }

    private var pillForeground: Color {
        if isPast {
            return YoteiPalette.textSecondary
        }
        return event.calendarColor.allDayPillForeground(for: colorStyle, colorScheme: colorScheme)
    }

    private var glyphStyle: AnyShapeStyle {
        colorStyle == .subtle
            ? AnyShapeStyle(YoteiPalette.textSecondary)
            : AnyShapeStyle(pillForeground.opacity(0.9))
    }

    private var pillBackground: Color {
        if isPast {
            return event.calendarColor.swiftUIColor(for: colorStyle, colorScheme: colorScheme)
                .opacity(isHovering ? 0.26 : 0.18)
        }
        return event.calendarColor.allDayPillBackground(
            for: colorStyle,
            colorScheme: colorScheme,
            isHovering: isHovering
        )
    }

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 5) {
                if event.isReminderEvent {
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .strokeBorder(pillForeground.opacity(0.9), lineWidth: 1.3)
                        .frame(width: 9, height: 9)
                } else if event.isBirthdayEvent {
                    Image(systemName: "gift.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(glyphStyle)
                } else if let accountSymbolName {
                    Image(systemName: accountSymbolName)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(glyphStyle)
                }

                Text(displayTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(pillForeground)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 8)
            .frame(height: 21)
            .background(
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .fill(pillBackground)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(tooltipText)
        .accessibilityLabel(tooltipText)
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
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(YoteiPalette.textSecondary)
                .frame(width: 56, height: 56)
                .background(Circle().fill(YoteiPalette.controlFill))

            Text(titleText)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)

            Text(descriptionText)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(YoteiPalette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 250)

            if status == .notDetermined {
                Button(action: onRequestAccess) {
                    Text("Allow Calendar Access")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(YoteiPalette.accentFill)
                        )
                }
                .buttonStyle(.plain)
            } else {
                Button(action: onOpenSystemSettings) {
                    Text("Open System Settings")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 16)
                        .frame(height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(YoteiPalette.controlFill)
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
