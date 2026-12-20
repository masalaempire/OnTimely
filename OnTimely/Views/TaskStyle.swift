import AppKit
import SwiftUI

enum TaskStyle {
    static let content = adaptive(light: 0xFCFBF8, dark: 0x22211F)
    static let sidebar = adaptive(light: 0xF5F2ED, dark: 0x292825)
    static let text = adaptive(light: 0x302D2A, dark: 0xF3EFE9, highLight: 0x111111, highDark: 0xFFFFFF)
    static let secondary = adaptive(light: 0x746D65, dark: 0xBCB5AB, highLight: 0x504A42, highDark: 0xE8E2D8)
    static let hover = adaptive(light: 0xF2EFE9, dark: 0x322F2C)
    static let selection = adaptive(light: 0xF7E6DB, dark: 0x4D352C)
    static let separator = adaptive(light: 0xE7E2D9, dark: 0x45413B, highLight: 0x8A8178, highDark: 0x9B9187)

    // Use the deeper inks for small type and controls. The lighter pigments are for illustrations.
    static let coral = adaptive(light: 0xB14E34, dark: 0xF39C7E, highLight: 0x8C3821, highDark: 0xFFC5AC)
    static let onCoral = adaptive(light: 0xFFFFFF, dark: 0x251E1B)
    static let urgent = adaptive(light: 0xB03C41, dark: 0xFF9495, highLight: 0x8D1C2A, highDark: 0xFFB9BA)
    static let blue = adaptive(light: 0x456994, dark: 0x9DBFE2, highLight: 0x254A74, highDark: 0xC5E0FF)
    static let sage = adaptive(light: 0x387058, dark: 0x95CFAD, highLight: 0x24533C, highDark: 0xC0EED2)
    static let ochre = adaptive(light: 0x96601C, dark: 0xEABB75, highLight: 0x6D430B, highDark: 0xFFDBA1)
    static let plum = adaptive(light: 0x87648F, dark: 0xD1A9D9, highLight: 0x68446D, highDark: 0xEBC5F4)
    static let teal = adaptive(light: 0x347273, dark: 0x81C7C3, highLight: 0x205859, highDark: 0xB2EDE6)
    static let terracotta = adaptive(light: 0xD96850, dark: 0xEB9177)
    static let honey = adaptive(light: 0xD9A34A, dark: 0xEDC178)
    static let cornflower = adaptive(light: 0x779AC5, dark: 0x95B8E0)
    static let leaf = adaptive(light: 0x75A58A, dark: 0x94C6A5)
    static let lavender = adaptive(light: 0x9C81B4, dark: 0xC4A5DA)
    static let heading = Font.system(size: 29, weight: .bold, design: .rounded)
    static let subheading = Font.system(size: 16, weight: .semibold, design: .rounded)
    static let title = Font.system(size: 15)
    static let metadata = Font.system(size: 12)

    private static func adaptive(light: UInt32, dark: UInt32, highLight: UInt32? = nil, highDark: UInt32? = nil) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua])
            let hex: UInt32
            if match == .accessibilityHighContrastAqua { hex = highLight ?? light }
            else if match == .accessibilityHighContrastDarkAqua { hex = highDark ?? dark }
            else if match == .darkAqua { hex = dark }
            else { hex = light }
            return NSColor(srgbRed: Double((hex >> 16) & 0xFF) / 255,
                           green: Double((hex >> 8) & 0xFF) / 255,
                           blue: Double(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

struct TaskPage<Header: View, Content: View>: View {
    @Environment(AppRuntime.self) private var runtime
    @Environment(\.showsNotificationNotice) private var showsNotificationNotice
    @ViewBuilder let header: () -> Header
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header()
                    if showsNotificationNotice && runtime.permission != .allowed && runtime.permission != .unknown {
                        NotificationNotice()
                    }
                    content()
                }
                .frame(maxWidth: 740, alignment: .leading)
                .padding(.horizontal, geometry.size.width < 620 ? 24 : 32)
                .padding(.top, 24).padding(.bottom, 64)
                .frame(maxWidth: .infinity, alignment: .top)
            }
        }
        .foregroundStyle(TaskStyle.text)
        .background(TaskStyle.content)
    }
}

extension TaskPage where Header == PageHeading {
    init(title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(header: { PageHeading(title: title) }, content: content)
    }
}

private struct NotificationNoticeKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var showsNotificationNotice: Bool {
        get { self[NotificationNoticeKey.self] }
        set { self[NotificationNoticeKey.self] = newValue }
    }
}

struct PageHeading: View {
    let title: String

