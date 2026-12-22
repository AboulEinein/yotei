import SwiftUI
import YoteiCore

struct PopoverFooterView: View {
    let store: YoteiStore
    let onOpenSettings: (SettingsTab) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHoveringSetCapsule = false

    private var activeSetColors: [CalendarColor] {
        YoteiActions.indicatorColors(for: store.activeSet, calendars: store.calendars, limit: 3)
    }

    var body: some View {
        ZStack {
            HStack(spacing: 4) {
                if YoteiBuildEnvironment.isDevBuild {
                    let devAccent = colorScheme == .dark
                        ? Color(red: 0.72, green: 0.50, blue: 1.0)
                        : Color(red: 0.46, green: 0.16, blue: 0.86)
                    Text("DEV")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(0.5)
                        .foregroundStyle(devAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(devAccent.opacity(colorScheme == .dark ? 0.20 : 0.14))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(devAccent.opacity(colorScheme == .dark ? 0.55 : 0.40), lineWidth: 0.75)
                                )
                        )
                        .help("Local development build")
                        .accessibilityLabel("Development build")
                }

                // Left: privacy status icon shown only when active
                if store.isMenuBarHiddenForPrivacy {
                    YoteiIconButton(systemName: "eye.slash.fill", label: privacyHelp, weight: .medium, side: 26) {
                        if store.screenSharingMonitor.manualPrivacyMode {
                            store.screenSharingMonitor.manualPrivacyMode = false
                        } else {
                            onOpenSettings(.menuBar)
                        }
                    }
                    .help(privacyHelp)
                }

                Spacer(minLength: 4)

                // Right: Settings gear
                YoteiIconButton(systemName: "gearshape", label: "Yotei Settings", pointSize: 12.5, weight: .regular, side: 26) {
                    onOpenSettings(.calendarSets)
                }
                .help("Yotei Settings (⌘,)")
            }

            // Center: Calendar Set switcher capsule
            calendarSetCapsuleMenu
        }
        .padding(.horizontal, 8)
        .frame(height: 38)
    }

    private var calendarSetCapsuleMenu: some View {
        Menu {
            Section("Calendar Sets") {
                ForEach(Array(store.setStore.sets.enumerated()), id: \.element.id) { index, set in
                    Button {
                        store.setStore.selectSet(id: set.id)
                    } label: {
                        HStack {
                            if set.id == store.setStore.activeSetID {
                                Image(systemName: "checkmark")
                            }
                            Text(setMenuTitle(set: set, index: index))
                        }
                    }
                }
            }

            Divider()

            Button("Manage Sets…") {
                onOpenSettings(.calendarSets)
            }
        } label: {
            HStack(spacing: 6) {
                if !activeSetColors.isEmpty {
                    HStack(spacing: 3) {
                        ForEach(activeSetColors, id: \.self) { color in
                            Circle()
                                .fill(
                                    color.swiftUIColor(
                                        for: store.setStore.preferences.calendarColorStyle,
                                        colorScheme: colorScheme
                                    )
                                )
                                .frame(width: 5.5, height: 5.5)
                        }
                    }
                }

                Text(store.activeSet.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(YoteiPalette.textSecondary)
            }
            .padding(.horizontal, 11)
            .frame(height: 24)
            .frame(maxWidth: 180)
            .background(
                Capsule()
                    .fill(isHoveringSetCapsule ? YoteiPalette.controlFillHover : YoteiPalette.controlFill)
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
            )
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .onHover { isHoveringSetCapsule = $0 }
        .help("Switch Calendar Set (⌘1–⌘9)")
        .accessibilityLabel("Calendar Set: \(store.activeSet.name)")
    }

    private var privacyHelp: String {
        store.screenSharingMonitor.manualPrivacyMode
            ? "Manual privacy mode active — click to show menu bar event text"
            : "Hidden during display mirroring or Screen Sharing — click to open Menu Bar settings"
    }

    private func setMenuTitle(set: CalendarSet, index: Int) -> String {
        if index < 9 {
            return "\(set.name)  ⌘\(index + 1)"
        }
        return set.name
    }
}
