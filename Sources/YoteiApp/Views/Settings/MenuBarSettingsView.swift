import AppKit
import SwiftUI
import YoteiCore

struct MenuBarSettingsView: View {
    let store: YoteiStore

    @Environment(\.colorScheme) private var colorScheme
    @State private var previewPrivacyMode = false
    @State private var isShowingExcludedCalendarsPopover = false

    private static let lookaheadOptions: [(hours: Int, label: String)] = [
        (2, "2 hours"),
        (4, "4 hours"),
        (8, "8 hours"),
        (24, "Today (24 hours)")
    ]

    private var previewTicker: MenuBarTickerState {
        ScheduleEngine.selectMenuBarNextEvent(
            events: store.events,
            sets: store.setStore.sets,
            activeSetID: store.setStore.activeSetID,
            preferences: store.setStore.preferences,
            now: store.now,
            isScreenSharing: false,
            manualPrivacyHide: previewPrivacyMode || store.isMenuBarHiddenForPrivacy,
            calendar: store.calendar
        )
    }

    private var previewDayNumber: Int {
        store.calendar.component(.day, from: store.now)
    }

    var body: some View {
        Form {
            Section {
                menuBarPreviewHeader
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
            }

            Section {
                Picker("Show", selection: displayModeBinding) {
                    Text("Date Icon + Next Event").tag(MenuBarDisplayMode.dateAndNextEvent)
                    Text("Date Icon Only").tag(MenuBarDisplayMode.dateOnly)
                }

                Picker("Style", selection: tickerStyleBinding) {
                    ForEach(MenuBarTickerStyle.allCases, id: \.self) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .disabled(store.setStore.preferences.menuBarDisplayMode == .dateOnly)
            } header: {
                Text("Display")
            } footer: {
                Text("Shows upcoming events from your active Calendar Set.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section("Upcoming Events") {
                Picker("Lookahead window", selection: lookaheadHoursBinding) {
                    ForEach(Self.lookaheadOptions, id: \.hours) { option in
                        Text(option.label).tag(option.hours)
                    }
                }

                Toggle("Skip all-day events", isOn: skipAllDayBinding)
                Toggle("Skip declined events", isOn: skipDeclinedBinding)

                HStack {
                    Text("Excluded calendars")

                    Spacer()

                    Text(excludedCalendarsSummary)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Button("Choose…") {
                        isShowingExcludedCalendarsPopover.toggle()
                    }
                    .controlSize(.small)
                    .popover(isPresented: $isShowingExcludedCalendarsPopover, arrowEdge: .bottom) {
                        excludedCalendarsPopoverContent
                    }
                }

                HStack(spacing: 10) {
                    Text("Max title length")
                        .fixedSize()

                    Slider(
                        value: maxTitleLengthSliderBinding,
                        in: 10...36
                    )

                    Text("\(store.setStore.preferences.maxMenuBarTitleLength) chars")
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                }
                .disabled(
                    store.setStore.preferences.menuBarDisplayMode == .dateOnly
                        || !store.setStore.preferences.menuBarTickerStyle.showsTitle
                )
            }

            Section {
                Toggle(
                    "Auto-hide during display mirroring & Screen Sharing",
                    isOn: hideWhenScreenSharingBinding
                )

                Toggle(
                    "Countdown only (hide title)",
                    isOn: privacyCountdownOnlyBinding
                )
            } header: {
                Text("Privacy")
            } footer: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(
                                store.isMenuBarHiddenForPrivacy
                                    ? Color(nsColor: .systemOrange)
                                    : Color(nsColor: .systemGreen)
                            )
                            .frame(width: 7, height: 7)

                        Text(privacyStatusSummary)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Text("Right-click the menu bar icon to toggle Privacy during Zoom, Meet, or Teams sharing.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .contentMargins(.vertical, 10, for: .scrollContent)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Live Menu Bar Preview Strip

    private var menuBarPreviewHeader: some View {
        VStack(alignment: .leading, spacing: 5) {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.14, green: 0.21, blue: 0.36),
                        Color(red: 0.24, green: 0.19, blue: 0.34),
                        Color(red: 0.16, green: 0.26, blue: 0.32)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )

                HStack(spacing: 10) {
                    Spacer()

                    previewStatusItemView

                    HStack(spacing: 8) {
                        Image(systemName: "wifi")
                        Image(systemName: "battery.100")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.regularMaterial)
            }
            .frame(height: 28)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.75)
            )

            HStack {
                Toggle("Preview privacy mode", isOn: $previewPrivacyMode)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Spacer()

                Text(previewCaption)
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    private var previewStatusItemView: some View {
        switch previewTicker {
        case .dateOnly, .hiddenForPrivacy, .noUpcomingEvent:
            Image(nsImage: YoteiMenuBarIcon.dateBadgeImage(forDay: previewDayNumber))
                .renderingMode(.template)
                .foregroundStyle(.primary)

        case .event(let payload):
            let usesNativeInline = !payload.isPrivacyCountdownOnly
                && (payload.tickerStyle == .fullInline || payload.tickerStyle == .compactInline)

            if usesNativeInline {
                HStack(spacing: 5) {
                    Image(nsImage: YoteiMenuBarIcon.dateBadgeImage(forDay: previewDayNumber))
                        .renderingMode(.template)
                        .foregroundStyle(.primary)

                    Text(payload.tickerStyle == .compactInline ? payload.compactLabel : payload.formattedLabel)
                        .font(.system(size: 13, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
            } else {
                Image(
                    nsImage: YoteiMenuBarIcon.compositeStatusImage(
                        day: previewDayNumber,
                        payload: payload,
                        colorStyle: store.setStore.preferences.calendarColorStyle
                    )
                )
            }
        }
    }

    private var previewCaption: String {
        switch previewTicker {
        case .dateOnly:
            return "Date icon only"
        case .hiddenForPrivacy:
            return "Hidden for privacy"
        case .noUpcomingEvent:
            return "No upcoming event in set"
        case .event(let payload):
            return payload.isPrivacyCountdownOnly ? "Countdown only" : payload.tickerStyle.displayName
        }
    }

    // MARK: - Status Text

    private var privacyStatusSummary: String {
        if store.screenSharingMonitor.manualPrivacyMode {
            return "Menu bar event hidden — manual privacy mode is active."
        }
        if store.isMenuBarHiddenForPrivacy {
            return "Menu bar event hidden — display mirroring or Screen Sharing detected."
        }
        if store.screenSharingMonitor.isSystemScreenSharing {
            return "Display mirroring or Screen Sharing detected (auto-hide is off)."
        }
        return "No display mirroring or Screen Sharing detected."
    }

    // MARK: - Preference Bindings

    private var displayModeBinding: Binding<MenuBarDisplayMode> {
        Binding(
            get: { store.setStore.preferences.menuBarDisplayMode },
            set: { newValue in
                store.setStore.updatePreferences { $0.menuBarDisplayMode = newValue }
            }
        )
    }

    private var tickerStyleBinding: Binding<MenuBarTickerStyle> {
        Binding(
            get: { store.setStore.preferences.menuBarTickerStyle },
            set: { newValue in
                store.setStore.updatePreferences { $0.menuBarTickerStyle = newValue }
            }
        )
    }

    private var excludedCalendarsSummary: String {
        let excludedIDs = store.setStore.preferences.excludedFromMenuBarCalendarIDs
        let excludedCalendars = store.calendars.filter { excludedIDs.contains($0.id) }
        if excludedCalendars.isEmpty {
            return "None"
        }
        if excludedCalendars.count == 1 {
            return excludedCalendars[0].title
        }
        return "\(excludedCalendars.count) calendars"
    }

    private var groupedCalendarsForExclusion: [(accountID: String, accountTitle: String, calendars: [YoteiCalendar])] {
        let grouped = Dictionary(grouping: store.calendars, by: \.accountID)
        return grouped
            .map { accountID, calendars in
                let sorted = calendars.sorted {
                    $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                }
                let title = sorted.first?.accountTitle ?? accountID
                return (accountID: accountID, accountTitle: title, calendars: sorted)
            }
            .sorted { lhs, rhs in
                let cmp = lhs.accountTitle.localizedCaseInsensitiveCompare(rhs.accountTitle)
                return cmp != .orderedSame ? cmp == .orderedAscending : lhs.accountID < rhs.accountID
            }
    }

    private var excludedCalendarsPopoverContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Hide from Menu Bar")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if !store.setStore.preferences.excludedFromMenuBarCalendarIDs.isEmpty {
                    Button("Clear All") {
                        store.setStore.updatePreferences { $0.excludedFromMenuBarCalendarIDs.removeAll() }
                    }
                    .buttonStyle(.plain)
                    .font(.footnote)
                    .foregroundStyle(Color.accentColor)
                }
            }

            Text("Checked calendars stay visible in the popover, but won’t appear as the upcoming event in the menu bar.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(groupedCalendarsForExclusion, id: \.accountID) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(group.accountTitle)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)

                            ForEach(group.calendars) { calendar in
                                Toggle(
                                    isOn: Binding(
                                        get: { store.isExcludedFromMenuBar(calendarID: calendar.id) },
                                        set: { store.setExcludedFromMenuBar($0, forCalendarID: calendar.id) }
                                    )
                                ) {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(
                                                calendar.color.swiftUIColor(
                                                    for: store.setStore.preferences.calendarColorStyle,
                                                    colorScheme: colorScheme
                                                )
                                            )
                                            .frame(width: 8, height: 8)

                                        Text(calendar.title)
                                            .font(.callout)
                                            .lineLimit(1)
                                    }
                                }
                                .toggleStyle(.checkbox)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 240)
        }
        .padding(12)
        .frame(width: 280)
    }

    private var hideWhenScreenSharingBinding: Binding<Bool> {
        Binding(
            get: { store.setStore.preferences.hideEventWhenScreenSharing },
            set: { newValue in
                store.setStore.updatePreferences { $0.hideEventWhenScreenSharing = newValue }
            }
        )
    }

    private var privacyCountdownOnlyBinding: Binding<Bool> {
        Binding(
            get: { store.setStore.preferences.privacyCountdownOnly },
            set: { newValue in
                store.setStore.updatePreferences { $0.privacyCountdownOnly = newValue }
            }
        )
    }

    private var lookaheadHoursBinding: Binding<Int> {
        Binding(
            get: {
                let current = store.setStore.preferences.menuBarLookaheadHours
                if Self.lookaheadOptions.contains(where: { $0.hours == current }) {
                    return current
                }
                return 8
            },
            set: { newValue in
                store.setStore.updatePreferences { $0.menuBarLookaheadHours = newValue }
            }
        )
    }

    private var skipAllDayBinding: Binding<Bool> {
        Binding(
            get: { store.setStore.preferences.skipAllDayInMenuBar },
            set: { newValue in
                store.setStore.updatePreferences { $0.skipAllDayInMenuBar = newValue }
            }
        )
    }

    private var skipDeclinedBinding: Binding<Bool> {
        Binding(
            get: { store.setStore.preferences.skipDeclinedInMenuBar },
            set: { newValue in
                store.setStore.updatePreferences { $0.skipDeclinedInMenuBar = newValue }
            }
        )
    }

    private var maxTitleLengthSliderBinding: Binding<Double> {
        Binding(
            get: { Double(store.setStore.preferences.maxMenuBarTitleLength) },
            set: { newValue in
                let clamped = max(10, min(36, Int(round(newValue))))
                store.setStore.updatePreferences { $0.maxMenuBarTitleLength = clamped }
            }
        )
    }
}
