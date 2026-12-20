/// MacLeChatTests/DiffusionModelsLocationTests.swift

import XCTest
@testable import MacLeChat

@MainActor
final class DiffusionModelsLocationTests: XCTestCase {
    private let key = "diffusionModelsPath"
    private var originalValue: Any?

    // Sauvegarde le chemin réel des préférences avant chaque test
    override func setUp() async throws {
        try await super.setUp()
        originalValue = UserDefaults.standard.object(forKey: key)
    }

    // Restaure le chemin réel après chaque test
    override func tearDown() async throws {
        if let originalValue {
            UserDefaults.standard.set(originalValue, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
        try await super.tearDown()
    }

    // Écrit un chemin de test dans les préférences
    private func setPath(_ path: String) {
        UserDefaults.standard.set(path, forKey: key)
    }

    // Crée un dossier temporaire pour les tests
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testTildeIsExpanded() {
        setPath("~/OllaModel")

        XCTAssertEqual(DiffusionModelsLocation.configuredPath, NSHomeDirectory() + "/OllaModel")
    }

    func testExistingDirectoryIsAvailable() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        setPath(directory.path)

        XCTAssertTrue(DiffusionModelsLocation.isAvailable)
    }

    func testMissingDirectoryIsNotAvailable() {
        setPath("/Volumes/DisqueInexistant-\(UUID().uuidString)")

        XCTAssertFalse(DiffusionModelsLocation.isAvailable)
    }

    func testFileIsNotAvailableAsDirectory() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("modele.gguf")
        try Data([0x00]).write(to: file)
        setPath(file.path)

        XCTAssertFalse(DiffusionModelsLocation.isAvailable)
    }

    func testSymlinkIsResolvedAndAvailable() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let realDirectory = directory.appendingPathComponent("reel")
        try FileManager.default.createDirectory(at: realDirectory, withIntermediateDirectories: true)
        let link = directory.appendingPathComponent("lien")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: realDirectory)
        setPath(link.path)

        XCTAssertEqual(DiffusionModelsLocation.directoryPath, realDirectory.resolvingSymlinksInPath().path)
        XCTAssertTrue(DiffusionModelsLocation.isAvailable)
    }

    func testEmptyPathIsNotAvailable() {
        setPath("   ")

        XCTAssertEqual(DiffusionModelsLocation.directoryPath, "")
        XCTAssertFalse(DiffusionModelsLocation.isAvailable)
    }
}
