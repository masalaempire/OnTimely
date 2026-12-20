import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct SectionModuleContent: View {
    let module: SectionModule
    let imageURL: URL?
    let tasks: [TaskItem]
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void
    let onConfigure: () -> Void
    let onTextChange: (String) -> Bool
    let onCalendarModeChange: (SectionCalendarMode) -> Void
    let onImageImport: (URL) -> Void

    var body: some View {
        switch module.kind {
        case .text:
            SectionTextModule(text: module.text, onSave: onTextChange)
        case .picture:
            SectionPictureModule(imageURL: imageURL, onImport: onImageImport)
        case .calendar:
            SectionCalendarModule(mode: module.calendarMode, tasks: tasks,
                                  onModeChange: onCalendarModeChange, onPlan: onPlan, onRename: onRename)
        case .web:
            SectionWebModule(address: module.webURL, onConfigure: onConfigure)
        }
    }
}

private struct SectionTextModule: View {
    let text: String
    let onSave: (String) -> Bool
    @State private var draft: String
    @State private var saveFailed = false

    init(text: String, onSave: @escaping (String) -> Bool) {
        self.text = text
        self.onSave = onSave
        _draft = State(initialValue: text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            TextEditor(text: $draft)
                .font(.system(size: 14))
                .scrollContentBackground(.hidden)
                .accessibilityLabel("Module text")
                .overlay(alignment: .topLeading) {
                    if draft.isEmpty {
                        Text("Start writing…").foregroundStyle(.tertiary).font(.system(size: 14))
                            .padding(.leading, 5).padding(.top, 1).allowsHitTesting(false)
                    }
                }
            if saveFailed {
                HStack {
                    Text("Edits couldn’t be saved.").font(TaskStyle.metadata).foregroundStyle(.red)
                    Button("Retry") { save() }.buttonStyle(.link).font(TaskStyle.metadata)
                }
            }
        }
        .padding(12)
        .task(id: draft) {
            guard draft != text else { return }
            do { try await Task.sleep(for: .milliseconds(350)) }
            catch { return }
            guard !Task.isCancelled else { return }
            save()
        }
        .onDisappear { save() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { _ in save() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in save() }
    }

    private func save() {
        guard draft != text else { return }
        saveFailed = !onSave(draft)
    }
}

private struct SectionPictureModule: View {
    @Environment(AppRuntime.self) private var runtime
    let imageURL: URL?
    let onImport: (URL) -> Void
    @State private var importing = false
    @State private var image: NSImage?
    @State private var loading = false
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 10) {
            if let image {
                Image(nsImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("Imported picture")
            } else if loading {
                ProgressView("Loading picture…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo").font(.system(size: 28)).foregroundStyle(.secondary)
                    Text(failure ?? "Add a picture from your Mac.")
                        .font(TaskStyle.metadata).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Button(imageURL == nil ? "Choose picture…" : "Replace picture…") { importing = true }
                .buttonStyle(QuietButtonStyle()).accessibilityLabel("Import a picture into this module")
        }
        .padding(12)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { onImport(url) }
            case .failure(let error):
                runtime.errorMessage = "The picture couldn’t be selected. \(error.localizedDescription)"
            }
        }
        .task(id: imageURL) {
            image = nil
            failure = nil
            guard let imageURL else { loading = false; return }
            loading = true
            // Decode a bounded preview off the main actor; the original managed image remains intact.
            let preview = await Task.detached(priority: .userInitiated) {
                guard let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil) else { return nil as CGImage? }
                let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                               kCGImageSourceThumbnailMaxPixelSize: 2_048,
                                               kCGImageSourceCreateThumbnailWithTransform: true]
                return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            }.value
            guard !Task.isCancelled else { return }
            if let preview { image = NSImage(cgImage: preview, size: .zero) }
            else { failure = "This picture couldn’t be loaded. Choose another image to replace it." }
            loading = false
        }
    }
}

