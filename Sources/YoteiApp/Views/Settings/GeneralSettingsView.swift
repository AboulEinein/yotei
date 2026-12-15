import ServiceManagement
import SwiftUI
import YoteiCore

struct GeneralSettingsView: View {
    let store: YoteiStore
    let updateController: UpdateController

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

                Picker("Calendar name on events", selection: calendarNameDisplayBinding) {
                    ForEach(CalendarNameDisplayMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                Picker("Calendar colors", selection: calendarColorStyleBinding) {
                    ForEach(CalendarColorStyle.allCases, id: \.self) { style in
                        Text(style.displayName).tag(style)
                    }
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
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Section {
                Toggle("Automatically check for updates", isOn: automaticallyChecksBinding)
                    .disabled(!updateController.isConfiguredForAutoUpdates)

                Toggle("Automatically download updates", isOn: automaticallyDownloadsBinding)
                    .disabled(!updateController.isConfiguredForAutoUpdates || !updateController.automaticallyChecksForUpdates)

                HStack {
                    Text("Version \(updateController.appVersionString)")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Check for Updates…") {
                        updateController.checkForUpdates()
                    }
                    .disabled(!updateController.canCheckForUpdates)
                }
            } header: {
                Text("Updates")
            } footer: {
                if !updateController.isConfiguredForAutoUpdates {
                    Text("Built from source — updates open GitHub Releases.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .contentMargins(.vertical, 10, for: .scrollContent)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            calendarApps = YoteiActions.availableCalendarApps()
            syncLoginItemStatus()
        }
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
