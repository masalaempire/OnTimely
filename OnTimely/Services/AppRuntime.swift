import AppKit
import Foundation
import Observation
import SwiftData

enum AppSection: String, CaseIterable, Identifiable {
    case today = "Today", inbox = "Inbox", active = "Active", calendar = "Calendar", notes = "Notes"
    case subscriptions = "Payments", done = "Done"
    case help = "Help"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .today: "sun.max.fill"
        case .inbox: "tray"
        case .active: "clock.fill"
        case .calendar: "calendar"
        case .notes: "book.closed.fill"
        case .subscriptions: "wallet.pass.fill"
        case .done: "checkmark.circle.fill"
        case .help: "questionmark.circle"
        }
    }
}

enum ReminderDefaults {
    static var intervalMinutes: Int {
        let value = UserDefaults.standard.integer(forKey: "reminderIntervalMinutes")
        return (1...60).contains(value) ? value : 10
    }
    static var bufferMinutes: Int {
        guard UserDefaults.standard.object(forKey: "safetyBufferMinutes") != nil else { return 30 }
        return max(0, min(10_080, UserDefaults.standard.integer(forKey: "safetyBufferMinutes")))
    }
    static var submissionLeadMinutes: Int {
        let value = UserDefaults.standard.integer(forKey: "submissionLeadMinutes")
        return (1...1_440).contains(value) ? value : 30
    }
}

struct CalendarImportRequest: Identifiable {
    let id = UUID()
    let link: String
}

struct SubscriptionEditorRequest: Identifiable {
    let id = UUID()
    let subscriptionID: UUID?
}

extension Notification.Name {
    static let showMainWindow = Notification.Name("OnTimely.showMainWindow")
}

// The standalone website renderer supplies a local-only runtime in scripts/WebsitePreview.
#if !WEBSITE_PREVIEW
@MainActor
@Observable
final class AppRuntime {
    let container: ModelContainer?
    let store: TaskStore?
    let quickAdd: QuickAddController?
    let noteStore: NoteStore?
    let subscriptionStore: SubscriptionStore?
    let calendarImports: CalendarImportService?
    let customSectionStore: CustomSectionStore?
    let startupError: String?
    let notifications: NotificationManager
    var section: AppSection = .today {
        didSet {
            selectedCustomSectionID = nil
            if section != .inbox { quickAddRequest = nil }
            if section != .active { highlightedTaskID = nil }
        }
    }
    var selectedCustomSectionID: UUID?
    var permission: NotificationPermission = .unknown
    var errorMessage: String?
    var highlightedTaskID: UUID?
    var lastCompletion: TaskCompletion?
    var isEnablingNotifications = false
    var quickAddRequest: UUID?
    var newNoteRequest: UUID?
    var subscriptionEditorRequest: SubscriptionEditorRequest?
    var calendarImportRequests: [CalendarImportRequest] = []

    @ObservationIgnored var openMainWindow: (@MainActor () -> Void)?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var calendarTimer: Timer?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var activity: NSObjectProtocol?
    @ObservationIgnored private var refreshing = false
    @ObservationIgnored private var refreshAgain = false
    @ObservationIgnored private var refreshWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var started = false

    init() {
        var customSectionLoadError: String?
        do {
            customSectionStore = try CustomSectionStore()
        } catch {
            customSectionStore = nil
            customSectionLoadError = error.localizedDescription
        }

        do {
            let container = try AppPersistence.makeContainer()
            self.container = container
            let taskStore = TaskStore(context: container.mainContext)
            store = taskStore
            quickAdd = QuickAddController(store: taskStore)
            noteStore = NoteStore(context: container.mainContext)
            subscriptionStore = SubscriptionStore(context: container.mainContext)
            calendarImports = CalendarImportService(store: taskStore)
            startupError = nil
        } catch {
            container = nil
            store = nil
            quickAdd = nil
            noteStore = nil
            subscriptionStore = nil
            calendarImports = nil
            startupError = error.localizedDescription
        }
        notifications = NotificationManager()
        if let customSectionLoadError {
            errorMessage = "Custom sections are unavailable because their local data could not be loaded. The saved data was left unchanged. \(customSectionLoadError)"
        }
        notifications.onAction = { [weak self] payload in await self?.handle(payload) }
        notifications.shouldPresent = { [weak self] payload in self?.isValid(payload, foreground: true) ?? false }
        notifications.isCurrentSubscription = { [weak self] payload in self?.isCurrent(payload) ?? false }
        notifications.onSubscriptionOpen = { [weak self] payload in
            guard let self, self.matchesSubscription(payload) else { return }
            self.openSubscriptionEditor(subscriptionID: payload.subscriptionID)
        }
        calendarImports?.onTasksChanged = { [weak self] in await self?.refresh() }
    }

