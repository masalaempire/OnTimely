import AppKit
import SwiftUI

struct AboutCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About OnTimely") { openWindow(id: AboutView.windowID) }
        }
    }
}

struct AboutView: View {
    static let windowID = "about"
    @State private var showingLicenses = false

    private static let repositoryURL = URL(string: "https://github.com/masalaempire/OnTimely")!
    private static let websiteURL = URL(string: "https://ontimely.simonlm.one")!

    private var appIcon: NSImage {
        if let url = Bundle.main.url(forResource: "OnTimely", withExtension: "icns"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        return NSApplication.shared.applicationIconImage
    }

    private var version: String {
        let release = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        switch (release, build) {
        case let (release?, build?): return "Version \(release) (\(build))"
        case let (release?, nil): return "Version \(release)"
        default: return "Development build"
        }
    }

    private var copyright: String {
        let notice = Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String
        guard let notice, !notice.isEmpty else { return "Copyright © 2026 SimonLM." }
        // Keep Finder's year and owner, with the license terms on their own line here.
        return notice.replacingOccurrences(of: " All rights reserved.", with: "")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 36) {
                VStack(spacing: 18) {
                    Image(nsImage: appIcon)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 224, height: 224)
                        .accessibilityHidden(true)
                    Text(version)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                .frame(width: 224)

                VStack(alignment: .leading, spacing: 0) {
                    Text("OnTimely")
                        .font(.system(size: 40, weight: .semibold, design: .rounded))
                        .accessibilityAddTraits(.isHeader)
                    TaskSeparator().padding(.top, 24)

                    Text("Concept & Development")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.top, 24)
                    Text("SimonLM")
                        .font(.system(size: 25, weight: .medium))
                        .padding(.top, 5)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(verbatim: copyright)
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("Licensed under the")
                            Button("MIT License") { showingLicenses = true }
                                .buttonStyle(.link)
                                .help("Read the MIT License and third-party notices")
                        }
                    }
                    .font(TaskStyle.metadata)
                    .foregroundStyle(TaskStyle.secondary)
                    .padding(.top, 14)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .textSelection(.enabled)
            }
            .padding(.horizontal, 36)
            .padding(.top, 48)
            .padding(.bottom, 32)
            .frame(maxHeight: .infinity)

            TaskSeparator()
            HStack(spacing: 24) {
                AboutLink(title: "GitHub", symbol: "chevron.left.forwardslash.chevron.right", destination: Self.repositoryURL)
                AboutLink(title: "Website", symbol: "safari", destination: Self.websiteURL)
                Spacer()
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 18)
            .background(TaskStyle.sidebar)
        }
        .frame(width: 700, height: 410)
        .foregroundStyle(TaskStyle.text)
        .background(TaskStyle.content)
        .tint(TaskStyle.coral)
        .sheet(isPresented: $showingLicenses) { AboutLicensesView() }
    }
}

private struct AboutLicensesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selection = License.onTimely

    private enum License: String, CaseIterable {
        case onTimely = "OnTimely"
        case sparkle = "Sparkle"

        var contents: String? {
            let file = self == .onTimely ? "LICENSE" : "Sparkle-LICENSE"
            let ext = self == .onTimely ? nil : "txt"
            guard let url = Bundle.main.url(forResource: file, withExtension: ext) else { return nil }
            return try? String(contentsOf: url, encoding: .utf8)
        }

        var webURL: URL {
            switch self {
            case .onTimely: URL(string: "https://opensource.org/license/mit")!
            case .sparkle: URL(string: "https://github.com/sparkle-project/Sparkle/blob/2.10.0/LICENSE")!
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Licenses").font(TaskStyle.subheading).accessibilityAddTraits(.isHeader)
                Spacer()
                Picker("License", selection: $selection) {
                    ForEach(License.allCases, id: \.self) { license in
                        Text(license.rawValue).tag(license)
                    }
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 200)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(QuietButtonStyle()).keyboardShortcut(.defaultAction)
            }
            if let contents = selection.contents {
                ScrollView {
                    Text(verbatim: contents)
                        .font(.system(size: 12, design: .monospaced))
                        .lineSpacing(2).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(selection)
            } else {
                Link("Read the \(selection.rawValue) license online", destination: selection.webURL)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(20)
        .frame(width: 640, height: 390)
        .foregroundStyle(TaskStyle.text)
        .background(TaskStyle.content)
        .tint(TaskStyle.coral)
        .onExitCommand { dismiss() }
    }
}

private struct AboutLink: View {
    let title: String
    let symbol: String
    let destination: URL
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        Link(destination: destination) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 36, height: 36)
                    .background(hovering ? TaskStyle.selection : .clear, in: Circle())
                    .overlay { Circle().strokeBorder(isFocused ? TaskStyle.coral : TaskStyle.separator, lineWidth: isFocused ? 2 : 1) }
                    .accessibilityHidden(true)
                Text(title).font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(hovering || isFocused ? TaskStyle.coral : TaskStyle.text)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("\(title), opens in your browser")
        .help(destination.absoluteString)
    }
}

#Preview {
    AboutView()
}
