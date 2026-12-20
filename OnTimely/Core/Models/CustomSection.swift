import Foundation

enum SectionModuleKind: String, Codable, CaseIterable, Sendable {
    case text, picture, calendar, web

    var title: String {
        switch self {
        case .text: "Text"
        case .picture: "Picture"
        case .calendar: "Calendar"
        case .web: "Web"
        }
    }
}

enum SectionCalendarMode: String, Codable, CaseIterable, Sendable {
    case month, agenda
}

struct ModuleFrame: Codable, Equatable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(x: Double = 0, y: Double = 0, width: Double = 320, height: Double = 240) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

struct SectionModule: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var kind: SectionModuleKind
    var frame: ModuleFrame
    var title: String
    var text: String
    var webURL: String
    var imageFilename: String?
    var calendarMode: SectionCalendarMode

    init(id: UUID = UUID(), kind: SectionModuleKind = .text, frame: ModuleFrame? = nil,
         title: String? = nil, text: String = "", webURL: String = "",
         imageFilename: String? = nil, calendarMode: SectionCalendarMode = .month) {
        self.id = id
        self.kind = kind
        self.frame = frame ?? ModuleGrid.defaultFrame(for: kind)
        self.title = title ?? kind.title
        self.text = text
        self.webURL = webURL
        self.imageFilename = imageFilename
        self.calendarMode = calendarMode
    }

    /// Embedded pages are limited to explicit HTTP(S) URLs with a host.
    static func validatedWebURL(_ text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: { $0.isWhitespace || $0.isNewline }),
              let components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              let url = components.url else { return nil }
        return url
    }
}

struct CustomSection: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var name: String
    /// An SF Symbol name or an emoji. Rendering is the responsibility of the UI.
    var icon: String
    /// Optional so sections saved before colors were introduced still decode.
    var colorName: String?
    var modules: [SectionModule]

    init(id: UUID = UUID(), name: String = "Untitled section", icon: String = "square.grid.2x2",
         colorName: String? = nil, modules: [SectionModule] = []) {
        self.id = id
        self.name = name
        self.icon = icon
        self.colorName = colorName
        self.modules = modules
    }
}