private struct SectionCalendarModule: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let mode: SectionCalendarMode
    let tasks: [TaskItem]
    let onModeChange: (SectionCalendarMode) -> Void
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void
    @State private var month = Date.now
    @State private var selectedDay = Date.now

    private var schedules: [CalendarTaskSchedule] { tasks.compactMap { CalendarTaskSchedule(task: $0) } }
    private var selectedSchedules: [CalendarTaskSchedule] {
        TaskCalendarLayout.schedules(schedules, on: selectedDay, calendar: calendar)
    }
    private var monthSchedules: [CalendarTaskSchedule] {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        return schedules.filter { $0.clipped(to: interval) != nil }.sorted {
            $0.start == $1.start ? $0.end < $1.end : $0.start < $1.start
        }
    }
    private var weekdays: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { symbols[($0 + calendar.firstWeekday - 1) % 7] }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button { changeMonth(-1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Previous month")
                Text(month.formatted(.dateTime.month(.wide).year())).font(.system(size: 13, weight: .semibold))
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Button("Today") { month = .now; selectedDay = .now }
                Button { changeMonth(1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("Next month")
            }.buttonStyle(.plain)
            Picker("Calendar view", selection: Binding(get: { mode }, set: { onModeChange($0) })) {
                Text("Month").tag(SectionCalendarMode.month)
                Text("Agenda").tag(SectionCalendarMode.agenda)
            }.pickerStyle(.segmented).labelsHidden()
            ScrollView {
                if mode == .month {
                    monthGrid
                        .id(calendar.dateInterval(of: .month, for: month)?.start)
                        .transition(.opacity)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: month)
                    VStack(alignment: .leading, spacing: 7) {
                        Text(selectedDay.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                            .font(.system(size: 12, weight: .semibold)).padding(.top, 9)
                        if selectedSchedules.isEmpty { emptyMessage("No planned tasks on this day.") }
                        ForEach(selectedSchedules) { schedule in taskRow(schedule, showsDate: false) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if monthSchedules.isEmpty { emptyMessage("No planned tasks this month.") }
                        ForEach(monthSchedules) { schedule in taskRow(schedule, showsDate: true) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }.padding(12)
    }

    private var monthGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 7), spacing: 3) {
            ForEach(0..<7, id: \.self) { index in
                Text(weekdays[index]).font(.system(size: 10)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 3)
            }
            ForEach(TaskCalendarLayout.days(in: month, calendar: calendar), id: \.self) { day in
                let planned = TaskCalendarLayout.schedules(schedules, on: day, calendar: calendar)
                let selected = calendar.isDate(day, inSameDayAs: selectedDay)
                Button { selectedDay = day } label: {
                    VStack(spacing: 3) {
                        Text("\(calendar.component(.day, from: day))")
                            .font(.system(size: 11, weight: calendar.isDateInToday(day) ? .bold : .regular))
                        HStack(spacing: 2) {
                            ForEach(planned.prefix(3)) { schedule in
                                Circle().fill(CalendarTaskAppearance.color(schedule.task, now: .now)).frame(width: 4, height: 4)
                            }
                        }.frame(height: 5)
                    }
                    .frame(maxWidth: .infinity, minHeight: 33)
                    .foregroundStyle(calendar.isDate(day, equalTo: month, toGranularity: .month) ? TaskStyle.text : Color.secondary)
                    .background(selected ? TaskStyle.selection : TaskStyle.hover.opacity(0.5), in: RoundedRectangle(cornerRadius: 4))
                }.buttonStyle(.plain)
                    .accessibilityLabel("\(day.formatted(date: .complete, time: .omitted)), \(planned.count) planned tasks")
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func taskRow(_ schedule: CalendarTaskSchedule, showsDate: Bool) -> some View {
        CalendarTaskButton(task: schedule.task, onPlan: onPlan, onRename: onRename) {
            HStack(alignment: .top, spacing: 7) {
                RoundedRectangle(cornerRadius: 2).fill(CalendarTaskAppearance.color(schedule.task, now: .now))
                    .frame(width: 3)
                VStack(alignment: .leading, spacing: 3) {
                    Text(schedule.task.title).font(.system(size: 12, weight: .medium)).lineLimit(2)
                    Text(showsDate ? schedule.end.formatted(.dateTime.month(.abbreviated).day().hour().minute())
                         : "Due \(schedule.end.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if schedule.task.status == .completed { Image(systemName: "checkmark").font(.system(size: 10)) }
            }
            .padding(8).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .background(TaskStyle.hover, in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
    }

    private func emptyMessage(_ message: String) -> some View {
        Text(message).font(TaskStyle.metadata).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
    }

    private func changeMonth(_ offset: Int) {
        guard let date = calendar.date(byAdding: .month, value: offset, to: month) else { return }
        month = date
        selectedDay = calendar.dateInterval(of: .month, for: date)?.start ?? date
    }
}

private enum SectionWebLoadState: Equatable {
    case idle, loading, loaded, failed(String)
}

private struct SectionWebModule: View {
    @Environment(\.openURL) private var openURL
    let address: String
    let onConfigure: () -> Void
    @State private var status = SectionWebLoadState.idle
    @State private var reloadID = UUID()

    private var url: URL? { SectionModule.validatedWebURL(address) }

    var body: some View {
        if let url {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    if status == .loading { ProgressView().controlSize(.small) }
                    Text(url.host ?? url.absoluteString).font(.system(size: 11)).foregroundStyle(.secondary)
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    Button { reloadID = UUID() } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("Reload website")
                    Button { openURL(url) } label: { Image(systemName: "arrow.up.right.square") }
                        .accessibilityLabel("Open website in browser")
                }.buttonStyle(.plain).padding(9)
                TaskSeparator()
                ZStack {
                    SectionEmbeddedWebView(url: url, reloadID: reloadID, status: $status)
                    if case .failed(let message) = status {
                        VStack(spacing: 10) {
                            Image(systemName: "globe.badge.chevron.backward").font(.system(size: 25)).foregroundStyle(.secondary)
                            Text(message).font(TaskStyle.metadata).multilineTextAlignment(.center)
                            Button("Try again") { reloadID = UUID() }.buttonStyle(QuietButtonStyle())
                            Button("Open in browser") { openURL(url) }.buttonStyle(.link)
                        }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(TaskStyle.content)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            VStack(spacing: 10) {
                Image(systemName: "globe").font(.system(size: 28)).foregroundStyle(.secondary)
                Text(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? "Add a website to embed here." : "This address is invalid. Use a complete http:// or https:// website URL.")
                    .font(TaskStyle.metadata).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Set website URL…", action: onConfigure).buttonStyle(QuietButtonStyle())
            }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct SectionEmbeddedWebView: NSViewRepresentable {
    let url: URL
    let reloadID: UUID
    @Binding var status: SectionWebLoadState

    func makeCoordinator() -> Coordinator { Coordinator(status: $status) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.status = $status
        if context.coordinator.requestedURL != url {
            context.coordinator.requestedURL = url
            context.coordinator.reloadID = reloadID
            view.load(URLRequest(url: url))
        } else if context.coordinator.reloadID != reloadID {
            context.coordinator.reloadID = reloadID
            view.load(URLRequest(url: url))
        }
    }

    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        view.navigationDelegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var status: Binding<SectionWebLoadState>
        var requestedURL: URL?
        var reloadID: UUID?

        init(status: Binding<SectionWebLoadState>) { self.status = status }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            status.wrappedValue = .loading
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            status.wrappedValue = .loaded
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            fail(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            fail(error)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            status.wrappedValue = .failed("The website stopped responding. Try reloading it or open it in your browser.")
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url,
                  SectionModule.validatedWebURL(url.absoluteString) != nil else {
                decisionHandler(.cancel)
                return
            }
            if navigationAction.targetFrame == nil {
                if navigationAction.navigationType == .linkActivated { NSWorkspace.shared.open(url) }
                decisionHandler(.cancel)
            } else { decisionHandler(.allow) }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void) {
            if navigationResponse.isForMainFrame,
               let response = navigationResponse.response as? HTTPURLResponse, response.statusCode >= 400 {
                status.wrappedValue = .failed("The website returned an error (\(response.statusCode)). Try again or open it in your browser.")
                decisionHandler(.cancel)
            } else { decisionHandler(.allow) }
        }

        private func fail(_ error: Error) {
            guard (error as NSError).code != NSURLErrorCancelled else { return }
            status.wrappedValue = .failed("The website couldn’t load. \(error.localizedDescription)")
        }
    }
}
