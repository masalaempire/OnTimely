import AppKit
import SwiftUI

struct CustomSectionCanvasView: View {
    @Environment(AppRuntime.self) private var runtime
    let sectionID: UUID
    let store: CustomSectionStore
    let tasks: [TaskItem]
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void
    @State private var selectedModuleID: UUID?
    @State private var editingModule: SectionModule?
    @State private var deletingModule: SectionModule?
    @State private var previews: [UUID: ModuleFrame] = [:]

    private var section: CustomSection? { store.sections.first { $0.id == sectionID } }

    var body: some View {
        GeometryReader { geometry in
            if let section {
                ScrollView([.horizontal, .vertical]) {
                    ZStack(alignment: .topLeading) {
                        SectionCanvasGrid()
                            .contentShape(Rectangle())
                            .onTapGesture { selectedModuleID = nil }
                        ForEach(section.modules) { module in
                            SectionModuleCard(
                                module: module,
                                accent: section.sectionColor.ink,
                                selected: selectedModuleID == module.id,
                                onSelect: { selectedModuleID = module.id },
                                onConfigure: { editingModule = currentModule(module.id) },
                                onDelete: { deletingModule = currentModule(module.id) },
                                onPreview: { previews[module.id] = $0 },
                                onCommitFrame: { frame in
                                    _ = mutateModule(module.id) { $0.frame = frame }
                                    previews[module.id] = nil
                                }
                            ) {
                                SectionModuleContent(
                                    module: module, imageURL: store.imageURL(for: module), tasks: tasks,
                                    onPlan: onPlan, onRename: onRename,
                                    onConfigure: { editingModule = currentModule(module.id) },
                                    onTextChange: { text in
                                        // An intentional deletion can dismiss an editor with a pending debounce.
                                        guard currentModule(module.id) != nil else { return true }
                                        return mutateModule(module.id) { $0.text = text }
                                    },
                                    onCalendarModeChange: { mode in
                                        _ = mutateModule(module.id) { $0.calendarMode = mode }
                                    },
                                    onImageImport: { url in
                                        do { try store.importImage(sectionID: sectionID, moduleID: module.id, from: url) }
                                        catch { runtime.errorMessage = "The picture couldn’t be imported. \(error.localizedDescription)" }
                                    }
                                )
                            }
                            .offset(x: module.frame.x, y: module.frame.y)
                            .zIndex(selectedModuleID == module.id ? 1 : 0)
                        }
                    }
                    .frame(width: canvasSize(in: geometry.size, modules: section.modules).width,
                           height: canvasSize(in: geometry.size, modules: section.modules).height,
                           alignment: .topLeading)
                }
                .safeAreaInset(edge: .top, alignment: .leading, spacing: 0) {
                    HStack {
                        SectionIcon(section: section)
                            .font(.system(size: 18, weight: .medium))
                            .frame(width: 36, height: 36)
                            .background(section.sectionColor.ink.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        Text(section.name).font(.system(size: 23, weight: .semibold, design: .rounded))
                            .lineLimit(1).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Menu {
                            ForEach([SectionModuleKind.text, .picture, .calendar, .web], id: \.self) { kind in
                                Button { addModule(kind) } label: {
                                    Label(SectionModuleDisplay.title(kind), systemImage: SectionModuleDisplay.symbol(kind))
                                }
                            }
                        } label: { Label("Add modules", systemImage: "plus") }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .tint(section.sectionColor.ink)
                        .background(section.sectionColor.ink.opacity(0.09), in: RoundedRectangle(cornerRadius: 9))
                        .accessibilityLabel("Add modules to \(section.name)")
                    }
                    .padding(20)
                    .background(TaskStyle.content.opacity(0.96))
                }
                .accessibilityLabel("\(section.name) canvas")
            } else {
                ContentUnavailableView("Section unavailable", systemImage: "square.dashed",
                                       description: Text("Choose a section from the sidebar."))
            }
        }
        .background(TaskStyle.content)
        .foregroundStyle(TaskStyle.text)
        .tint(section?.sectionColor.ink ?? TaskStyle.coral)
        .sheet(item: $editingModule) { module in
            SectionModuleEditor(module: module) { draft in
                mutateModule(draft.id) { current in
                    current.title = draft.title
                    current.webURL = draft.webURL
                    current.calendarMode = draft.calendarMode
                }
            }
        }
        .alert("Remove module?", isPresented: Binding(
            get: { deletingModule != nil }, set: { if !$0 { deletingModule = nil } }
        )) {
            Button("Cancel", role: .cancel) { deletingModule = nil }
            Button("Remove", role: .destructive) { removeModule() }
        } message: {
            Text("This removes the module and its content from this section. Your tasks remain in OnTimely.")
        }
        .onChange(of: sectionID) { _, _ in
            selectedModuleID = nil
            editingModule = nil
            deletingModule = nil
            previews.removeAll()
        }
    }

    private func canvasSize(in viewport: CGSize, modules: [SectionModule]) -> CGSize {
        let frames = modules.map { previews[$0.id] ?? $0.frame }
        return CGSize(width: max(viewport.width, (frames.map { $0.x + $0.width }.max() ?? 0) + 240),
                      height: max(viewport.height, (frames.map { $0.y + $0.height }.max() ?? 0) + 240))
    }

    private func currentModule(_ id: UUID) -> SectionModule? {
        section?.modules.first { $0.id == id }
    }

    @discardableResult
    private func mutateModule(_ id: UUID, _ update: (inout SectionModule) -> Void) -> Bool {
        // Read the current value for every mutation so text, layout, and configuration edits compose.
        guard var module = currentModule(id) else {
            runtime.errorMessage = "This module no longer exists. Close its editor and choose an existing module."
            return false
        }
        update(&module)
        do {
            try store.updateModule(sectionID: sectionID, module: module)
            return true
        } catch {
            runtime.errorMessage = "The module couldn’t be saved. \(error.localizedDescription)"
            return false
        }
    }

    private func addModule(_ kind: SectionModuleKind) {
        do {
            let module = try store.addModule(sectionID: sectionID, kind: kind)
            selectedModuleID = module.id
            if kind == .web { editingModule = module }
        } catch { runtime.errorMessage = "The module couldn’t be added. \(error.localizedDescription)" }
    }

    private func removeModule() {
        guard let module = deletingModule else { return }
        do {
            try store.deleteModule(sectionID: sectionID, moduleID: module.id)
            previews[module.id] = nil
            if selectedModuleID == module.id { selectedModuleID = nil }
        } catch { runtime.errorMessage = "The module couldn’t be removed. \(error.localizedDescription)" }
        deletingModule = nil
    }
}

private struct SectionCanvasGrid: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle()
            .fill(ImagePaint(image: Image(nsImage: tile), scale: 1))
            .accessibilityHidden(true)
    }

    private var tile: NSImage {
        // A single repeated tile keeps distant modules inexpensive to render.
        let size = NSSize(width: ModuleGrid.spacing, height: ModuleGrid.spacing)
        let dark = colorScheme == .dark
        return NSImage(size: size, flipped: false) { _ in
            NSColor(white: dark ? 0.30 : 0.84, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: size.width / 2 - 1, y: size.height / 2 - 1,
                                       width: 2, height: 2)).fill()
            return true
        }
    }
}

