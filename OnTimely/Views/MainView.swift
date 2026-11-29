import AppKit
import SwiftUI
import SwiftData

struct MainView: View {
    @Environment(AppRuntime.self) private var runtime
    @Environment(\.openWindow) private var openWindow
    @Query(sort: \TaskItem.createdAt) private var tasks: [TaskItem]
    @Query private var notes: [NoteItem]
    @State private var planningTask: TaskItem?
    @State private var renamingTask: TaskItem?
    @State private var customSectionEditor: CustomSectionEditorRequest?
    @State private var pendingSectionDeletion: CustomSection?
    @State private var composerVisible = false
    @State private var composerFocusRequest = UUID()

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 16) {
                Text("OnTimely").font(.system(size: 20, weight: .semibold))
                    .padding(.horizontal, 12)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(spacing: 4) {
                            ForEach(AppSection.allCases.filter { $0 != .help }) { section in
                                SidebarSectionButton(section: section,
                                                     count: count(in: section),
                                                     selected: runtime.selectedCustomSectionID == nil && runtime.section == section) {
                                    runtime.section = section
                                }
                            }
                        }
                        if let sectionStore = runtime.customSectionStore {
                            if !sectionStore.sections.isEmpty {
                                Text("CUSTOM SECTIONS")
                                    .font(.system(size: 10, weight: .semibold))
                                    .tracking(0.7)
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 12)
                                    .padding(.top, 4)
                            }
                            VStack(spacing: 4) {
                                ForEach(sectionStore.sections, id: \.id) { section in
                                    CustomSectionSidebarButton(
                                        section: section,
                                        selected: runtime.selectedCustomSectionID == section.id
                                    ) {
                                        selectCustomSection(id: section.id)
                                    }
                                    .contextMenu {
                                        Button("Edit section", systemImage: "pencil") {
                                            customSectionEditor = CustomSectionEditorRequest(section: section)
                                        }
                                        Button("Delete section", systemImage: "trash", role: .destructive) {
                                            pendingSectionDeletion = section
                                        }
                                    }
                                }
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                Label("Custom sections unavailable", systemImage: "exclamationmark.triangle")
                                    .font(.system(size: 11, weight: .medium))
                                Text("Saved data was left unchanged. See the OnTimely error for details.")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .help("The local custom section data could not be loaded; its file was left unchanged.")
                        }
                        Button {
                            customSectionEditor = CustomSectionEditorRequest(section: nil)
                        } label: {
                            Label("Add section", systemImage: "plus")
                                .font(.system(size: 13, weight: .medium))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(customSectionsUnavailable ? Color.secondary : TaskStyle.coral)
                        .disabled(customSectionsUnavailable)
                        .help(customSectionsUnavailable ? "Custom sections are unavailable." : "Create a custom section")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer(minLength: 0)
                VStack(spacing: 4) {
                    SidebarSectionButton(section: .help, count: 0,
                                         selected: runtime.selectedCustomSectionID == nil && runtime.section == .help) {
                        runtime.showHelp()
                    }
                    .help("Help (⌘⇧/)")
                    SettingsLink {
                        HStack(spacing: 12) {
                            Image(systemName: "gearshape").frame(width: 20)
                            Text("Settings")
                            Spacer(minLength: 8)
                        }
                        .font(.system(size: 13)).padding(12)
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .help("Settings (⌘,)")
                }
            }
            .padding(.horizontal, 12).padding(.top, 16).padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(TaskStyle.text).background(TaskStyle.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 260)
        } detail: {
            if let sectionID = runtime.selectedCustomSectionID,
               let sectionStore = runtime.customSectionStore,
               sectionStore.sections.contains(where: { $0.id == sectionID }) {
                CustomSectionCanvasView(sectionID: sectionID, store: sectionStore, tasks: tasks,
                                        onPlan: { planningTask = $0 }, onRename: { renamingTask = $0 })
            } else {
                switch runtime.section {
                case .inbox:
                    InboxView(tasks: tasks.filter { $0.status == .inbox },
                              composerVisible: $composerVisible, focusRequest: composerFocusRequest,
                              onPlan: { planningTask = $0 }, onRename: { renamingTask = $0 })
                case .active:
                    ActiveView(tasks: tasks.filter { $0.status == .active },
                               onPlan: { planningTask = $0 }, onRename: { renamingTask = $0 })
                case .calendar:
                    TaskCalendarView(tasks: tasks,
                                     onPlan: { planningTask = $0 }, onRename: { renamingTask = $0 })
                case .notes:
                    NotesView()
                case .subscriptions:
                    SubscriptionsView()
                case .done:
                    DoneView(tasks: tasks.filter { $0.status == .completed }, onRename: { renamingTask = $0 })
                case .help:
                    HelpView()
                }
            }
        }
        .tint(TaskStyle.coral)
        .environment(\.showsNotificationNotice, tasks.contains { $0.status == .active })
        .frame(minWidth: 720, minHeight: 420)
        .sheet(item: $planningTask) { task in
            if task.isCalendarTask { ImportedTaskPlanningView(task: task) }
            else { TaskPlanningView(task: task) }
        }
        .sheet(item: $renamingTask) { task in RenameTaskView(task: task) }
        .sheet(item: $customSectionEditor) { request in
            if let sectionStore = runtime.customSectionStore {
                CustomSectionEditor(store: sectionStore, section: request.section) { savedSection in
                    selectCustomSection(id: savedSection.id)
                }
            }
        }
        .alert("OnTimely", isPresented: Binding(get: { runtime.errorMessage != nil }, set: { if !$0 { runtime.errorMessage = nil } })) {
            Button("OK") { runtime.errorMessage = nil }
        } message: { Text(runtime.errorMessage ?? "") }
        .confirmationDialog("Delete custom section?", isPresented: Binding(
            get: { pendingSectionDeletion != nil },
            set: { if !$0 { pendingSectionDeletion = nil } }
        ), titleVisibility: .visible) {
            if let section = pendingSectionDeletion {
                Button("Delete \(section.name)", role: .destructive) { deleteCustomSection(section) }
            }
            Button("Cancel", role: .cancel) { pendingSectionDeletion = nil }
        } message: {
            Text("Deleting this section also permanently removes all of its modules and their content.")
        }
        .onChange(of: runtime.section) { _, section in
            if section != .inbox { composerVisible = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showMainWindow)) { _ in openWindow(id: "main") }
        .onReceive(NotificationCenter.default.publisher(for: .focusQuickAdd)) { _ in
            composerVisible = true
            composerFocusRequest = UUID()
            openWindow(id: "main")
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
        .task { runtime.start() }
    }

    private func count(in section: AppSection) -> Int {
        switch section {
        case .inbox: tasks.filter { $0.status == .inbox }.count
        case .active: tasks.filter { $0.status == .active }.count
        case .calendar: tasks.filter { CalendarTaskSchedule(task: $0) != nil }.count
        case .notes: notes.count
        case .subscriptions: 0
        case .done: tasks.filter { $0.status == .completed }.count
        case .help: 0
        }
    }

    private func deleteCustomSection(_ section: CustomSection) {
        guard let sectionStore = runtime.customSectionStore else { return }
        do {
            try sectionStore.deleteSection(id: section.id)
            if runtime.selectedCustomSectionID == section.id {
                runtime.section = .inbox
            }
            pendingSectionDeletion = nil
        } catch {
            pendingSectionDeletion = nil
            runtime.errorMessage = "The section could not be deleted. \(error.localizedDescription)"
        }
    }

    private func selectCustomSection(id: UUID) {
        composerVisible = false
        runtime.selectedCustomSectionID = id
    }

    private var customSectionsUnavailable: Bool {
        guard let _ = runtime.customSectionStore else { return true }
        return false
    }
}

