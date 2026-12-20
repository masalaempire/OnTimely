import Foundation
import ImageIO
import Observation

enum CustomSectionStoreError: LocalizedError {
    case emptyName, sectionNotFound, moduleNotFound, invalidWebURL, invalidImage, imageTooLarge
    case unsupportedVersion(Int), invalidStore

    var errorDescription: String? {
        switch self {
        case .emptyName: "Give the section a name."
        case .sectionNotFound: "This section no longer exists."
        case .moduleNotFound: "This module no longer exists."
        case .invalidWebURL: "Enter an HTTP or HTTPS address with a host."
        case .invalidImage: "Choose a supported image file."
        case .imageTooLarge: "Choose an image smaller than 20 MB."
        case .unsupportedVersion: "These sections were saved by an unsupported version of OnTimely."
        case .invalidStore: "The saved sections could not be read. Your saved file has been preserved."
        }
    }
}

@MainActor @Observable
final class CustomSectionStore {
    private(set) var sections: [CustomSection]
    let directoryURL: URL
    private let fileManager = FileManager.default
    private var metadataURL: URL { directoryURL.appendingPathComponent("sections.json") }
    private var imagesURL: URL { directoryURL.appendingPathComponent("Images", isDirectory: true) }
    private static let maximumImageBytes = 20 * 1024 * 1024

    private struct Envelope: Codable {
        var version = 1
        var sections: [CustomSection]
    }