private struct SectionModuleCard<Content: View>: View {
    let module: SectionModule
    let accent: Color
    let selected: Bool
    let onSelect: () -> Void
    let onConfigure: () -> Void
    let onDelete: () -> Void
    let onPreview: (ModuleFrame) -> Void
    let onCommitFrame: (ModuleFrame) -> Void
    @ViewBuilder let content: () -> Content
    @GestureState private var move = CGSize.zero
    @GestureState private var resize = CGSize.zero

    private var frame: ModuleFrame { adjustedFrame(move: move, resize: resize) }
    private var title: String {
        module.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? SectionModuleDisplay.title(module.kind) : module.title
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                HStack(spacing: 7) {
                    Image(systemName: "line.3.horizontal").font(.system(size: 11))
                    Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 12).frame(maxWidth: .infinity, minHeight: 36)
                .contentShape(Rectangle())
                .focusable()
                .onTapGesture(perform: onSelect)
                .gesture(moveGesture)
                .onMoveCommand(perform: moveWithKeyboard)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Move \(title) module")
                .accessibilityHint("Drag the header or use the arrow keys to move one grid step.")
                .accessibilityAction(named: "Move left") { moveBy(x: -ModuleGrid.spacing, y: 0) }
                .accessibilityAction(named: "Move right") { moveBy(x: ModuleGrid.spacing, y: 0) }
                .accessibilityAction(named: "Move up") { moveBy(x: 0, y: -ModuleGrid.spacing) }
                .accessibilityAction(named: "Move down") { moveBy(x: 0, y: ModuleGrid.spacing) }
                Menu {
                    Button("Configure…", action: onConfigure)
                    Section("Move") {
                        Button("Left") { moveBy(x: -ModuleGrid.spacing, y: 0) }
                        Button("Right") { moveBy(x: ModuleGrid.spacing, y: 0) }
                        Button("Up") { moveBy(x: 0, y: -ModuleGrid.spacing) }
                        Button("Down") { moveBy(x: 0, y: ModuleGrid.spacing) }
                    }
                    Section("Resize") {
                        Button("Wider") { resizeBy(width: ModuleGrid.spacing, height: 0) }
                        Button("Narrower") { resizeBy(width: -ModuleGrid.spacing, height: 0) }
                        Button("Taller") { resizeBy(width: 0, height: ModuleGrid.spacing) }
                        Button("Shorter") { resizeBy(width: 0, height: -ModuleGrid.spacing) }
                    }
                    Divider()
                    Button("Remove module…", role: .destructive, action: onDelete)
                } label: { Image(systemName: "ellipsis").frame(width: 28, height: 28) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .padding(.trailing, 5)
                .accessibilityLabel("Options for \(title)")
            }
            .background(selected ? accent.opacity(0.1) : TaskStyle.hover)
            TaskSeparator()
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: frame.width, height: frame.height)
        .background(TaskStyle.content)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay {
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(selected ? accent : TaskStyle.separator, lineWidth: selected ? 2 : 1)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .bottomTrailing) {
            if selected {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 25, height: 25)
                    .background(TaskStyle.content, in: UnevenRoundedRectangle(topLeadingRadius: 6, bottomTrailingRadius: 9))
                    .contentShape(Rectangle())
                    .gesture(resizeGesture)
                    .accessibilityLabel("Resize \(title) module")
                    .accessibilityHint("Drag this corner, or use the module options to change its size.")
                    .accessibilityAction(named: "Make wider") { resizeBy(width: ModuleGrid.spacing, height: 0) }
                    .accessibilityAction(named: "Make narrower") { resizeBy(width: -ModuleGrid.spacing, height: 0) }
                    .accessibilityAction(named: "Make taller") { resizeBy(width: 0, height: ModuleGrid.spacing) }
                    .accessibilityAction(named: "Make shorter") { resizeBy(width: 0, height: -ModuleGrid.spacing) }
            }
        }
        .offset(x: frame.x - module.frame.x, y: frame.y - module.frame.y)
        .simultaneousGesture(TapGesture().onEnded(onSelect))
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .updating($move) { value, state, _ in state = value.translation }
            .onChanged { value in
                onSelect()
                onPreview(adjustedFrame(move: value.translation, resize: .zero))
            }
            .onEnded { onCommitFrame(adjustedFrame(move: $0.translation, resize: .zero)) }
    }

    private var resizeGesture: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .updating($resize) { value, state, _ in state = value.translation }
            .onChanged { onPreview(adjustedFrame(move: .zero, resize: $0.translation)) }
            .onEnded { onCommitFrame(adjustedFrame(move: .zero, resize: $0.translation)) }
    }

    private func adjustedFrame(move: CGSize, resize: CGSize) -> ModuleFrame {
        var frame = module.frame
        frame.x += move.width
        frame.y += move.height
        frame.width += resize.width
        frame.height += resize.height
        return ModuleGrid.normalized(frame)
    }

    private func moveBy(x: Double, y: Double) {
        onSelect()
        onCommitFrame(adjustedFrame(move: CGSize(width: x, height: y), resize: .zero))
    }

    private func resizeBy(width: Double, height: Double) {
        onSelect()
        onCommitFrame(adjustedFrame(move: .zero, resize: CGSize(width: width, height: height)))
    }

    private func moveWithKeyboard(_ direction: MoveCommandDirection) {
        switch direction {
        case .left: moveBy(x: -ModuleGrid.spacing, y: 0)
        case .right: moveBy(x: ModuleGrid.spacing, y: 0)
        case .up: moveBy(x: 0, y: -ModuleGrid.spacing)
        case .down: moveBy(x: 0, y: ModuleGrid.spacing)
        @unknown default: break
        }
    }
}
