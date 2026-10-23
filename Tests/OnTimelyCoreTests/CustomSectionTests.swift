import Foundation
import Testing
@testable import OnTimelyCore

@MainActor
struct CustomSectionTests {
    private func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("OnTimelySectionTests-\(UUID())")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func sectionAndModuleEditsSurviveRelaunchAndStayIsolated() throws {
        let firstDirectory = try directory()
        let secondDirectory = try directory()
        defer {
            try? FileManager.default.removeItem(at: firstDirectory)
            try? FileManager.default.removeItem(at: secondDirectory)
        }
        let store = try CustomSectionStore(directoryURL: firstDirectory)
        #expect(store.sections.isEmpty)
        let section = try store.createSection(name: "  School \n", icon: "📚")
        #expect(section.name == "School")
        #expect(section.modules.isEmpty)
        var module = try store.addModule(sectionID: section.id, kind: .text)
        module.title = "Next steps"
        module.text = "Read chapter 3"
        module.frame = ModuleFrame(x: 39, y: -20, width: 213, height: 170)
        try store.updateModule(sectionID: section.id, module: module)
        try store.updateSection(id: section.id, name: "Classes", icon: "book")
        let reloaded = try CustomSectionStore(directoryURL: firstDirectory)
        #expect(reloaded.sections == store.sections)
        #expect(reloaded.sections[0].modules[0].frame == ModuleFrame(x: 40, y: 0, width: 220, height: 180))
        #expect(reloaded.sections[0].modules[0].text == "Read chapter 3")
        #expect(try CustomSectionStore(directoryURL: secondDirectory).sections.isEmpty)
        try reloaded.deleteModule(sectionID: section.id, moduleID: module.id)
        #expect(try CustomSectionStore(directoryURL: firstDirectory).sections[0].modules.isEmpty)
        try reloaded.deleteSection(id: section.id)
        #expect(try CustomSectionStore(directoryURL: firstDirectory).sections.isEmpty)
    }

    @Test func everyModuleKindPersistsAndStartsWithoutOverlap() throws {
        let url = try directory()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try CustomSectionStore(directoryURL: url)
        let section = try store.createSection(name: "Studio", icon: "paintbrush")
        for kind in SectionModuleKind.allCases { try store.addModule(sectionID: section.id, kind: kind) }
        let modules = store.sections[0].modules
        #expect(modules.count == 4)
        let calendar = try #require(modules.first { $0.kind == .calendar })
        #expect(calendar.frame.width >= 440 && calendar.frame.height >= 380)
        for (index, module) in modules.enumerated() {
            for other in modules.dropFirst(index + 1) {
                let a = module.frame, b = other.frame
                #expect(a.x + a.width <= b.x || b.x + b.width <= a.x || a.y + a.height <= b.y || b.y + b.height <= a.y)
            }
        }
        #expect(try CustomSectionStore(directoryURL: url).sections == store.sections)
    }

