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

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 184, ideal: 214, max: 280)
        } detail: {
            detail
                .overlay(alignment: .bottom) {
                    if let completion = runtime.lastCompletion,
                       tasks.contains(where: { $0.id == completion.taskID && $0.reminderRevision == completion.id }) {
                        CompletionNotice(completion: completion)
                    }
                }
        }
        .toolbar(removing: titleItem)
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
        .onReceive(NotificationCenter.default.publisher(for: .showMainWindow)) { _ in openWindow(id: "main") }
        .task { runtime.start() }
    }

    // Leave the system sidebar toggle and window controls in place.
    private var titleItem: ToolbarDefaultItemKind? {
        if #available(macOS 15, *) { return .title }
        return nil
    }

    @ViewBuilder private var detail: some View {
        if let sectionID = runtime.selectedCustomSectionID,
           let sectionStore = runtime.customSectionStore,
           sectionStore.sections.contains(where: { $0.id == sectionID }) {
            CustomSectionCanvasView(sectionID: sectionID, store: sectionStore, tasks: tasks,
                                    onPlan: { planningTask = $0 }, onRename: { renamingTask = $0 })
        } else {
            switch runtime.section {
            case .today:
                TodayView(tasks: tasks, onPlan: { planningTask = $0 }, onRename: { renamingTask = $0 })
            case .inbox:
                InboxView(tasks: tasks.filter { $0.status == .inbox },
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

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            if #available(macOS 15, *) {
                HStack(spacing: 6) {
                    NotebookIllustration.clock.frame(width: 28, height: 28)
                    Text("OnTimely").font(.system(size: 19, weight: .bold, design: .rounded))
                }
                .padding(.horizontal, 8)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(AppSection.allCases.filter { $0 != .help }) { section in
                        SidebarSectionButton(section: section, count: count(in: section),
                                             selected: runtime.selectedCustomSectionID == nil && runtime.section == section) {
                            runtime.section = section
                        }
                    }
                    customSections
                        .padding(.top, 16)
                }
                .padding(.horizontal, 3).padding(.vertical, 3)
            }
            VStack(spacing: 2) {
                SidebarSectionButton(section: .help, count: nil,
                                     selected: runtime.selectedCustomSectionID == nil && runtime.section == .help) {
                    runtime.showHelp()
                }
                .help("Help (⌘⇧/)")
                SettingsLink {
                    HStack(spacing: 10) {
                        Image(systemName: "gearshape").frame(width: 20)
                        Text("Settings")
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 13)).foregroundStyle(TaskStyle.secondary)
                    .modifier(SidebarRow(selected: false, accent: TaskStyle.secondary))
                }
                .buttonStyle(.plain)
                .help("Settings (⌘,)")
            }
            .padding(.horizontal, 3)
        }
        .padding(.horizontal, 9).padding(.top, 14).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(TaskStyle.text).background(TaskStyle.sidebar)
    }

    @ViewBuilder private var customSections: some View {
        if let store = runtime.customSectionStore {
            VStack(spacing: 2) {
                HStack {
                    Text("My Sections")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 4)
                    Button { customSectionEditor = CustomSectionEditorRequest(section: nil) } label: {
                        Image(systemName: "plus").font(.system(size: 12, weight: .medium))
                            .frame(width: 24, height: 24).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help("Add section").accessibilityLabel("Add section")
                }
                .foregroundStyle(TaskStyle.secondary)
                .padding(.leading, 11).padding(.trailing, 5).padding(.bottom, 3)
                ForEach(store.sections) { section in
                    let selected = runtime.selectedCustomSectionID == section.id
                    Button { selectCustomSection(id: section.id) } label: {
                        HStack(spacing: 10) {
                            SectionIcon(section: section).frame(width: 20)
                            Text(section.name).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .font(.system(size: 14, weight: selected ? .medium : .regular))
                        .modifier(SidebarRow(selected: selected, accent: section.sectionColor.ink))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(section.name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .help(section.name)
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
            Label("Custom sections unavailable", systemImage: "exclamationmark.triangle")
                .font(TaskStyle.metadata).foregroundStyle(TaskStyle.secondary)
                .padding(.horizontal, 10)
                .help("The local custom section data could not be loaded. Its file was left unchanged.")
        }
    }

    private func count(in section: AppSection) -> Int? {
        switch section {
        case .inbox: tasks.filter { $0.status == .inbox }.count
        case .active: tasks.filter { $0.status == .active }.count
        case .notes: notes.count
        case .today, .calendar, .done, .subscriptions, .help: nil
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
        runtime.quickAddRequest = nil
        runtime.highlightedTaskID = nil
        runtime.selectedCustomSectionID = id
    }
}

private struct CustomSectionEditorRequest: Identifiable {
    let id = UUID()
    let section: CustomSection?
}

extension AppSection {
    var accent: Color {
        switch self {
        case .today: TaskStyle.honey
        case .inbox: TaskStyle.blue
        case .active: TaskStyle.terracotta
        case .calendar: TaskStyle.coral
        case .notes: TaskStyle.ochre
        case .subscriptions: TaskStyle.teal
        case .done: TaskStyle.sage
        case .help: TaskStyle.secondary
        }
    }
}

private struct SidebarSectionButton: View {
    let section: AppSection
    let count: Int?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                icon.frame(width: 20).foregroundStyle(section.accent)
                Text(section.rawValue).lineLimit(1)
                Spacer(minLength: 4)
                if let count, count > 0 {
                    Text("\(count)").font(TaskStyle.metadata).foregroundStyle(TaskStyle.secondary).monospacedDigit()
                }
            }
            .font(.system(size: section == .help ? 13 : 14, weight: selected ? .semibold : .regular))
            .foregroundStyle(section == .help ? TaskStyle.secondary : TaskStyle.text)
            .modifier(SidebarRow(selected: selected, accent: section.accent))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(section.rawValue)
        .accessibilityValue(count.map { "\($0) \(section == .notes ? "notes" : "tasks")" } ?? "")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    @ViewBuilder private var icon: some View {
        if section == .calendar {
            TimelineView(.everyMinute) { context in
                Text("\(Calendar.autoupdatingCurrent.component(.day, from: context.date))")
                    .font(.system(size: 10, weight: .bold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.top, 2)
                    .frame(width: 17, height: 17)
                    .overlay(alignment: .top) { Rectangle().fill(section.accent).frame(height: 3) }
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(section.accent, lineWidth: 1.3) }
            }
        } else {
            Image(systemName: section.symbol).font(.system(size: section == .help ? 14 : 16, weight: .medium))
        }
    }
}

private struct SidebarRow: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    let selected: Bool
    let accent: Color

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 10).frame(minHeight: 35)
            .background(selected ? accent.opacity(0.14) : hovering ? TaskStyle.text.opacity(0.055) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: hovering)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: selected)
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
