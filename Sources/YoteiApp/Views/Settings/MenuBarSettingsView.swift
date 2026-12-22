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
            } header: {
                Text("Display")
            } footer: {
                Text("Shows upcoming events from your active Calendar Set. Exclude specific calendars per set in Calendar Sets.")
                    .font(.footnote)
                    .foregroundStyle(YoteiPalette.textSecondary)
                    .multilineTextAlignment(.leading)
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
                        .foregroundStyle(YoteiPalette.textSecondary)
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
                            .foregroundStyle(YoteiPalette.textSecondary)
                    }

                    Text("Right-click the menu bar icon to toggle Privacy during Zoom, Meet, or Teams sharing.")
                        .font(.footnote)
                        .foregroundStyle(YoteiPalette.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .contentMargins(.vertical, 10, for: .scrollContent)
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 480)
    }

    // MARK: - Live Menu Bar Preview

    /// Miniature desktop: the real status item render on a dusk wallpaper under a frosted menu bar.
    /// The preview is always dark because the menu bar takes its text color from the wallpaper.
    private var menuBarPreviewHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .top) {
                MenuBarPreviewWallpaper()

                HStack(spacing: 11) {
                    // Drops the app menus when a long ticker needs the width, as a notch would.
                    ViewThatFits(in: .horizontal) {
                        previewAppMenus(titles: ["Finder", "File", "Edit"])
                        previewAppMenus(titles: ["Finder"])
                        previewAppMenus(titles: [])
                    }

                    Spacer(minLength: 4)

                    previewStatusItemView
                        .fixedSize()

                    Image(systemName: "wifi")
                        .font(.system(size: 11.5, weight: .semibold))

                    Image(systemName: "battery.75percent")
                        .font(.system(size: 13, weight: .regular))

                    Text(previewClockText)
                        .monospacedDigit()
                        .fixedSize()
                }
                .font(.system(size: 11.5, weight: .regular))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 26)
                .frame(maxWidth: .infinity)
                .background(Color.black.opacity(0.20))
            }
            .frame(height: 92)
            .environment(\.colorScheme, .dark)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            )

            HStack {
                Toggle("Preview privacy mode", isOn: $previewPrivacyMode)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .font(.footnote)
                    .foregroundStyle(YoteiPalette.textSecondary)

                Spacer()

                Text(previewCaption)
                    .font(.footnote)
                    .foregroundStyle(YoteiPalette.textSecondary)
            }
            .padding(.horizontal, 2)
        }
    }

    private func previewAppMenus(titles: [String]) -> some View {
        HStack(spacing: 11) {
            Image(systemName: "apple.logo")
                .font(.system(size: 11.5, weight: .medium))

            ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                Text(title)
                    .font(.system(size: 11.5, weight: index == 0 ? .semibold : .regular))
            }
        }
        .fixedSize()
    }

    private var previewClockText: String {
        let formatter = DateFormatter()
        formatter.calendar = store.calendar
        formatter.timeZone = store.calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEE jmm")
        return formatter.string(from: store.now)
    }

    @ViewBuilder
    private var previewStatusItemView: some View {
        switch previewTicker {
        case .dateOnly, .hiddenForPrivacy, .noUpcomingEvent:
            Image(nsImage: YoteiMenuBarIcon.dateBadgeImage(forDay: previewDayNumber))
                .renderingMode(.template)

        case .event(let payload):
            let usesNativeInline = !payload.isPrivacyCountdownOnly
                && (payload.tickerStyle == .fullInline || payload.tickerStyle == .compactInline)

            if usesNativeInline {
                HStack(spacing: 5) {
                    Image(nsImage: YoteiMenuBarIcon.dateBadgeImage(forDay: previewDayNumber))
                        .renderingMode(.template)

                    Text(payload.tickerStyle == .compactInline ? payload.compactLabel : payload.formattedLabel)
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .lineLimit(1)
                }
            } else {
                Image(
                    nsImage: Self.darkMenuBarRender(
                        of: YoteiMenuBarIcon.compositeStatusImage(
                            day: previewDayNumber,
                            payload: payload,
                            colorStyle: store.setStore.preferences.calendarColorStyle
                        )
                    )
                )
            }
        }
    }

    /// Redraws an appearance-aware status image as the menu bar draws it over a dark wallpaper.
    private static func darkMenuBarRender(of image: NSImage) -> NSImage {
        NSImage(size: image.size, flipped: false) { rect in
            let draw = { image.draw(in: rect) }
            if let dark = NSAppearance(named: .darkAqua) {
                dark.performAsCurrentDrawingAppearance(draw)
            } else {
                draw()
            }
            return true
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

/// Dusk sky, a snow-capped cone and a low cloud bank: the Mount Yotei wallpaper in miniature.
private struct MenuBarPreviewWallpaper: View {
    var body: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: Color(red: 0.05, green: 0.11, blue: 0.24), location: 0.0),
                    .init(color: Color(red: 0.13, green: 0.21, blue: 0.40), location: 0.45),
                    .init(color: Color(red: 0.33, green: 0.34, blue: 0.55), location: 0.78),
                    .init(color: Color(red: 0.62, green: 0.52, blue: 0.62), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            GeometryReader { geometry in
                let width = geometry.size.width
                let height = geometry.size.height

                Path { path in
                    path.move(to: CGPoint(x: width * 0.40, y: height))
                    path.addCurve(
                        to: CGPoint(x: width * 0.635, y: height * 0.50),
                        control1: CGPoint(x: width * 0.52, y: height * 0.92),
                        control2: CGPoint(x: width * 0.60, y: height * 0.56)
                    )
                    path.addLine(to: CGPoint(x: width * 0.675, y: height * 0.50))
                    path.addCurve(
                        to: CGPoint(x: width * 0.93, y: height),
                        control1: CGPoint(x: width * 0.72, y: height * 0.58),
                        control2: CGPoint(x: width * 0.82, y: height * 0.92)
                    )
                    path.closeSubpath()
                }
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.97, green: 0.90, blue: 0.92),
                            Color(red: 0.55, green: 0.57, blue: 0.74),
                            Color(red: 0.23, green: 0.26, blue: 0.44)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LinearGradient(
                    colors: [Color.white.opacity(0), Color(red: 0.80, green: 0.80, blue: 0.90).opacity(0.75)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: height * 0.30)
                .offset(y: height * 0.70)
            }
        }
    }
}
