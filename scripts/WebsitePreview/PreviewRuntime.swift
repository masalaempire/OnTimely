import Foundation
import Observation
import SwiftData

/// Compiled only by the screenshot tool. There is no live container or service fallback.
@MainActor @Observable
final class AppRuntime {
    let container: ModelContainer
    let customSectionStore: CustomSectionStore?
    let noteStore: NoteStore?
    let subscriptionStore: SubscriptionStore?
    private let tasks: TaskStore

    var section: AppSection = .help {
        didSet {
            selectedCustomSectionID = nil
            quickAddRequest = nil
        }
    }
    var selectedCustomSectionID: UUID?
    var planningTask: TaskItem?

    func showSamplePlan() throws {
        let active = try tasks.allTasks().filter { $0.status == .active && !$0.hasConfirmedWorking }
        guard let next = TaskFormatting.sortedActive(active, now: .now).first else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedDescriptionKey: "Missing sample plan"])
        }
        planningTask = next
    }

    var highlightedTaskID: UUID?
    var lastCompletion: TaskCompletion?
    var quickAddRequest: UUID?
    var newNoteRequest: UUID?
    var subscriptionEditorRequest: SubscriptionEditorRequest?
    var errorMessage: String?

    init(scratch: URL) throws {
        let schema = Schema([TaskItem.self, NoteItem.self, TrackedSubscription.self, CalendarSubscription.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        self.container = container
        let context = container.mainContext
        tasks = TaskStore(context: context)
        noteStore = NoteStore(context: context)
        subscriptionStore = SubscriptionStore(context: context)
        let sections = try CustomSectionStore(directoryURL: scratch.appendingPathComponent("Sections"))
        customSectionStore = sections
        try SampleData.populate(context, sections: sections)
    }

    @discardableResult
    func perform(_ operation: (TaskStore) throws -> Void) -> Bool {
        do {
            try operation(tasks)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func activate(_ task: TaskItem, plan: TaskPlan) -> Bool {
        perform { try $0.activate(task, plan: plan) }
    }

    func focusQuickAdd() { quickAddRequest = UUID() }
    func showHelp() { section = .help }

    // MainView and its sheets use these hooks. The tool never registers system services.
    enum Permission { case allowed, denied, notRequested, unknown }
    let permission = Permission.allowed
    let isEnablingNotifications = false
    struct ShortcutInfo {
        let shortcutError: String?
        struct Shortcut { let label: String }
        let shortcut: Shortcut
    }
    let quickAdd: ShortcutInfo? = nil
    func start() {}
    func refresh() async {}
    func enableNotifications() async {}
    func openNotificationSettings() {}
    func subscriptionSaved() async {}
    func requestCalendarImport() { errorMessage = "Calendar imports are disabled in website previews." }
}

/// All examples use USD. No exchange-rate cache or network requests.
struct SpendingExchangeRates {
    let table: CurrencyRateTable? = nil
    let isRefreshing = false
    let refreshFailed = true
    func refresh(force: Bool = false) async {}
}