    init(directoryURL: URL? = nil) throws {
        self.directoryURL = try directoryURL ?? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ).appendingPathComponent("OnTimely/CustomSections", isDirectory: true)
        if FileManager.default.fileExists(atPath: self.directoryURL.appendingPathComponent("sections.json").path) {
            let data = try Data(contentsOf: self.directoryURL.appendingPathComponent("sections.json"))
            let envelope: Envelope
            do { envelope = try JSONDecoder().decode(Envelope.self, from: data) }
            catch { throw CustomSectionStoreError.invalidStore }
            guard envelope.version == 1 else { throw CustomSectionStoreError.unsupportedVersion(envelope.version) }
            try Self.validate(envelope.sections)
            sections = envelope.sections.map { section in
                var section = section
                section.modules = section.modules.map { module in
                    var module = module
                    module.frame = ModuleGrid.normalized(module.frame)
                    return module
                }
                return section
            }
        } else {
            sections = []
        }
        try fileManager.createDirectory(at: self.directoryURL, withIntermediateDirectories: true)
    }

    @discardableResult
    func createSection(name: String, icon: String, colorName: String? = nil) throws -> CustomSection {
        let section = CustomSection(name: try Self.validName(name), icon: Self.validIcon(icon), colorName: colorName)
        try commit(sections + [section])
        return section
    }

    func updateSection(id: UUID, name: String, icon: String, colorName: String? = nil) throws {
        var next = sections
        guard let index = next.firstIndex(where: { $0.id == id }) else { throw CustomSectionStoreError.sectionNotFound }
        next[index].name = try Self.validName(name)
        next[index].icon = Self.validIcon(icon)
        if let colorName { next[index].colorName = colorName }
        try commit(next)
    }

    func deleteSection(id: UUID) throws {
        guard sections.contains(where: { $0.id == id }) else { throw CustomSectionStoreError.sectionNotFound }
        try commit(sections.filter { $0.id != id })
    }

    @discardableResult
    func addModule(sectionID: UUID, kind: SectionModuleKind) throws -> SectionModule {
        var next = sections
        guard let index = next.firstIndex(where: { $0.id == sectionID }) else { throw CustomSectionStoreError.sectionNotFound }
        let module = SectionModule(kind: kind, frame: ModuleGrid.nextFrame(for: kind, among: next[index].modules))
        next[index].modules.append(module)
        try commit(next)
        return module
    }

    func updateModule(sectionID: UUID, module: SectionModule) throws {
        var next = sections
        guard let index = next.firstIndex(where: { $0.id == sectionID }) else { throw CustomSectionStoreError.sectionNotFound }
        guard let moduleIndex = next[index].modules.firstIndex(where: { $0.id == module.id }) else {
            throw CustomSectionStoreError.moduleNotFound
        }
        var module = module
        module.frame = ModuleGrid.normalized(module.frame)
        module.webURL = module.webURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard module.webURL.isEmpty || SectionModule.validatedWebURL(module.webURL) != nil else {
            throw CustomSectionStoreError.invalidWebURL
        }
        if let filename = module.imageFilename {
            guard Self.isManagedFilename(filename) else { throw CustomSectionStoreError.invalidImage }
        }
        next[index].modules[moduleIndex] = module
        try commit(next)
    }

    func deleteModule(sectionID: UUID, moduleID: UUID) throws {
        var next = sections
        guard let index = next.firstIndex(where: { $0.id == sectionID }) else { throw CustomSectionStoreError.sectionNotFound }
        guard next[index].modules.contains(where: { $0.id == moduleID }) else { throw CustomSectionStoreError.moduleNotFound }
        next[index].modules.removeAll { $0.id == moduleID }
        try commit(next)
    }

    func importImage(sectionID: UUID, moduleID: UUID, from source: URL) throws {
        guard let section = sections.first(where: { $0.id == sectionID }) else { throw CustomSectionStoreError.sectionNotFound }
        guard var module = section.modules.first(where: { $0.id == moduleID }), module.kind == .picture else {
            throw CustomSectionStoreError.moduleNotFound
        }
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let ext = source.pathExtension.lowercased()
        let attributes = try fileManager.attributesOfItem(atPath: source.path)
        guard ["png", "jpg", "jpeg", "gif", "heic", "heif", "tiff", "tif", "bmp", "webp"].contains(ext),
              let size = attributes[.size] as? NSNumber,
              attributes[.type] as? FileAttributeType == .typeRegular else {
            throw CustomSectionStoreError.invalidImage
        }
        guard size.intValue <= Self.maximumImageBytes else { throw CustomSectionStoreError.imageTooLarge }
        let data = try Data(contentsOf: source)
        guard data.count <= Self.maximumImageBytes else { throw CustomSectionStoreError.imageTooLarge }
        guard let image = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(image) > 0 else {
            throw CustomSectionStoreError.invalidImage
        }
        try fileManager.createDirectory(at: imagesURL, withIntermediateDirectories: true)
        let filename = UUID().uuidString + "." + ext
        let destination = imagesURL.appendingPathComponent(filename)
        try data.write(to: destination, options: .atomic)
        module.imageFilename = filename
        do { try updateModule(sectionID: sectionID, module: module) }
        catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }
    }

    func imageURL(for module: SectionModule) -> URL? {
        guard let filename = module.imageFilename, Self.isManagedFilename(filename) else { return nil }
        let url = imagesURL.appendingPathComponent(filename)
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    private func commit(_ next: [CustomSection]) throws {
        let data = try JSONEncoder().encode(Envelope(sections: next))
        try data.write(to: metadataURL, options: .atomic)
        let oldImages = Set(sections.flatMap(\.modules).compactMap(\.imageFilename))
        let retainedImages = Set(next.flatMap(\.modules).compactMap(\.imageFilename))
        sections = next
        for filename in oldImages.subtracting(retainedImages) where Self.isManagedFilename(filename) {
            try? fileManager.removeItem(at: imagesURL.appendingPathComponent(filename))
        }
    }

    private static func validName(_ name: String) throws -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw CustomSectionStoreError.emptyName }
        return name
    }

    private static func validIcon(_ icon: String) -> String {
        let icon = icon.trimmingCharacters(in: .whitespacesAndNewlines)
        return icon.isEmpty ? "square.grid.2x2" : icon
    }

    private static func isManagedFilename(_ filename: String) -> Bool {
        guard !filename.isEmpty, filename == URL(fileURLWithPath: filename).lastPathComponent,
              !filename.contains("/"), !filename.contains("\\"), !filename.hasPrefix(".") else { return false }
        return UUID(uuidString: (filename as NSString).deletingPathExtension) != nil
    }

    private static func validate(_ sections: [CustomSection]) throws {
        guard Set(sections.map(\.id)).count == sections.count else { throw CustomSectionStoreError.invalidStore }
        var moduleIDs = Set<UUID>()
        for section in sections {
            guard !section.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw CustomSectionStoreError.invalidStore
            }
            for module in section.modules {
                guard moduleIDs.insert(module.id).inserted,
                      module.imageFilename.map(isManagedFilename) ?? true,
                      module.webURL.isEmpty || SectionModule.validatedWebURL(module.webURL) != nil else {
                    throw CustomSectionStoreError.invalidStore
                }
            }
        }
    }
}
