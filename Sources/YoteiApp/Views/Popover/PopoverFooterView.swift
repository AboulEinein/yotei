import SwiftUI
import YoteiCore

struct PopoverFooterView: View {
    let store: YoteiStore
    let onOpenSettings: (SettingsTab) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHoveringMenuBarIcon = false
    @State private var isHoveringPrivacyIcon = false
    @State private var isHoveringSetCapsule = false
    @State private var isHoveringSettings = false

    private var decoupledSetName: String? {
        guard store.isMenuBarDecoupled else { return nil }
        return store.effectiveMenuBarSet?.name
    }

    private var activeSetColors: [CalendarColor] {
        YoteiActions.indicatorColors(for: store.activeSet, calendars: store.calendars, limit: 3)
    }

    var body: some View {
        ZStack {
            HStack(spacing: 4) {
                // Left: icon-only status buttons shown only when relevant
                HStack(spacing: 2) {
                    if let menuBarSetName = decoupledSetName {
                        Menu {
                            Button {
                                store.setStore.updatePreferences { $0.menuBarSource = .followActiveSet }
                            } label: {
                                Text("Same as Popover")
                            }

                            Divider()

                            ForEach(store.setStore.sets) { set in
                                Button {
                                    store.setStore.updatePreferences { $0.menuBarSource = .set(set.id) }
                                } label: {
                                    HStack {
                                        if case .set(let pinnedID) = store.setStore.preferences.menuBarSource,
                                           pinnedID == set.id {
                                            Image(systemName: "checkmark")
                                        }
                                        Text(set.name)
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "menubar.rectangle")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(isHoveringMenuBarIcon ? Color.primary.opacity(0.08) : Color.clear)
                                )
                                .contentShape(Rectangle())
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .menuIndicator(.hidden)
                        .onHover { isHoveringMenuBarIcon = $0 }
                        .help("Menu bar: \(menuBarSetName)")
                    }

                    if store.isMenuBarHiddenForPrivacy {
                        Button {
                            if store.screenSharingMonitor.manualPrivacyMode {
                                store.screenSharingMonitor.manualPrivacyMode = false
                            } else {
                                onOpenSettings(.menuBar)
                            }
                        } label: {
                            Image(systemName: "eye.slash.fill")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(isHoveringPrivacyIcon ? Color.primary.opacity(0.08) : Color.clear)
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { isHoveringPrivacyIcon = $0 }
                        .help(
                            store.screenSharingMonitor.manualPrivacyMode
                                ? "Manual privacy mode active — click to show menu bar event text"
                                : "Hidden during display mirroring or Screen Sharing — click to open Menu Bar settings"
                        )
                    }
                }

                Spacer(minLength: 4)

                // Right: Settings gear
                Button {
                    onOpenSettings(.calendarSets)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(isHoveringSettings ? Color.primary.opacity(0.08) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isHoveringSettings = $0 }
                .help("Yotei Settings (⌘,)")
            }

            // Center: Calendar Set switcher capsule
            calendarSetCapsuleMenu
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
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

            Menu("Menu Bar Shows") {
                Button {
                    store.setStore.updatePreferences { $0.menuBarSource = .followActiveSet }
                } label: {
                    HStack {
                        if case .followActiveSet = store.setStore.preferences.menuBarSource {
                            Image(systemName: "checkmark")
                        }
                        Text("Same as Popover")
                    }
                }

                Divider()

                ForEach(store.setStore.sets) { set in
                    Button {
                        store.setStore.updatePreferences { $0.menuBarSource = .set(set.id) }
                    } label: {
                        HStack {
                            if case .set(let pinnedID) = store.setStore.preferences.menuBarSource,
                               pinnedID == set.id {
                                Image(systemName: "checkmark")
                            }
                            Text(set.name)
                        }
                    }
                }
            }

            Divider()

            Button("Manage Sets…") {
                onOpenSettings(.calendarSets)
            }
        } label: {
            HStack(spacing: 5) {
                if !activeSetColors.isEmpty {
                    HStack(spacing: 2.5) {
                        ForEach(activeSetColors, id: \.self) { color in
                            Circle()
                                .fill(
                                    color.swiftUIColor(
                                        for: store.setStore.preferences.calendarColorStyle,
                                        colorScheme: colorScheme
                                    )
                                )
                                .frame(width: 5, height: 5)
                        }
                    }
                }

                Text(store.activeSet.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .frame(height: 22)
            .frame(maxWidth: 170)
            .background(
                Capsule()
                    .fill(isHoveringSetCapsule ? Color.primary.opacity(0.10) : Color.primary.opacity(0.06))
            )
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .onHover { isHoveringSetCapsule = $0 }
        .help("Switch Calendar Set (⌘1–⌘9)")
    }

    private func setMenuTitle(set: CalendarSet, index: Int) -> String {
        if index < 9 {
            return "\(set.name)  ⌘\(index + 1)"
        }
        return set.name
    }
}
