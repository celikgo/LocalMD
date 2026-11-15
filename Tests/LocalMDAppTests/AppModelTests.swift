import Foundation
import XCTest
import LocalMDCore
@testable import LocalMDApp

final class AppModelTests: XCTestCase {
    @MainActor
    func testOpeningFilesReusesTabsAndClosingSelectsAdjacentDocument() async throws {
        let fixture = try TestWorkspace()
        defer { fixture.remove() }
        let first = try fixture.write("first.md", "# First\n")
        let second = try fixture.write("second.md", "# Second\n")
        let originalBytes = try Data(contentsOf: first)
        let model = AppModel()
        await model.openFile(first)
        await model.openFile(second)
        await model.openFile(first)
        XCTAssertEqual(model.documents.count, 2)
        XCTAssertFalse(model.documents.contains(where: \.isWelcome))
        XCTAssertEqual(model.selected?.file.url, first)
        model.closeSelected()
        XCTAssertEqual(model.selected?.file.url, second)
        model.closeSelected()
        XCTAssertTrue(model.documents.isEmpty)
        XCTAssertNil(model.selectedID)
        XCTAssertEqual(try Data(contentsOf: first), originalBytes)
    }

    @MainActor
    func testOpeningProjectAndSelectingExistingFileWidensItsGrant() async throws {
        let fixture = try TestWorkspace()
        defer { fixture.remove() }
        let url = try fixture.write("docs/README.md", "# Project documentation\n")
        _ = try fixture.write("assets/notes.md", "# Linked notes\n")
        let model = AppModel()
        await model.openFile(url)
        let token = try XCTUnwrap(model.selected?.token)
        XCTAssertEqual(model.selected?.allowedRoot, url.deletingLastPathComponent())
        model.openFolder(fixture.root)
        try await eventually { !model.tree.isEmpty && !model.isLoading }
        let docs = try XCTUnwrap(model.tree.first(where: { $0.name == "docs" }))
        let node = try XCTUnwrap(docs.children?.first(where: { $0.name == "README.md" }))
        model.openNode(node)
        try await eventually { model.selected?.allowedRoot.path == fixture.root.path }
        XCTAssertEqual(model.documents.count, 1)
        XCTAssertEqual(model.selected?.token, token, "Grant changes should preserve the open document identity")
        model.closeSelected()
    }

    @MainActor
    func testOpeningOutsideExplicitGrantDoesNotCreateATab() async throws {
        let fixture = try TestWorkspace()
        defer { fixture.remove() }
        let project = try fixture.directory("project")
        let outside = try fixture.write("outside.md", "# Outside\n")
        let model = AppModel()
        await model.openFile(outside, allowedRoot: project)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertTrue(model.documents.allSatisfy(\.isWelcome))
    }

    @MainActor
    func testRelativeLinkOpensEncodedFilenameAndNavigatesToAnchor() async throws {
        let fixture = try TestWorkspace()
        defer { fixture.remove() }
        let start = try fixture.write("README.md", "# Start\n")
        let next = try fixture.write("docs/next page.md", "# Design\n")
        let model = AppModel()
        await model.openFile(start)
        let current = try XCTUnwrap(model.selected)
        model.handleLink("docs/next%20page.md#design", from: current)
        try await eventually { model.selected?.file.url == next && model.navigationHeading == "design" }
        XCTAssertEqual(model.documents.count, 2)
        XCTAssertNil(model.errorMessage)
        for id in model.documents.map(\.id) { model.close(id) }
    }

    @MainActor
    func testBlockedLinksNeverOpenDocumentsOrExternalApplications() async throws {
        let fixture = try TestWorkspace()
        defer { fixture.remove() }
        let url = try fixture.write("README.md", "# Source\n")
        let model = AppModel()
        await model.openFile(url)
        let current = try XCTUnwrap(model.selected)
        for link in ["javascript:alert(1)", "file:///etc/passwd", "//example.invalid/file.md", "../outside.md"] {
            model.errorMessage = nil
            model.handleLink(link, from: current)
            XCTAssertNotNil(model.errorMessage, link)
            XCTAssertEqual(model.selected?.id, current.id)
            XCTAssertEqual(model.documents.count, 1)
        }
        model.closeSelected()
    }