    @Test func invalidEditsAndFailedWritesLeavePublishedStateUntouched() throws {
        let url = try directory()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try CustomSectionStore(directoryURL: url)
        let section = try store.createSection(name: "Personal", icon: "person")
        var module = try store.addModule(sectionID: section.id, kind: .web)
        let saved = store.sections
        #expect(throws: CustomSectionStoreError.self) { try store.createSection(name: " \n", icon: "") }
        #expect(throws: CustomSectionStoreError.self) { try store.updateSection(id: UUID(), name: "Missing", icon: "") }
        module.webURL = "file:///etc/passwd"
        #expect(throws: CustomSectionStoreError.self) { try store.updateModule(sectionID: section.id, module: module) }
        #expect(store.sections == saved)
        let file = url.appendingPathComponent("sections.json")
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try store.updateSection(id: section.id, name: "Unsaved", icon: "star") }
        #expect(store.sections == saved)
    }

    @Test func corruptAndUnsupportedStoresArePreserved() throws {
        let url = try directory()
        defer { try? FileManager.default.removeItem(at: url) }
        let file = url.appendingPathComponent("sections.json")
        for content in ["not JSON", "{\"version\":99,\"sections\":[]}", "{\"version\":1,\"sections\":[{}]}"] {
            let data = Data(content.utf8)
            try data.write(to: file)
            #expect(throws: CustomSectionStoreError.self) { try CustomSectionStore(directoryURL: url) }
            #expect(try Data(contentsOf: file) == data)
        }
    }

    @Test func importedImagesAreCopiedReplacedAndCleanedOnlyWhenUnreferenced() throws {
        let url = try directory()
        let sources = try directory()
        defer {
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: sources)
        }
        let source = sources.appendingPathComponent("original.png")
        let data = try #require(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII="))
        try data.write(to: source)
        let store = try CustomSectionStore(directoryURL: url)
        let first = try store.createSection(name: "First", icon: "1.circle")
        let second = try store.createSection(name: "Second", icon: "2.circle")
        let picture = try store.addModule(sectionID: first.id, kind: .picture)
        try store.importImage(sectionID: first.id, moduleID: picture.id, from: source)
        let imported = store.sections[0].modules[0]
        let copiedURL = try #require(store.imageURL(for: imported))
        #expect(copiedURL != source)
        #expect(try Data(contentsOf: copiedURL) == data)
        var shared = try store.addModule(sectionID: second.id, kind: .picture)
        shared.imageFilename = imported.imageFilename
        try store.updateModule(sectionID: second.id, module: shared)
        try store.importImage(sectionID: first.id, moduleID: picture.id, from: source)
        let replacement = try #require(store.imageURL(for: store.sections[0].modules[0]))
        #expect(replacement != copiedURL)
        #expect(FileManager.default.fileExists(atPath: copiedURL.path))
        try store.deleteSection(id: first.id)
        #expect(!FileManager.default.fileExists(atPath: replacement.path))
        #expect(FileManager.default.fileExists(atPath: copiedURL.path))
        try store.deleteModule(sectionID: second.id, moduleID: shared.id)
        #expect(!FileManager.default.fileExists(atPath: copiedURL.path))
        #expect(FileManager.default.fileExists(atPath: source.path))
    }

    @Test func failedImageMetadataSaveRollsBackCopiedAssetAndRejectsOversizedFiles() throws {
        let url = try directory()
        let sources = try directory()
        defer {
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: sources)
        }
        let source = sources.appendingPathComponent("sample.png")
        try Data(repeating: 0, count: 21 * 1024 * 1024).write(to: source)
        let store = try CustomSectionStore(directoryURL: url)
        let section = try store.createSection(name: "Images", icon: "photo")
        let module = try store.addModule(sectionID: section.id, kind: .picture)
        #expect(throws: CustomSectionStoreError.self) { try store.importImage(sectionID: section.id, moduleID: module.id, from: source) }
        let smallImage = try #require(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII="))
        try smallImage.write(to: source)
        try store.importImage(sectionID: section.id, moduleID: module.id, from: source)
        let savedState = store.sections
        let file = url.appendingPathComponent("sections.json")
        let savedData = try Data(contentsOf: file)
        let images = url.appendingPathComponent("Images")
        let savedFiles = try FileManager.default.contentsOfDirectory(atPath: images.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path) }
        #expect(throws: (any Error).self) { try store.importImage(sectionID: section.id, moduleID: module.id, from: source) }
        #expect(store.sections == savedState)
        #expect(try Data(contentsOf: file) == savedData)
        #expect(try FileManager.default.contentsOfDirectory(atPath: images.path) == savedFiles)
        #expect(try Data(contentsOf: #require(store.imageURL(for: savedState[0].modules[0]))) == smallImage)
    }

    @Test func imageContentAndManagedPathsAreValidated() throws {
        let url = try directory()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try CustomSectionStore(directoryURL: url)
        let section = try store.createSection(name: "Images", icon: "photo")
        var module = try store.addModule(sectionID: section.id, kind: .picture)
        let fake = url.appendingPathComponent("fake.png")
        try Data("This is not a picture".utf8).write(to: fake)
        #expect(throws: CustomSectionStoreError.self) { try store.importImage(sectionID: section.id, moduleID: module.id, from: fake) }
        module.imageFilename = "../fake.png"
        #expect(throws: CustomSectionStoreError.self) { try store.updateModule(sectionID: section.id, module: module) }
        #expect(store.imageURL(for: module) == nil)
        #expect(store.sections[0].modules[0].imageFilename == nil)
    }

    @Test func loadedFramesCannotBypassGridNormalization() throws {
        let url = try directory()
        defer { try? FileManager.default.removeItem(at: url) }
        let section = CustomSection(modules: [SectionModule(frame: ModuleFrame(x: -30, y: 31, width: 4, height: 10))])
        struct Saved: Encodable { let version = 1; var sections: [CustomSection] }
        let data = try JSONEncoder().encode(Saved(sections: [section]))
        let file = url.appendingPathComponent("sections.json")
        try data.write(to: file)
        let store = try CustomSectionStore(directoryURL: url)
        #expect(store.sections[0].modules[0].frame == ModuleFrame(x: 0, y: 40, width: 200, height: 160))
        #expect(try Data(contentsOf: file) == data)
        let extreme = SectionModule(frame: ModuleFrame(x: 100_000, y: 100_000))
        let next = ModuleGrid.nextFrame(for: .text, among: [extreme])
        #expect(next == ModuleFrame(x: 20, y: 20))
    }

    @Test func gridSnapsClampsAndReplacesNonfiniteValues() {
        #expect(ModuleGrid.normalized(ModuleFrame(x: -5, y: 31, width: 1, height: -1)) == ModuleFrame(x: 0, y: 40, width: 200, height: 160))
        let normalized = ModuleGrid.normalized(ModuleFrame(x: .nan, y: .infinity, width: -.infinity, height: .nan))
        #expect(normalized == ModuleFrame())
        let huge = ModuleGrid.normalized(ModuleFrame(x: .greatestFiniteMagnitude, y: .greatestFiniteMagnitude, width: .greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        #expect([huge.x, huge.y, huge.width, huge.height].allSatisfy { $0.isFinite && $0.truncatingRemainder(dividingBy: 20) == 0 })
    }

    @Test func webURLsAllowOnlyExplicitHTTPAndHTTPSHosts() {
        for value in ["https://example.com/path?q=test", "http://localhost:8080", " HTTPS://example.com "] {
            #expect(SectionModule.validatedWebURL(value) != nil)
        }
        for value in ["", "example.com", "javascript:alert(1)", "file:///tmp/test", "data:text/html,test", "https://", "https:///path", "https://exa mple.com", "https://user:password@example.com"] {
            #expect(SectionModule.validatedWebURL(value) == nil)
        }
    }
}
