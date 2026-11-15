import Foundation
import XCTest
@testable import LocalMDCore

final class ResourcePolicyTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("docs"), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }

    func testRelativeImagesAndParentLinksWithinWorkspace() throws {
        let document = root.appendingPathComponent("docs/README.md")
        let image = try ResourcePolicy.resolve(relativePath: "../assets/screen%20shot.png", documentURL: document, allowedRoot: root)
        XCTAssertEqual(image.path, root.appendingPathComponent("assets/screen shot.png").path)
    }

    func testTraversalAndPrefixSiblingCannotEscapeRoot() throws {
        let document = root.appendingPathComponent("README.md")
        for path in ["../secret.png", "%2e%2e/secret.png", "../\(root.lastPathComponent)-sibling/private.png"] {
            XCTAssertThrowsError(try ResourcePolicy.resolve(relativePath: path, documentURL: document, allowedRoot: root))
        }
        let sibling = URL(fileURLWithPath: root.path + "-sibling/private.png")
        XCTAssertFalse(ResourcePolicy.isContained(sibling, in: root))
    }

    func testAbsoluteSchemesNullAndBackslashAreRejected() throws {
        for path in ["/etc/passwd", "%2Fetc/passwd", "https://example.test/image.png", "file:///tmp/image.png", "//example.test/x", "a%00.png", "..\\secret.png", "C:%5Csecret.png", "%ZZ"] {
            XCTAssertThrowsError(try ResourcePolicy.resolve(relativePath: path, documentURL: root.appendingPathComponent("README.md"), allowedRoot: root), path)
        }
    }

    func testSymlinkCannotEscapeRoot() throws {
        let outside = root.deletingLastPathComponent().appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outside) }
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("linked"), withDestinationURL: outside)
        XCTAssertThrowsError(try ResourcePolicy.resolve(relativePath: "linked/private.png", documentURL: root.appendingPathComponent("README.md"), allowedRoot: root))
    }
}
