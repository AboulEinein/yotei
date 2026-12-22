import ServiceManagement
import SwiftUI
import YoteiCore

struct GeneralSettingsView: View {
    let store: YoteiStore
    let updateController: UpdateController

    @Environment(\.colorScheme) private var colorScheme
    @State private var launchAtLoginNote: String?
    @State private var calendarApps: [CalendarAppOption] = YoteiActions.availableCalendarApps()

    var body: some View {
        Form {
            Section("Calendar") {
                Picker("Default calendar app", selection: defaultCalendarAppBinding) {
                    ForEach(calendarApps) { app in
                        Text(app.name).tag(app.id)
                    }
                }

                Picker("First day of week", selection: firstWeekdayBinding) {
                    ForEach(FirstWeekday.allCases, id: \.self) { weekday in
                        Text(weekday.displayName).tag(weekday)
                    }
                }

            }

            Section("Popover") {
                Picker("Calendar name on events", selection: calendarNameDisplayBinding) {
                    ForEach(CalendarNameDisplayMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker(selection: calendarColorStyleBinding) {
                    ForEach(CalendarColorStyle.allCases, id: \.self) { style in
                        Text(style.displayName).tag(style)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text("Calendar colors")
                        calendarColorPreview
                    }
                }
                .pickerStyle(.segmented)

                HStack(spacing: 10) {
                    Text("Transparency")
                        .fixedSize()

                    Slider(
                        value: popoverTransparencySliderBinding,
                        in: 0...100
                    ) {
                        EmptyView()
                    } minimumValueLabel: {
                        Image(systemName: "square.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(YoteiPalette.textSecondary)
                    } maximumValueLabel: {
                        Image(systemName: "square.dashed")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(YoteiPalette.textSecondary)
                    }
                    .padding(.leading, 28)

                    Text("\(Int(round(store.setStore.preferences.clampedPopoverTransparency * 100)))%")
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(YoteiPalette.textSecondary)
                        .frame(width: 36, alignment: .trailing)
                }
            }

            Section {
                Toggle("Launch Yotei at login", isOn: launchAtLoginBinding)
            } header: {
                Text("Startup")
            } footer: {
                if let launchAtLoginNote {
                    Text(launchAtLoginNote)
                        .font(.footnote)
                        .foregroundStyle(YoteiPalette.textSecondary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Section {
                Toggle("Automatically check for updates", isOn: automaticallyChecksBinding)
                    .disabled(!updateController.isConfiguredForAutoUpdates)

                Toggle("Automatically download updates", isOn: automaticallyDownloadsBinding)
                    .disabled(!updateController.isConfiguredForAutoUpdates || !updateController.automaticallyChecksForUpdates)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Version \(updateController.appVersionString)")
                            .foregroundStyle(YoteiPalette.textSecondary)

                        if let available = updateController.availableUpdate {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.system(size: 11))
                                Text(
                                    available.isDownloadedReadyToInstall
                                        ? "Version \(available.version) is ready to install"
                                        : "Version \(available.version) is available"
                                )
                                .font(.footnote)
                            }
                            .foregroundStyle(Color.accentColor)
                        }
                    }

                    Spacer()

                    if updateController.hasAvailableUpdate {
                        Button(
                            updateController.availableUpdate?.isDownloadedReadyToInstall == true
                                ? "Install Update…"
                                : "Update Now…"
                        ) {
                            updateController.installOrCheckForUpdates()
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button("Check for Updates…") {
                            updateController.checkForUpdates()
                        }
                        .disabled(!updateController.canCheckForUpdates)
                    }
                }
            } header: {
                Text("Updates")
            } footer: {
                if !updateController.isConfiguredForAutoUpdates {
                    Text("Built from source — updates open GitHub Releases.")
                        .font(.footnote)
                        .foregroundStyle(YoteiPalette.textSecondary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .formStyle(.grouped)
        .contentMargins(.vertical, 10, for: .scrollContent)
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 480)
        .onAppear {
            calendarApps = YoteiActions.availableCalendarApps()
            syncLoginItemStatus()
        }
    }

    /// Live sample of the user's calendar colors under the selected color style.
    private var calendarColorPreview: some View {
        HStack(spacing: 3) {
            ForEach(Array(previewColors.enumerated()), id: \.offset) { _, color in
                Circle()
                    .fill(
                        color.swiftUIColor(
                            for: store.setStore.preferences.calendarColorStyle,
                            colorScheme: colorScheme
                        )
                    )
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityHidden(true)
    }

    private var previewColors: [CalendarColor] {
        var seen = Set<CalendarColor>()
        return store.calendars
            .map(\.color)
            .filter { seen.insert($0).inserted }
            .prefix(5)
            .map { $0 }
    }

    // MARK: - Bindings

    private var defaultCalendarAppBinding: Binding<String> {
        Binding(
            get: {
                let current = store.setStore.preferences.defaultCalendarApp
                if calendarApps.contains(where: { $0.id == current }) {
                    return current
                }
                return calendarApps.first?.id ?? YoteiActions.appleCalendarBundleID
            },
            set: { newValue in
                store.setStore.updatePreferences { $0.defaultCalendarApp = newValue }
            }
        )
    }

    private var firstWeekdayBinding: Binding<FirstWeekday> {
        Binding(
            get: { store.setStore.preferences.firstWeekday },
            set: { newValue in
                store.setStore.updatePreferences { $0.firstWeekday = newValue }
            }
        )
    }

    private var calendarNameDisplayBinding: Binding<CalendarNameDisplayMode> {
        Binding(
            get: { store.setStore.preferences.calendarNameDisplay },
            set: { newValue in
                store.setStore.updatePreferences { $0.calendarNameDisplay = newValue }
            }
        )
    }

    private var calendarColorStyleBinding: Binding<CalendarColorStyle> {
        Binding(
            get: { store.setStore.preferences.calendarColorStyle },
            set: { newValue in
                store.setStore.updatePreferences { $0.calendarColorStyle = newValue }
            }
        )
    }

    private var popoverTransparencySliderBinding: Binding<Double> {
        Binding(
            get: { round(store.setStore.preferences.clampedPopoverTransparency * 100) },
            set: { newValue in
                let clamped = min(1.0, max(0.0, round(newValue) / 100.0))
                store.setStore.updatePreferences { $0.popoverTransparency = clamped }
            }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { store.setStore.preferences.launchAtLogin },
            set: { shouldLaunch in
                applyLaunchAtLogin(shouldLaunch)
            }
        )
    }

    private var automaticallyChecksBinding: Binding<Bool> {
        Binding(
            get: { updateController.automaticallyChecksForUpdates },
            set: { updateController.automaticallyChecksForUpdates = $0 }
        )
    }

    private var automaticallyDownloadsBinding: Binding<Bool> {
        Binding(
            get: { updateController.automaticallyDownloadsUpdates },
            set: { updateController.automaticallyDownloadsUpdates = $0 }
        )
    }

    // MARK: - Launch at Login (SMAppService)

    private static let approvalRequiredMessage = "Needs approval in System Settings → General → Login Items."

    private func syncLoginItemStatus() {
        switch SMAppService.mainApp.status {
        case .enabled:
            launchAtLoginNote = nil
            if !store.setStore.preferences.launchAtLogin {
                store.setStore.updatePreferences { $0.launchAtLogin = true }
            }
        case .requiresApproval:
            launchAtLoginNote = Self.approvalRequiredMessage
            if !store.setStore.preferences.launchAtLogin {
                store.setStore.updatePreferences { $0.launchAtLogin = true }
            }
        case .notRegistered, .notFound:
            if launchAtLoginNote == Self.approvalRequiredMessage {
                launchAtLoginNote = nil
            }
            if store.setStore.preferences.launchAtLogin && launchAtLoginNote == nil {
                store.setStore.updatePreferences { $0.launchAtLogin = false }
            }
        @unknown default:
            break
        }
    }

    private func applyLaunchAtLogin(_ enable: Bool) {
        launchAtLoginNote = nil
        do {
            if enable {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            switch SMAppService.mainApp.status {
            case .enabled:
                launchAtLoginNote = nil
                store.setStore.updatePreferences { $0.launchAtLogin = true }
            case .requiresApproval:
                launchAtLoginNote = Self.approvalRequiredMessage
                store.setStore.updatePreferences { $0.launchAtLogin = true }
            case .notRegistered, .notFound:
                launchAtLoginNote = nil
                store.setStore.updatePreferences { $0.launchAtLogin = false }
            @unknown default:
                store.setStore.updatePreferences { $0.launchAtLogin = enable }
            }
        } catch {
            launchAtLoginNote = "Login item registration requires a bundled app (\(error.localizedDescription))."
            let status = SMAppService.mainApp.status
            let actual = (status == .enabled || status == .requiresApproval)
            store.setStore.updatePreferences { $0.launchAtLogin = actual }
        }
    }
}
