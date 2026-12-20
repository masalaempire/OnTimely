import SwiftUI

struct CompletionButton: View {
    @Environment(AppRuntime.self) private var runtime
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @FocusState private var focused: Bool
    let task: TaskItem

    var body: some View {
        Button {
            // Save immediately, even when the window closes during the animation.
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                _ = runtime.perform { store in
                    if let completion = try store.complete(task) {
                        runtime.lastCompletion = completion
                    }
                }
            }
        } label: {
            CompletionMark(checked: hovering, filled: false)
                .frame(width: 28, height: 28)
                .overlay {
                    if focused { Circle().strokeBorder(TaskStyle.blue, lineWidth: 1.5) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($focused)
        .focusEffectDisabled()
        .onHover { hovering = $0 }
        .accessibilityLabel("Complete \(task.title)")
        .help(task.status == .active ? "Mark as submitted or done" : "Mark as done")
    }
}

private struct CompletionMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let checked: Bool
    let filled: Bool

    var body: some View {
        ZStack {
            Circle().fill(filled ? TaskStyle.sage : Color.clear)
            Circle().strokeBorder(checked || filled ? TaskStyle.sage : TaskStyle.secondary.opacity(0.72),
                                  lineWidth: 1.5)
            Path { p in
                p.move(to: CGPoint(x: 5, y: 10))
                p.addLine(to: CGPoint(x: 8.5, y: 13.5))
                p.addLine(to: CGPoint(x: 15, y: 6.5))
            }
            .trim(from: 0, to: checked ? 1 : 0)
            .stroke(filled ? TaskStyle.content : TaskStyle.sage,
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.17), value: checked)
        }
        .frame(width: 20, height: 20)
        .scaleEffect(checked ? 1 : (filled ? 0.72 : 0.95))
        .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.45), value: checked)
    }
}

struct CompletionNotice: View {
    @Environment(AppRuntime.self) private var runtime
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let completion: TaskCompletion

    var body: some View {
        HStack(spacing: 10) {
            FinishedCheckmark().accessibilityHidden(true)
            Text(completion.title).lineLimit(1).font(.system(size: 13, weight: .medium))
                .accessibilityLabel("Completed \(completion.title)")
            Button("Undo") {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    runtime.perform { try $0.undoCompletion(completion) }
                    runtime.lastCompletion = nil
                }
            }
            .buttonStyle(TaskActionStyle(color: TaskStyle.sage))
            .accessibilityLabel("Undo completion of \(completion.title)")
            Button { runtime.lastCompletion = nil } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .medium))
                    .frame(width: 22, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(TaskStyle.secondary)
            .accessibilityLabel("Dismiss")
        }
        .foregroundStyle(TaskStyle.text)
        .padding(.vertical, 8).padding(.leading, 14).padding(.trailing, 8)
        .background(TaskStyle.content, in: RoundedRectangle(cornerRadius: 15))
        .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(TaskStyle.separator) }
        .shadow(color: .black.opacity(0.09), radius: 10, y: 3)
        .frame(maxWidth: 420)
        .padding(.horizontal, 18).padding(.bottom, 14)
        .id(completion.id)
        .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
        .task(id: completion.id) {
            do { try await Task.sleep(for: .seconds(7)) }
            catch { return }
            guard runtime.lastCompletion?.id == completion.id else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { runtime.lastCompletion = nil }
        }
        .onDisappear {
            if runtime.lastCompletion?.id == completion.id { runtime.lastCompletion = nil }
        }
    }
}

private struct FinishedCheckmark: View {
    @State private var drawn = false

    var body: some View {
        CompletionMark(checked: drawn, filled: true)
            .onAppear { drawn = true }
    }
}