    func start() {
        guard !started else { return }
        started = true
        quickAdd?.registerShortcut()
        // The lightweight app keeps refilling its notification queue when its window is closed.
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep], reason: "Keep deadline reminders scheduled")
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.refresh() }
        }
        calendarTimer = Timer.scheduledTimer(withTimeInterval: 15 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.calendarImports?.refreshSubscriptions() }
        }
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refresh()
                await self?.calendarImports?.refreshSubscriptions()
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.refresh() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refresh()
                await self?.calendarImports?.refreshSubscriptions()
            }
        })
        Task { @MainActor [weak self] in
            await self?.refresh()
            await self?.calendarImports?.refreshSubscriptions()
        }
    }

    func refresh() async {
        // Serialize async center operations; a state change during an await triggers another pass.
        if refreshing {
            refreshAgain = true
            await withCheckedContinuation { refreshWaiters.append($0) }
            return
        }
        refreshing = true
        defer {
            refreshing = false
            let waiters = refreshWaiters
            refreshWaiters.removeAll()
            for waiter in waiters { waiter.resume() }
        }
        repeat {
            refreshAgain = false
            do {
                permission = await notifications.permission()
                guard let store else { return }
                var taskEvents: [ReminderEvent] = []
                var subscriptionReminders: [SubscriptionReminder] = []
                if permission == .allowed {
                    let snapshots = try store.allTasks().map(\.snapshot)
                    let subscriptions = try subscriptionStore?.all() ?? []
                    (taskEvents, subscriptionReminders) = reminderQueue(tasks: snapshots, subscriptions: subscriptions, now: .now)
                }
                try await notifications.synchronize(events: taskEvents, subscriptionReminders: subscriptionReminders) { [weak self] payload in
                    self?.permission == .allowed && self?.isValid(payload, foreground: true) == true
                }
                await notifications.removeObsoleteDelivered { [weak self] in self?.isValid($0, foreground: false) ?? false }
            } catch { errorMessage = "Reminders could not be updated. \(error.localizedDescription)" }
        } while refreshAgain
    }

    func enableNotifications() async {
        guard !isEnablingNotifications else { return }
        isEnablingNotifications = true
        defer { isEnablingNotifications = false }
        do {
            permission = try await notifications.requestPermission()
            await refresh()
        } catch { errorMessage = "Notifications could not be enabled. \(error.localizedDescription)" }
    }

    @discardableResult
    func perform(_ operation: (TaskStore) throws -> Void) -> Bool {
        guard let store else { return false }
        do {
            try operation(store)
            Task { await refresh() }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func activate(_ task: TaskItem, plan: TaskPlan) -> Bool {
        guard perform({ try $0.activate(task, plan: plan) }) else { return false }
        let staysOnToday = section == .today && TaskFormatting.group(task.snapshot, now: .now).isToday
        if section != .calendar && !staysOnToday { section = .active }
        Task {
            if await notifications.permission() == .notRequested { await enableNotifications() }
            else { await refresh() }
        }
        return true
    }

    func focusQuickAdd() {
        section = .inbox
        // Keep the request until entry closes, including when ⌘N reopens a closed window.
        quickAddRequest = UUID()
        openMainWindow?()
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func focusNewNote() {
        section = .notes
        newNoteRequest = UUID()
        openMainWindow?()
        NotificationCenter.default.post(name: .showMainWindow, object: nil)
    }

    func openSubscriptionEditor(subscriptionID: UUID? = nil) {
        section = .subscriptions
        subscriptionEditorRequest = SubscriptionEditorRequest(subscriptionID: subscriptionID)
        openMainWindow?()
        NotificationCenter.default.post(name: .showMainWindow, object: nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func subscriptionSaved() async {
        if await notifications.permission() == .notRequested { await enableNotifications() }
        else { await refresh() }
    }

    func showHelp() {
        section = .help
        openMainWindow?()
        NotificationCenter.default.post(name: .showMainWindow, object: nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func requestCalendarImport(link: String = "") {
        if !calendarImportRequests.contains(where: { $0.link == link }) {
            calendarImportRequests.append(CalendarImportRequest(link: link))
        }
        section = .calendar
        openMainWindow?()
        NotificationCenter.default.post(name: .showMainWindow, object: nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func openCalendarURL(_ url: URL) {
        guard url.scheme?.lowercased() == "webcal" else { return }
        requestCalendarImport(link: url.absoluteString)
    }

    func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    private func reminderQueue(tasks: [TaskSnapshot], subscriptions: [TrackedSubscription],
                               now: Date) -> ([ReminderEvent], [SubscriptionReminder]) {
        let taskEvents = ReminderScheduler.queue(for: tasks, now: now).events
        let batches: [[SubscriptionReminder]] = subscriptions.map { subscription in
            subscription.schedule.upcomingReminders(after: now, configuredAt: subscription.reminderConfiguredAt,
                                                    leadDays: subscription.leadDays, limit: 4).map { date in
                SubscriptionReminder(payload: SubscriptionReminderPayload(subscriptionID: subscription.id,
                                                                           revision: subscription.reminderRevision,
                                                                           dueDay: date.dueDay),
                                     name: subscription.name, fireDate: date.fireDate)
            }
        }
        let limit = ReminderScheduler.queueLimit
        let allReminders = batches.flatMap { $0 }
        let all = allReminders.sorted { left, right in
            if left.fireDate != right.fireDate { return left.fireDate < right.fireDate }
            return left.id < right.id
        }
        // A long series of overdue task alerts should not crowd out each subscription's next alert.
        let firstIDs = Set(batches.compactMap { $0.first?.id })
        let primary = Array(all.filter { firstIDs.contains($0.id) }.prefix(taskEvents.isEmpty ? limit : limit / 2))
        let keptTasks = Array(taskEvents.prefix(limit - primary.count))
        let primaryIDs = Set(primary.map(\.id))
        let extra = all.filter { !primaryIDs.contains($0.id) }.prefix(limit - primary.count - keptTasks.count)
        return (keptTasks, primary + Array(extra))
    }

    private func matchesSubscription(_ payload: SubscriptionReminderPayload) -> Bool {
        (try? subscriptionStore?.subscription(id: payload.subscriptionID))?.reminderRevision == payload.revision
    }

    private func isCurrent(_ payload: SubscriptionReminderPayload) -> Bool {
        permission == .allowed && payload.dueDay >= SubscriptionSchedule.billingDay(containing: .now)
            && matchesSubscription(payload)
    }

    private func isValid(_ payload: NotificationPayload, foreground: Bool) -> Bool {
        guard let task = try? store?.task(id: payload.taskID), task.status == .active,
              task.reminderRevision == payload.revision else { return false }
        let snapshot = task.snapshot
        if snapshot.isConfirmed(payload.phase) { return false }
        if snapshot.snoozedPhase == payload.phase, let until = snapshot.snoozedUntil, until > .now { return false }
        // Preserve the independent latest checkpoint for short tasks with overlapping phases.
        if payload.phase == .latestStart, let latest = snapshot.latestSafeStartDate,
           abs(latest.timeIntervalSinceNow) < 60 { return true }
        if foreground {
            let phase = snapshot.phase(at: .now)
            return phase == payload.phase
        }
        return snapshot.phase(at: .now) == payload.phase
    }

    private func handle(_ payload: NotificationPayload) async {
        // Done remains usable from an older delivered phase, but never from an older plan revision.
        guard let store else { return }
        do {
            guard let task = try store.applyReminderAction(taskID: payload.taskID, revision: payload.revision,
                                                          action: payload.action) else { await refresh(); return }
            if payload.action == .open {
                section = .active
                highlightedTaskID = task.id
                openMainWindow?()
                NSApplication.shared.activate(ignoringOtherApps: true)
                NotificationCenter.default.post(name: .showMainWindow, object: nil)
            }
            await refresh()
        } catch { errorMessage = "The notification action could not be saved. \(error.localizedDescription)" }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static var runtime: AppRuntime?

    func application(_ application: NSApplication, open urls: [URL]) {
        // Keep links in memory until the user previews and confirms the subscription.
        for url in urls { Self.runtime?.openCalendarURL(url) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let iconURL = Bundle.main.url(forResource: "OnTimely", withExtension: "icns"),
           let icon = NSImage(contentsOf: iconURL) {
            NSApplication.shared.applicationIconImage = icon
        }
        Self.runtime?.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        Self.runtime?.quickAdd?.unregisterShortcut()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let runtime = Self.runtime else { return .terminateNow }
        Task {
            await runtime.refresh()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { NotificationCenter.default.post(name: .showMainWindow, object: nil) }
        return true
    }
}
#endif
