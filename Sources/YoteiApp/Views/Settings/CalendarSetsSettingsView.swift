import SwiftUI
import YoteiCore

struct CalendarSetsSettingsView: View {
    let store: YoteiStore

    @State private var selectedSetID: UUID?
    @State private var draftSetID: UUID?
    @State private var draftName: String = ""
    @State private var setPendingDeletion: CalendarSet?
    @State private var isHoveringTitle = false
    @FocusState private var isNameFieldFocused: Bool

    private var selectedSet: CalendarSet? {
        if let id = selectedSetID, let found = store.setStore.set(withID: id) {
            return found
        }
        return store.setStore.sets.first
    }

    private struct CalendarAccountGroup: Identifiable {
        let accountID: String
        let accountTitle: String
        let calendars: [YoteiCalendar]
        var id: String { accountID }
    }

    private var groupedCalendars: [CalendarAccountGroup] {
        let grouped = Dictionary(grouping: store.calendars, by: \.accountID)
        return grouped
            .map { accountID, calendars in
                let sorted = calendars.sorted {
                    $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                }
                let title = sorted.first?.accountTitle ?? accountID
                return CalendarAccountGroup(accountID: accountID, accountTitle: title, calendars: sorted)
            }
            .sorted { lhs, rhs in
                let cmp = lhs.accountTitle.localizedCaseInsensitiveCompare(rhs.accountTitle)
                if cmp != .orderedSame {
                    return cmp == .orderedAscending
                }
                return lhs.accountID < rhs.accountID
            }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                leftSidebar
                    .frame(width: 190)

                Divider()

                rightDetailPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            HStack {
                Text("⌘1–⌘9 switch sets. Drag to reorder. Hide noisy calendars from the menu bar with ▭.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 14)
            .frame(height: 26)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 640, height: 440)
        .onAppear {
            if selectedSetID == nil {
                selectedSetID = store.setStore.activeSetID
            }
            syncDraftName()
        }
        .onChange(of: selectedSetID) { oldID, _ in
            if oldID == draftSetID {
                commitDraftName(for: oldID)
            }
            syncDraftName()
        }
        .onChange(of: isNameFieldFocused) { _, focused in
            if !focused {
                commitDraftName(for: selectedSetID)
            }
        }
        .onDisappear {
            commitDraftName(for: selectedSetID)
        }
        .onChange(of: store.setStore.sets) { _, newSets in
            if let current = selectedSetID, !newSets.contains(where: { $0.id == current }) {
                selectedSetID = store.setStore.activeSetID
            }
        }
        .confirmationDialog(
            "Delete “\(setPendingDeletion?.name ?? "Calendar Set")”?",
            isPresented: Binding(
                get: { setPendingDeletion != nil },
                set: { isPresented in
                    if !isPresented {
                        setPendingDeletion = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let target = setPendingDeletion {
                    deleteSet(target)
                }
                setPendingDeletion = nil
            }
            Button("Cancel", role: .cancel) {
                setPendingDeletion = nil
            }
        } message: {
            Text("This removes the Calendar Set from Yotei. Your underlying calendars and events are untouched.")
        }
    }

    // MARK: - Left Sidebar

    private var leftSidebar: some View {
        VStack(spacing: 0) {
            List(selection: $selectedSetID) {
                ForEach(store.setStore.sets) { set in
                    let index = store.setStore.sets.firstIndex(where: { $0.id == set.id }) ?? 0
                    setListRow(set: set, index: index)
                        .tag(set.id)
                }
                .onMove { offsets, destination in
                    store.setStore.moveSet(fromOffsets: offsets, toOffset: destination)
                }
            }
            .listStyle(.sidebar)

            Divider()

            HStack(spacing: 2) {
                Button {
                    createNewSet()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("New Calendar Set")

                Button {
                    if let set = selectedSet, !set.isAllCalendars {
                        setPendingDeletion = set
                    }
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(selectedSet == nil || selectedSet?.isAllCalendars == true)
                .help("Delete Selected Set")

                Spacer()

                Menu {
                    Button("Rename") {
                        isNameFieldFocused = true
                    }
                    .disabled(selectedSet == nil || selectedSet?.isAllCalendars == true)

                    Button("Duplicate") {
                        if let set = selectedSet {
                            duplicateSet(set)
                        }
                    }
                    .disabled(selectedSet == nil)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .help("Calendar Set Actions")
            }
            .padding(.horizontal, 4)
            .frame(height: 24)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    private func setListRow(set: CalendarSet, index: Int) -> some View {
        HStack(spacing: 6) {
            Text(set.name)
                .font(.body)
                .lineLimit(1)

            Spacer(minLength: 4)

            if index < 9 {
                Text("⌘\(index + 1)")
                    .font(.system(size: 11, weight: .regular))
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(height: 28)
    }

    // MARK: - Right Detail Pane

    @ViewBuilder
    private var rightDetailPane: some View {
        if let set = selectedSet {
            VStack(alignment: .leading, spacing: 0) {
                detailHeader(for: set)

                Divider()

                calendarsChecklist(for: set)
            }
        } else {
            VStack {
                Text("Select a Calendar Set")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func detailHeader(for set: CalendarSet) -> some View {
        let includedCount = set.resolvedCalendarIDs(from: store.calendars).count
        let totalCount = store.calendars.count

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if set.isAllCalendars {
                    Text(set.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                } else {
                    TextField("Set Name", text: $draftName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15, weight: .semibold))
                        .focused($isNameFieldFocused)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(isNameFieldFocused ? Color(nsColor: .textBackgroundColor) : (isHoveringTitle ? Color.primary.opacity(0.05) : .clear))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(
                                    isNameFieldFocused
                                        ? Color.accentColor.opacity(0.75)
                                        : (isHoveringTitle ? Color(nsColor: .separatorColor) : .clear),
                                    lineWidth: 1
                                )
                        )
                        .padding(.leading, -6)
                        .onHover { isHoveringTitle = $0 }
                        .onSubmit {
                            commitDraftName(for: set.id)
                            isNameFieldFocused = false
                            NSApp.keyWindow?.makeFirstResponder(nil)
                        }
                }

                Spacer(minLength: 8)

                Text("\(includedCount) of \(totalCount) calendars")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            if set.isAllCalendars {
                HStack(alignment: .center, spacing: 10) {
                    Text("Built-in set includes every calendar and can’t be edited. Create a custom set to pick specific calendars.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    HStack(spacing: 6) {
                        Button("New Set") {
                            createNewSet()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Button("Duplicate") {
                            duplicateSet(set)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func calendarsChecklist(for set: CalendarSet) -> some View {
        Group {
            if groupedCalendars.isEmpty {
                VStack(spacing: 6) {
                    Text("No calendars available")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text("Grant calendar access or check your macOS Calendar accounts.")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Form {
                    ForEach(groupedCalendars) { group in
                        Section {
                            ForEach(group.calendars) { calendar in
                                calendarCheckboxRow(calendar: calendar, in: set)
                            }
                        } header: {
                            HStack(spacing: 6) {
                                AccountIconPickerButton(
                                    accountID: group.accountID,
                                    accountTitle: group.accountTitle,
                                    store: store
                                )

                                Text(group.accountTitle)
                                    .font(.callout.weight(.semibold))
                                    .foregroundStyle(.primary)

                                Spacer()

                                if !set.isAllCalendars {
                                    HStack(spacing: 8) {
                                        Button("All") {
                                            setAccountSelection(group.calendars, include: true, in: set)
                                        }
                                        .buttonStyle(.plain)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)

                                        Button("None") {
                                            setAccountSelection(group.calendars, include: false, in: set)
                                        }
                                        .buttonStyle(.plain)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
                .formStyle(.grouped)
            }
        }
    }

    private func calendarCheckboxRow(calendar: YoteiCalendar, in set: CalendarSet) -> some View {
        CalendarCheckboxRowView(
            calendar: calendar,
            set: set,
            store: store
        )
    }

    // MARK: - Actions

    private func setAccountSelection(_ calendars: [YoteiCalendar], include: Bool, in set: CalendarSet) {
        guard !set.isAllCalendars else { return }
        var updated = set
        for calendar in calendars {
            if include {
                updated.calendarIDs.insert(calendar.id)
            } else {
                updated.calendarIDs.remove(calendar.id)
            }
        }
        store.setStore.updateSet(updated)
    }

    private func syncDraftName() {
        if let set = selectedSet {
            draftSetID = set.id
            draftName = set.name
        } else {
            draftSetID = nil
            draftName = ""
        }
    }

    private func commitDraftName(for setID: UUID?) {
        guard let setID,
              draftSetID == setID,
              var current = store.setStore.set(withID: setID),
              !current.isAllCalendars else {
            return
        }
        let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if selectedSetID == setID {
                draftName = current.name
            }
            return
        }
        if current.name != trimmed {
            current.name = trimmed
            store.setStore.updateSet(current)
        }
        if selectedSetID == setID {
            draftName = trimmed
        }
    }

    private func createNewSet() {
        commitDraftName(for: selectedSetID)
        let existingNames = Set(store.setStore.sets.map(\.name))
        var candidate = "New Set"
        var suffix = 2
        while existingNames.contains(candidate) {
            candidate = "New Set \(suffix)"
            suffix += 1
        }
        let created = store.setStore.createSet(name: candidate, calendarIDs: [])
        draftSetID = created.id
        draftName = created.name
        selectedSetID = created.id
        isNameFieldFocused = true
    }

    private func duplicateSet(_ source: CalendarSet) {
        commitDraftName(for: selectedSetID)
        let existingNames = Set(store.setStore.sets.map(\.name))
        let base = "\(source.name) Copy"
        var candidate = base
        var suffix = 2
        while existingNames.contains(candidate) {
            candidate = "\(base) \(suffix)"
            suffix += 1
        }
        let ids = source.resolvedCalendarIDs(from: store.calendars)
        let created = store.setStore.createSet(
            name: candidate,
            calendarIDs: ids,
            menuBarExcludedCalendarIDs: source.menuBarExcludedCalendarIDs
        )
        draftSetID = created.id
        draftName = created.name
        selectedSetID = created.id
        isNameFieldFocused = true
    }

    private func deleteSet(_ set: CalendarSet) {
        guard !set.isAllCalendars else { return }
        store.setStore.deleteSet(id: set.id)
        selectedSetID = store.setStore.activeSetID
        syncDraftName()
    }
}

private struct AccountIconPickerButton: View {
    let accountID: String
    let accountTitle: String
    let store: YoteiStore

    @State private var isHovering = false
    @State private var isShowingPicker = false

    private var overrideValue: String? {
        store.setStore.preferences.accountIcons[accountID]
    }

    private var defaultSymbol: String {
        let accountType = store.accounts.first(where: { $0.id == accountID })?.type
        return AccountIconCatalog.defaultSymbol(accountTitle: accountTitle, accountType: accountType)
    }

    private var defaultLabel: String {
        AccountIconCatalog.label(for: defaultSymbol)
    }

    private var currentSymbol: String? {
        store.accountSymbolName(forAccountID: accountID, accountTitle: accountTitle)
    }

    var body: some View {
        Button {
            isShowingPicker.toggle()
        } label: {
            HStack(spacing: 2.5) {
                Image(systemName: currentSymbol ?? "minus.circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(currentSymbol == nil ? .tertiary : .secondary)
                    .frame(width: 13, alignment: .center)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 7.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 5)
            .frame(height: 20)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isHovering || isShowingPicker ? Color.primary.opacity(0.11) : Color.primary.opacity(0.05))
            )
            .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("Choose icon for \(accountTitle)")
        .popover(isPresented: $isShowingPicker, arrowEdge: .bottom) {
            IconPickerPopoverView(
                title: "\(accountTitle) Icon",
                defaultOptionTitle: "Auto (\(defaultLabel))",
                defaultOptionSymbol: defaultSymbol,
                noneOptionTitle: "None (Hide Icon)",
                noneOptionSymbol: "minus.circle",
                selectedValue: overrideValue,
                accentColor: .accentColor,
                onSelect: { newValue in
                    store.setAccountIcon(newValue, forAccountID: accountID)
                    isShowingPicker = false
                }
            )
        }
    }
}

private struct CalendarCheckboxRowView: View {
    let calendar: YoteiCalendar
    let set: CalendarSet
    let store: YoteiStore

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHoveringRow = false
    @State private var isHoveringMenuBarToggle = false

    private var isExcludedFromMenuBar: Bool {
        store.isExcludedFromMenuBar(calendarID: calendar.id, in: set)
    }

    private var isIncludedInSet: Bool {
        self.set.includes(calendarID: calendar.id)
    }

    private var isIncludedBinding: Binding<Bool> {
        Binding(
            get: {
                set.includes(calendarID: calendar.id)
            },
            set: { shouldInclude in
                guard !set.isAllCalendars else { return }
                var updated = set
                if shouldInclude {
                    updated.calendarIDs.insert(calendar.id)
                } else {
                    updated.calendarIDs.remove(calendar.id)
                }
                store.setStore.updateSet(updated)
            }
        )
    }

    var body: some View {
        HStack(spacing: 6) {
            Toggle(isOn: isIncludedBinding) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(
                            calendar.color.swiftUIColor(
                                for: store.setStore.preferences.calendarColorStyle,
                                colorScheme: colorScheme
                            )
                        )
                        .frame(width: 10, height: 10)

                    Text(calendar.title)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if calendar.isSubscribed {
                        Text("Subscribed")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .toggleStyle(.checkbox)
            .disabled(set.isAllCalendars)

            Spacer(minLength: 6)

            if isIncludedInSet {
                Button {
                    store.setExcludedFromMenuBar(!isExcludedFromMenuBar, forCalendarID: calendar.id, inSetID: set.id)
                } label: {
                    if isExcludedFromMenuBar {
                        HStack(spacing: 4) {
                            Image(systemName: "menubar.rectangle")
                                .font(.system(size: 10, weight: .medium))
                            Text("Hidden in bar")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(Color(nsColor: .systemOrange))
                        .padding(.horizontal, 6)
                        .frame(height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color(nsColor: .systemOrange).opacity(isHoveringMenuBarToggle ? 0.22 : 0.13))
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    } else {
                        Image(systemName: "menubar.rectangle")
                            .font(.system(size: 10.5, weight: .regular))
                            .foregroundStyle(isHoveringMenuBarToggle ? .primary : .secondary)
                            .opacity(isHoveringMenuBarToggle ? 0.95 : (isHoveringRow ? 0.72 : 0.25))
                            .frame(width: 22, height: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(isHoveringMenuBarToggle ? Color.primary.opacity(0.09) : Color.clear)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                }
                .buttonStyle(.plain)
                .onHover { isHoveringMenuBarToggle = $0 }
                .help(
                    isExcludedFromMenuBar
                        ? "Excluded from menu bar upcoming events in “\(set.name)” (still shown in popover) — click to include"
                        : "Shown in menu bar upcoming events for “\(set.name)” — click to exclude"
                )
            }

            CalendarIconPickerButton(
                calendar: calendar,
                store: store,
                isRowHovering: isHoveringRow
            )
        }
        .onHover { isHoveringRow = $0 }
    }
}

private struct CalendarIconPickerButton: View {
    let calendar: YoteiCalendar
    let store: YoteiStore
    let isRowHovering: Bool

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false
    @State private var isShowingPicker = false

    private var swatchColor: Color {
        calendar.color.swiftUIColor(
            for: store.setStore.preferences.calendarColorStyle,
            colorScheme: colorScheme
        )
    }

    private var overrideValue: String? {
        store.calendarIconOverride(forCalendarID: calendar.id)
    }

    private var inheritedAccountSymbol: String? {
        store.accountSymbolName(forAccountID: calendar.accountID, accountTitle: calendar.accountTitle)
    }

    private var inheritMenuTitle: String {
        if let sym = inheritedAccountSymbol {
            return "Inherit Account (\(AccountIconCatalog.label(for: sym)))"
        }
        return "Inherit Account (Dot)"
    }

    private var customSymbol: String? {
        guard let overrideValue, !overrideValue.isEmpty else { return nil }
        return overrideValue
    }

    private var helpText: String {
        if let customSymbol {
            return "Custom icon: \(AccountIconCatalog.label(for: customSymbol)) (click to change)"
        }
        if overrideValue == "" {
            return "Dot only (click to change icon)"
        }
        return "Inheriting \(calendar.accountTitle) icon (click to customize)"
    }

    var body: some View {
        Button {
            isShowingPicker.toggle()
        } label: {
            if let customSymbol {
                HStack(spacing: 3) {
                    Image(systemName: customSymbol)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(swatchColor)
                        .frame(width: 13, alignment: .center)

                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 7, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 6)
                .frame(height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(swatchColor.opacity(isHovering || isShowingPicker ? 0.22 : 0.13))
                )
                .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                HStack(spacing: 2.5) {
                    if overrideValue == "" {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 6.5, weight: .regular))
                            .foregroundStyle(isHovering || isShowingPicker ? .secondary : .tertiary)
                            .frame(width: 13, alignment: .center)
                    } else {
                        Image(systemName: inheritedAccountSymbol ?? "circle.fill")
                            .font(.system(size: 10, weight: .regular))
                            .foregroundStyle(isHovering || isShowingPicker ? .secondary : .tertiary)
                            .opacity(isHovering || isShowingPicker ? 0.95 : (isRowHovering ? 0.75 : 0.42))
                            .frame(width: 13, alignment: .center)
                    }

                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 7, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .opacity(isHovering || isShowingPicker ? 0.9 : (isRowHovering ? 0.65 : 0.28))
                }
                .padding(.horizontal, 5)
                .frame(height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isHovering || isShowingPicker ? Color.primary.opacity(0.09) : (isRowHovering ? Color.primary.opacity(0.04) : .clear))
                )
                .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(helpText)
        .popover(isPresented: $isShowingPicker, arrowEdge: .bottom) {
            IconPickerPopoverView(
                title: "\(calendar.title) Icon",
                defaultOptionTitle: inheritMenuTitle,
                defaultOptionSymbol: inheritedAccountSymbol ?? "circle.fill",
                noneOptionTitle: "Dot Only",
                noneOptionSymbol: "circle.fill",
                selectedValue: overrideValue,
                accentColor: swatchColor,
                onSelect: { newValue in
                    store.setCalendarIcon(newValue, forCalendarID: calendar.id)
                    isShowingPicker = false
                }
            )
        }
    }
}

/// Visual SF Symbol grid popover so users can preview every icon before choosing it.
struct IconPickerPopoverView: View {
    let title: String
    let defaultOptionTitle: String
    let defaultOptionSymbol: String
    let noneOptionTitle: String
    let noneOptionSymbol: String
    let selectedValue: String?
    let accentColor: Color
    let onSelect: (String?) -> Void

    @State private var hoveredID: String?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.horizontal, 2)

            VStack(spacing: 2) {
                quickOptionRow(
                    id: "__default__",
                    title: defaultOptionTitle,
                    symbol: defaultOptionSymbol,
                    isSelected: selectedValue == nil,
                    action: { onSelect(nil) }
                )

                quickOptionRow(
                    id: "__none__",
                    title: noneOptionTitle,
                    symbol: noneOptionSymbol,
                    isSelected: selectedValue == "",
                    action: { onSelect("") }
                )
            }

            Divider()

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(AccountIconCatalog.choices) { choice in
                    let isSelected = selectedValue == choice.symbolName
                    let isHovered = hoveredID == choice.symbolName

                    Button {
                        onSelect(choice.symbolName)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: choice.symbolName)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(isSelected ? accentColor : .primary)
                                .frame(height: 18)

                            Text(choice.label)
                                .font(.system(size: 9.5, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? .primary : .secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .padding(.horizontal, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(
                                    isSelected
                                        ? accentColor.opacity(0.18)
                                        : (isHovered ? Color.primary.opacity(0.08) : Color.primary.opacity(0.035))
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(
                                    isSelected ? accentColor.opacity(0.75) : Color.clear,
                                    lineWidth: 1.25
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        hoveredID = hovering ? choice.symbolName : (hoveredID == choice.symbolName ? nil : hoveredID)
                    }
                    .help(choice.label)
                }
            }
        }
        .padding(12)
        .frame(width: 268)
    }

    private func quickOptionRow(
        id: String,
        title: String,
        symbol: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredID == id
        return Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: symbol == "circle.fill" ? 8 : 11.5, weight: .medium))
                    .foregroundStyle(isSelected ? accentColor : .secondary)
                    .frame(width: 16, alignment: .center)

                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(accentColor)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        isSelected
                            ? accentColor.opacity(0.14)
                            : (isHovered ? Color.primary.opacity(0.07) : Color.clear)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredID = hovering ? id : (hoveredID == id ? nil : hoveredID)
        }
    }
}
