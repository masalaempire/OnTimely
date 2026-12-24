import AppKit
import ScreenCaptureKit
import SwiftUI
import SwiftData

@main
struct WebsitePreview: App {
    private let runtime: AppRuntime
    private let scratch: URL
    @State private var started = false

    init() {
        precondition(Bundle.main.bundleIdentifier == "local.ontimely.WebsitePreview")
        let scratch = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        precondition(scratch.lastPathComponent.hasPrefix("OnTimelyPreview."))
        self.scratch = scratch
        do {
            runtime = try AppRuntime(scratch: scratch)
        } catch {
            fatalError("Could not prepare isolated preview: \(error)")
        }
    }

    var body: some Scene {
        Window("OnTimely", id: "main") {
            @Bindable var preview = runtime
            MainView()
                .sheet(item: $preview.planningTask) { TaskPlanningView(task: $0) }
                .environment(runtime)
                .modelContainer(runtime.container)
                .scrollIndicators(.hidden)
                .task {
                    guard !started else { return }
                    started = true
                    do {
                        try await render()
                        exit(0)
                    } catch {
                        print("Preview failed: \(error)")
                        exit(1)
                    }
                }
        }
        .defaultSize(width: 1120, height: 864)
        .restorationBehavior(.disabled)
    }

    private func render() async throws {
        try await Task.sleep(for: .milliseconds(600))
        guard let window = NSApp.windows.first(where: { $0.title == "OnTimely" }) else { throw CocoaError(.fileNoSuchFile) }
        window.ignoresMouseEvents = true
        window.setContentSize(NSSize(width: 1120, height: 864))
        window.titlebarAppearsTransparent = true
        // Avoid hover states without moving the user's pointer. AppKit needs the
        // full window on the display when positioning an attached sheet.
        let display = window.screen?.frame ?? window.frame
        let edge = NSPoint(x: display.maxX - 2, y: display.minY)
        let screens: [AppSection] = [.today, .inbox, .active, .calendar, .notes, .subscriptions, .done]
        for dark in [false, true] {
            let folder = scratch.appendingPathComponent(dark ? "images/dark" : "images/light")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            window.setFrameOrigin(edge)
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            for section in screens {
                runtime.section = section
                try await capture(window, to: folder, name: section.rawValue.lowercased(), dark: dark)
            }
            runtime.selectedCustomSectionID = runtime.customSectionStore?.sections.first?.id
            try await capture(window, to: folder, name: "sections", dark: dark)

            window.center()
            window.orderFront(nil)
            runtime.section = .active
            try await Task.sleep(for: .milliseconds(400))
            try await capture(window, to: folder, name: "plan", dark: dark)
            runtime.planningTask = nil
            try await Task.sleep(for: .milliseconds(450))
        }
    }

    private func capture(_ window: NSWindow, to folder: URL, name: String, dark: Bool) async throws {
        window.makeFirstResponder(nil)
        try await Task.sleep(for: .milliseconds(800))
        // Never enumerate the desktop or capture an unrelated app, even if a window title matches.
        let content = try await SCShareableContent.currentProcess
        guard let ownWindow = content.windows.first(where: { $0.windowID == window.windowNumber }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let filter = SCContentFilter(desktopIndependentWindow: ownWindow)
        if name == "plan" {
            try runtime.showSamplePlan()
            try await Task.sleep(for: .milliseconds(950))
        }
        let config = SCStreamConfiguration()
        config.width = Int(window.frame.width * 2)
        config.height = Int(window.frame.height * 2)
        config.colorSpaceName = CGColorSpace.sRGB
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        config.includeChildWindows = runtime.planningTask != nil
        let image: CGImage
        do {
            image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        } catch {
            // WindowServer can briefly reject a capture while a sheet is animating.
            try await Task.sleep(for: .milliseconds(600))
            image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        }
        let bitmap = NSBitmapImageRep(cgImage: image)
        // Catch incomplete frames and stale appearances before exporting.
        guard let background = bitmap.colorAt(x: image.width - 40, y: image.height / 2)?.usingColorSpace(.sRGB),
              background.alphaComponent > 0.95, (background.greenComponent < 0.5) == dark,
              let png = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "Invalid frame for \(name)"])
        }
        try png.write(to: folder.appendingPathComponent(name + ".png"))
        print("Rendered \(name) at \(bitmap.pixelsWide) × \(bitmap.pixelsHigh)")
    }
}
