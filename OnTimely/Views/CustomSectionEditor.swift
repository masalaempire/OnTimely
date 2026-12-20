import AppKit
import SwiftUI

enum SectionColor: String, CaseIterable {
    case blue, sage, honey, terracotta, plum, teal, graphite

    var ink: Color {
        switch self {
        case .blue: TaskStyle.blue
        case .sage: TaskStyle.sage
        case .honey: TaskStyle.ochre
        case .terracotta: TaskStyle.coral
        case .plum: TaskStyle.plum
        case .teal: TaskStyle.teal
        case .graphite: TaskStyle.secondary
        }
    }
}

extension CustomSection {
    var sectionColor: SectionColor { colorName.flatMap(SectionColor.init(rawValue:)) ?? .blue }
}

struct SectionIcon: View {
    let section: CustomSection

    var body: some View {
        Group {
            if let image = NSImage(systemSymbolName: section.icon, accessibilityDescription: nil) {
                Image(nsImage: image).renderingMode(.template)
            } else {
                Text(section.icon)
            }
        }
        .foregroundStyle(section.sectionColor.ink)
        .accessibilityHidden(true)
    }
}

struct CustomSectionEditor: View {
    @Environment(AppRuntime.self) private var runtime
    @Environment(\.dismiss) private var dismiss

    let store: CustomSectionStore
    let section: CustomSection?
    let onSave: (CustomSection) -> Void

    @State private var name: String
    @State private var selectedSymbol: String
    @State private var color: SectionColor
    @State private var emoji: String
    @State private var saveError: String?

    private static let symbols = [
        "square.grid.2x2", "folder", "book.closed", "star", "tag", "leaf",
        "heart", "lightbulb", "calendar", "tray", "sun.max", "bookmark"
    ]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)

    init(store: CustomSectionStore, section: CustomSection?, onSave: @escaping (CustomSection) -> Void) {
        self.store = store
        self.section = section
        self.onSave = onSave
        _name = State(initialValue: section?.name ?? "")
        _color = State(initialValue: section?.sectionColor ?? .blue)

        if let icon = section?.icon,
           NSImage(systemSymbolName: icon, accessibilityDescription: nil) == nil {
            _selectedSymbol = State(initialValue: "square.grid.2x2")
            _emoji = State(initialValue: icon)
        } else {
            _selectedSymbol = State(initialValue: section?.icon ?? "square.grid.2x2")
            _emoji = State(initialValue: "")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(section == nil ? "Add section" : "Edit section")
                .font(.system(size: 22, weight: .semibold, design: .rounded))
            VStack(alignment: .leading, spacing: 8) {
                Text("Name").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                TextField("Section name", text: $name)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Icon").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(Self.symbols, id: \.self) { symbol in
                        Button {
                            selectedSymbol = symbol
                            emoji = ""
                        } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 17))
                                .foregroundStyle(emoji.isEmpty && selectedSymbol == symbol ? color.ink : TaskStyle.text)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(emoji.isEmpty && selectedSymbol == symbol ? color.ink.opacity(0.15) : TaskStyle.sidebar,
                                            in: RoundedRectangle(cornerRadius: 9))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Use \(symbol.replacingOccurrences(of: ".", with: " ")) icon")
                        .accessibilityAddTraits(emoji.isEmpty && selectedSymbol == symbol ? [.isSelected] : [])
                    }
                }
                HStack(spacing: 10) {
                    TextField("Or enter one emoji", text: $emoji)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: emoji) { _, value in
                            let accepted = value.last.map(String.init).flatMap { Self.isSingleEmoji($0) ? $0 : nil } ?? ""
                            if emoji != accepted { emoji = accepted }
                        }
                    Text("Preview").font(TaskStyle.metadata).foregroundStyle(.secondary)
                    Group {
                        if emoji.isEmpty { Image(systemName: selectedSymbol).foregroundStyle(color.ink) }
                        else { Text(emoji) }
                    }
                    .frame(width: 30, height: 30)
                    .background(color.ink.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            colorPicker

            if let saveError {
                Text(saveError)
                    .font(.system(size: 12))
                    .foregroundStyle(TaskStyle.coral)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isStaticText)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 440)
        .foregroundStyle(TaskStyle.text)
        .background(TaskStyle.content)
    }

    private var icon: String { emoji.isEmpty ? selectedSymbol : emoji }

    private var colorPicker: some View {
        HStack(spacing: 12) {
            Text("Color").font(TaskStyle.metadata).foregroundStyle(.secondary)
            ForEach(SectionColor.allCases, id: \.self) { option in
                Button { color = option } label: {
                    Circle().fill(option.ink)
                        .frame(width: 22, height: 22)
                        .overlay {
                            if option == color {
                                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(TaskStyle.content)
                            }
                        }
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(option.rawValue.capitalized)
                .accessibilityLabel(option.rawValue.capitalized)
                .accessibilityAddTraits(option == color ? .isSelected : [])
            }
        }
    }

    private func save() {
        clearSaveError()
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        do {
            let savedSection: CustomSection
            if let section {
                try store.updateSection(id: section.id, name: trimmedName, icon: icon, colorName: color.rawValue)
                guard let updated = store.sections.first(where: { $0.id == section.id }) else {
                    reportSaveError("The section was saved, but it could not be found in the local section list.")
                    return
                }
                savedSection = updated
            } else {
                savedSection = try store.createSection(name: trimmedName, icon: icon, colorName: color.rawValue)
            }
            onSave(savedSection)
            dismiss()
        } catch {
            reportSaveError("The section could not be saved. \(error.localizedDescription)")
        }
    }

    private func reportSaveError(_ message: String) {
        saveError = message
        runtime.errorMessage = message
    }

    private func clearSaveError() {
        if let saveError, runtime.errorMessage == saveError {
            runtime.errorMessage = nil
        }
        saveError = nil
    }

    private static func isSingleEmoji(_ value: String) -> Bool {
        guard value.count == 1, let character = value.first else { return false }
        let scalars = character.unicodeScalars
        if scalars.contains(where: { $0.properties.isEmojiPresentation }) { return true }
        return scalars.contains(where: { $0.value == 0xFE0F })
            && scalars.contains(where: { $0.properties.isEmoji })
    }
}