    var body: some View {
        Text(title).font(TaskStyle.heading).accessibilityAddTraits(.isHeader)
    }
}

struct TaskEmptyState: View {
    let illustration: NotebookIllustration
    let title: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            illustration.frame(width: 128, height: 84)
            Text(title).font(TaskStyle.subheading)
            Button(actionTitle, action: action).buttonStyle(QuietButtonStyle())
        }
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 16).padding(.vertical, 8)
            .foregroundStyle(TaskStyle.onCoral)
            .background(isEnabled ? TaskStyle.coral : Color.secondary, in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                if isFocused { RoundedRectangle(cornerRadius: 12).strokeBorder(TaskStyle.coral, lineWidth: 2).padding(-3) }
            }
            .opacity(configuration.isPressed ? 0.8 : isEnabled ? 1 : 0.5)
    }
}

struct QuietButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 12).padding(.vertical, 8)
            .foregroundStyle(isEnabled ? TaskStyle.text : Color.secondary)
            .background(configuration.isPressed ? TaskStyle.selection : TaskStyle.hover, in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                if isFocused { RoundedRectangle(cornerRadius: 9).strokeBorder(TaskStyle.coral, lineWidth: 2) }
            }
            .opacity(isEnabled ? 1 : 0.5)
    }
}

struct TaskOverflowMenu<Actions: View>: View {
    @Environment(\.taskRowHovered) private var hovered
    @FocusState private var focused: Bool
    let title: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        Menu(content: actions) {
            Image(systemName: "ellipsis").font(.system(size: 16))
                .frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden)
        .fixedSize()
        .tint(focused || hovered ? TaskStyle.text : TaskStyle.secondary)
        .focused($focused)
        .help("More actions")
        .accessibilityLabel("Actions for \(title)")
    }
}

/// Keep the hit target stable as the pointer crosses a row or the keyboard moves to the button.
struct RowEditButton: View {
    @Environment(\.taskRowHovered) private var hovering
    @FocusState private var focused: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "pencil")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(TaskStyle.secondary)
                .opacity(hovering || focused ? 1 : 0)
                .frame(width: 24, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain).focused($focused)
        .allowsHitTesting(hovering || focused)
        .accessibilityLabel(label).help(label)
    }
}

private struct TaskRowHoverKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var taskRowHovered: Bool {
        get { self[TaskRowHoverKey.self] }
        set { self[TaskRowHoverKey.self] = newValue }
    }
}

private struct TaskRowSurface: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let tint: Color?
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .environment(\.taskRowHovered, hovering)
            .padding(.vertical, 10)
            .padding(.horizontal, 10)
            .background(tint?.opacity(hovering ? 0.14 : 0.085) ?? (hovering ? TaskStyle.hover : Color.clear),
                        in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: hovering)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: tint)
    }
}

extension View {
    func taskRowSurface(tint: Color? = nil) -> some View {
        modifier(TaskRowSurface(tint: tint))
    }
}

struct TaskActionStyle: ButtonStyle {
    @Environment(\.taskRowHovered) private var hovering
    @Environment(\.isFocused) private var focused
    var color: Color = TaskStyle.blue

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 11).frame(height: 28)
            .background(color.opacity(configuration.isPressed ? 0.23 : hovering ? 0.15 : 0.085), in: Capsule())
            .overlay { if focused { Capsule().strokeBorder(color, lineWidth: 2) } }
            .contentShape(Capsule())
            .fixedSize()
    }
}

struct TaskSeparator: View {
    var body: some View { Rectangle().fill(TaskStyle.separator).frame(height: 1).accessibilityHidden(true) }
}

struct TimingDetail: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(TaskStyle.metadata)
    }
}

enum MinuteText {
    static func value(_ text: String) -> Int? { Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) }

    static func error(_ text: String, range: ClosedRange<Int>, message: String) -> String? {
        guard let value = value(text), range.contains(value) else { return message }
        return nil
    }
}

struct MinuteInput: View {
    let label: String
    @Binding var text: String
    let range: ClosedRange<Int>
    let errorMessage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Text(label).font(.system(size: 13))
                Spacer(minLength: 8)
                TextField("Minutes", text: $text)
                    .textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing)
                    .frame(width: 72).accessibilityLabel(label)
                    .accessibilityHint("Enter whole minutes, from \(range.lowerBound) to \(range.upperBound).")
                Text("min").font(TaskStyle.metadata).foregroundStyle(.secondary)
            }
            if let error = MinuteText.error(text, range: range, message: errorMessage) {
                Text(error).font(TaskStyle.metadata).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