    @MainActor
    func testReloadAfterMovePreservesCurrentContentAndTabIdentity() async throws {
        let fixture = try TestWorkspace()
        defer { fixture.remove() }
        let url = try fixture.write("README.md", "# Preserve this preview\n")
        let model = AppModel()
        await model.openFile(url)
        let current = try XCTUnwrap(model.selected)
        try FileManager.default.moveItem(at: url, to: fixture.root.appendingPathComponent("moved.md"))
        model.reload()
        try await eventually { model.errorMessage != nil }
        XCTAssertEqual(model.selected?.file.content, current.file.content)
        XCTAssertEqual(model.selectedID, current.id)
        XCTAssertEqual(model.documents.count, 1)
        model.closeSelected()
    }

    @MainActor
    func testAtomicEditorSaveAutomaticallyReloadsPreview() async throws {
        let fixture = try TestWorkspace()
        defer { fixture.remove() }
        let url = try fixture.write("README.md", "# Version one\n")
        let model = AppModel()
        await model.openFile(url)
        try "# Version two\n".write(to: url, atomically: true, encoding: .utf8)
        try await eventually(timeout: 3) { model.selected?.file.content == "# Version two\n" }
        XCTAssertTrue(model.fileWasReloaded)
        XCTAssertNil(model.errorMessage)
        model.closeSelected()
    }

    @MainActor
    func testSelectingBackgroundTabReloadsChangesMadeWhileAnotherTabWasActive() async throws {
        let fixture = try TestWorkspace()
        defer { fixture.remove() }
        let first = try fixture.write("first.md", "# First version\n")
        let second = try fixture.write("second.md", "# Active document\n")
        let model = AppModel()
        await model.openFile(first)
        let firstID = try XCTUnwrap(model.selectedID)
        await model.openFile(second)
        XCTAssertEqual(model.selected?.file.url, second)
        try "# Updated in the editor\n".write(to: first, atomically: true, encoding: .utf8)
        model.select(firstID)
        try await eventually { model.selected?.file.content == "# Updated in the editor\n" }
        XCTAssertEqual(model.selectedID, firstID)
        XCTAssertEqual(model.documents.count, 2)
        XCTAssertNil(model.errorMessage)
        for id in model.documents.map(\.id) { model.close(id) }
    }

    @MainActor
    func testSymlinkReplacementCannotExposeContentOutsideOpenedFolder() async throws {
        let fixture = try TestWorkspace()
        defer { fixture.remove() }
        let url = try fixture.write("project/README.md", "# Safe preview\n")
        let outside = try fixture.write("private.md", "# Do not expose this\n")
        let model = AppModel()
        await model.openFile(url)
        let original = try XCTUnwrap(model.selected)
        try FileManager.default.removeItem(at: url)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: outside)
        model.reload()
        try await eventually { model.errorMessage != nil }
        XCTAssertEqual(model.selected?.file.content, original.file.content)
        XCTAssertEqual(model.selectedID, original.id)
        model.closeSelected()
    }
}

@MainActor
private func eventually(timeout: TimeInterval = 2, condition: () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() >= deadline {
            XCTFail("Expected application state did not arrive within \(timeout) seconds")
            throw IntegrationTestError.timedOut
        }
        try await Task.sleep(nanoseconds: 10_000_000)
    }
}

enum IntegrationTestError: Error { case timedOut, rendererNotReady }

final class TestWorkspace {
    let root: URL
    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("localmd-integration-\(UUID().uuidString)", isDirectory: true)
            .standardizedFileURL.resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    func directory(_ path: String) throws -> URL {
        let url = root.appendingPathComponent(path, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    func write(_ path: String, _ content: String) throws -> URL {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
    func remove() { try? FileManager.default.removeItem(at: root) }
}
