import SwiftUI

struct SectionModuleEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: SectionModule
    @State private var saveFailed = false
    let onSave: (SectionModule) -> Bool

    init(module: SectionModule, onSave: @escaping (SectionModule) -> Bool) {
        _draft = State(initialValue: module)
        self.onSave = onSave
    }

    private var invalidURL: Bool {
        !draft.webURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && SectionModule.validatedWebURL(draft.webURL) == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Configure \(SectionModuleDisplay.title(draft.kind).lowercased())")
                .font(.system(size: 20, weight: .semibold))
            VStack(alignment: .leading, spacing: 7) {
                Text("Title").font(TaskStyle.metadata)
                TextField(SectionModuleDisplay.title(draft.kind), text: $draft.title)
                    .textFieldStyle(.roundedBorder).accessibilityLabel("Module title")
            }
            if draft.kind == .web {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Website URL").font(TaskStyle.metadata)
                    TextField("https://example.com", text: $draft.webURL)
                        .textFieldStyle(.roundedBorder).accessibilityLabel("Website URL")
                        .onSubmit { save() }
                    if invalidURL {
                        Text("Enter a complete http:// or https:// address with a website name, such as https://example.com.")
                            .font(TaskStyle.metadata).foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("The website loads inside this module after you save its address. Some sites may require opening in your browser.")
                            .font(TaskStyle.metadata).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if draft.kind == .calendar {
                Picker("Calendar view", selection: $draft.calendarMode) {
                    Text("Month").tag(SectionCalendarMode.month)
                    Text("Agenda").tag(SectionCalendarMode.agenda)
                }.pickerStyle(.segmented)
            }
            if saveFailed {
                Text("The module couldn’t be saved. Check that the section still exists, then try Save again.")
                    .font(TaskStyle.metadata).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save() }.keyboardShortcut(.defaultAction)
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(draft.kind == .web && invalidURL)
            }
        }
        .padding(24).frame(width: 440)
        .foregroundStyle(TaskStyle.text).background(TaskStyle.content).tint(TaskStyle.coral)
    }

    private func save() {
        guard draft.kind != .web || !invalidURL else { return }
        draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.webURL = draft.webURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if onSave(draft) { dismiss() }
        else { saveFailed = true }
    }
}

enum SectionModuleDisplay {
    static func title(_ kind: SectionModuleKind) -> String {
        switch kind {
        case .text: "Text"
        case .picture: "Picture"
        case .calendar: "Calendar"
        case .web: "Web iframe"
        }
    }

    static func symbol(_ kind: SectionModuleKind) -> String {
        switch kind {
        case .text: "text.alignleft"
        case .picture: "photo"
        case .calendar: "calendar"
        case .web: "globe"
        }
    }
}