private struct CustomSectionEditorRequest: Identifiable {
    let id = UUID()
    let section: CustomSection?
}

private struct SidebarSectionButton: View {
    let section: AppSection
    let count: Int
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: section.symbol).frame(width: 20)
                Text(section.rawValue).lineLimit(1)
                Spacer(minLength: 8)
                if count > 0 { Text("\(count)").font(TaskStyle.metadata).foregroundStyle(.secondary).monospacedDigit() }
            }
            .font(.system(size: section == .help ? 13 : 14, weight: selected ? .medium : .regular))
            .padding(12)
            .foregroundStyle(selected ? TaskStyle.coral : section == .help ? Color.secondary : TaskStyle.text)
            .background(selected ? TaskStyle.selection : hovering ? TaskStyle.hover : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
        .accessibilityLabel(section == .help || section == .subscriptions ? section.rawValue : "\(section.rawValue), \(count) \(section == .notes ? "notes" : "tasks")")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

private struct CustomSectionSidebarButton: View {
    let section: CustomSection
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let image = NSImage(systemSymbolName: section.icon, accessibilityDescription: section.name) {
                    Image(nsImage: image).frame(width: 20)
                } else {
                    Text(section.icon).frame(width: 20)
                }
                Text(section.name).lineLimit(1)
                Spacer(minLength: 8)
            }
            .font(.system(size: 14, weight: selected ? .medium : .regular))
            .padding(12)
            .foregroundStyle(selected ? TaskStyle.coral : TaskStyle.text)
            .background(selected ? TaskStyle.selection : hovering ? TaskStyle.hover : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(section.name)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

struct NotificationNotice: View {
    @Environment(AppRuntime.self) private var runtime

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "bell.slash").foregroundStyle(TaskStyle.coral).accessibilityHidden(true)
            Text(runtime.permission == .denied ? "Reminders are off in System Settings." : "Enable notifications to receive reminders.")
                .font(.system(size: 12)).foregroundStyle(TaskStyle.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button(runtime.permission == .denied ? "Open Settings" : "Enable") {
                if runtime.permission == .denied { runtime.openNotificationSettings() }
                else { Task { await runtime.enableNotifications() } }
            }
            .buttonStyle(.link).font(.system(size: 12, weight: .medium))
            .disabled(runtime.isEnablingNotifications)
        }
        .padding(12)
        .background(TaskStyle.selection, in: RoundedRectangle(cornerRadius: 6))
    }
}
