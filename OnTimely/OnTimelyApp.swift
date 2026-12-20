import SwiftUI
import SwiftData

@main
struct OnTimelyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var runtime: AppRuntime
    @StateObject private var updates = AppUpdater()

    init() {
        let runtime = AppRuntime()
        _runtime = State(initialValue: runtime)
        AppDelegate.runtime = runtime
    }

    var body: some Scene {
        Window("OnTimely", id: "main") {
            if let container = runtime.container {
                AppLaunchView(updates: updates)
                    .environment(runtime)
                    .modelContainer(container)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    Text("OnTimely couldn’t open your saved data.").font(.title2)
                    Text(runtime.startupError ?? "Try opening the app again.").foregroundStyle(.secondary)
                    Text("Your saved data has been kept. Quit and reopen the app to try again.")
                }
                .padding(40)
                .frame(width: 540)
                .onAppear { updates.start() }
            }
        }
        .defaultSize(width: 1000, height: 680)
        .windowResizability(.contentMinSize)
        .commands {
            AboutCommands()
            HelpCommands(runtime: runtime)
            CommandGroup(after: .appInfo) { CheckForUpdatesButton(updates: updates) }
            CommandGroup(replacing: .newItem) {
                Button(newItemTitle) {
                    switch runtime.section {
                    case .notes where runtime.selectedCustomSectionID == nil: runtime.focusNewNote()
                    case .subscriptions where runtime.selectedCustomSectionID == nil: runtime.openSubscriptionEditor()
                    default: runtime.focusQuickAdd()
                    }
                }
                .keyboardShortcut("n")
                if let quickAdd = runtime.quickAdd {
                    Button("Quick Add…") { quickAdd.show() }
                }
            }
            CommandMenu("Tasks") {
                Button("Today") { runtime.section = .today }.keyboardShortcut("0")
                Button("Inbox") { runtime.section = .inbox }.keyboardShortcut("1")
                Button("Active") { runtime.section = .active }.keyboardShortcut("2")
                Button("Done") { runtime.section = .done }.keyboardShortcut("3")
                Button("Calendar") { runtime.section = .calendar }.keyboardShortcut("4")
                Button("Notes") { runtime.section = .notes }.keyboardShortcut("5")
                Button(AppSection.subscriptions.rawValue) { runtime.section = .subscriptions }.keyboardShortcut("6")
            }
        }
        Window("About OnTimely", id: AboutView.windowID) {
            AboutView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        Settings {
            SettingsView(updates: updates).environment(runtime).tint(TaskStyle.coral)
        }
    }

    private var newItemTitle: String {
        switch runtime.section {
        case .notes where runtime.selectedCustomSectionID == nil: "New Note"
        case .subscriptions where runtime.selectedCustomSectionID == nil: "Add Subscription"
        default: "Add Task"
        }
    }
}
