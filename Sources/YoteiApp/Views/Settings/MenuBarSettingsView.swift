import AppKit
import SwiftUI
import YoteiCore

struct MenuBarSettingsView: View {
    let store: YoteiStore

    @State private var previewPrivacyMode = false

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

                Picker("Events from", selection: menuBarSourceBinding) {
                    Text("Same as Popover").tag(MenuBarCalendarSource.followActiveSet)
                    Divider()
                    ForEach(store.setStore.sets) { set in
                        Text(set.name).tag(MenuBarCalendarSource.set(set.id))
                    }
                }
            } header: {
                Text("Display")
            } footer: {
                Text("Only events from this set appear in the menu bar.")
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

    private var menuBarSourceBinding: Binding<MenuBarCalendarSource> {
        Binding(
            get: { store.setStore.preferences.menuBarSource },
            set: { newValue in
                store.setStore.updatePreferences { $0.menuBarSource = newValue }
            }
        )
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
