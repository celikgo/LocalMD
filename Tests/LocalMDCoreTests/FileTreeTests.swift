import Foundation
import XCTest
@testable import LocalMDCore

final class FileTreeTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }

    private func write(_ relative: String) throws {
        let url = root.appendingPathComponent(relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "# Document".write(to: url, atomically: true, encoding: .utf8)
    }

    func testOnlySupportedVisibleFilesAndNonemptyFoldersAppear() throws {
        for path in ["README.md", "docs/api.markdown", "docs/view.mdx", "src/main.swift", "node_modules/dependency/README.md", ".git/private.md", ".secret.md", "notes.txt"] {
            try write(path)
        }
        let tree = try FileTreeScanner.scan(root: root)
        XCTAssertEqual(tree.map(\.name), ["docs", "notes.txt", "README.md"])
        XCTAssertEqual(tree.first?.children?.map(\.name), ["api.markdown", "view.mdx"])
    }

    func testSymlinkFilesAndCyclesAreOmitted() throws {
        try write("README.md")
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("cycle"), withDestinationURL: root)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("alias.md"), withDestinationURL: root.appendingPathComponent("README.md"))
        XCTAssertEqual(try FileTreeScanner.scan(root: root).map(\.name), ["README.md"])
    }

    func testDepthLimitIsReported() throws {
        let relative = Array(repeating: "nested", count: FileTreeScanner.maximumDepth + 1).joined(separator: "/") + "/README.md"
        try write(relative)
        XCTAssertThrowsError(try FileTreeScanner.scan(root: root)) { XCTAssertTrue($0 is FileTreeError) }
    }
}
