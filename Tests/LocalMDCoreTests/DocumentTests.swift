import Foundation
import XCTest
@testable import LocalMDCore

final class DocumentTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: directory) }

    func testUTF8BOMAndReadOnlyRoundTrip() throws {
        let url = directory.appendingPathComponent("README.MD")
        let content = "# Read me\n\nTürkçe 🩺 document.\n"
        var bytes = Data([0xEF, 0xBB, 0xBF])
        bytes.append(contentsOf: content.utf8)
        try bytes.write(to: url)
        let document = try DocumentLoader.load(url: url)
        XCTAssertEqual(document.content, content)
        XCTAssertEqual(document.kind, .markdown)
        XCTAssertEqual(document.byteCount, bytes.count)
        XCTAssertEqual(document.title, "README.MD")
        XCTAssertEqual(document.wordCount, 6)
        XCTAssertEqual(document.contentFingerprint, content.hashValue)
        XCTAssertEqual(try Data(contentsOf: url), bytes, "Loading must not modify source files")
    }

    func testMDXIsPlainText() throws {
        let url = directory.appendingPathComponent("component.mdx")
        try "import Dangerous from './execute.js'\n<Dangerous/>".write(to: url, atomically: true, encoding: .utf8)
        XCTAssertEqual(try DocumentLoader.load(url: url).kind, .plainText)
    }

    func testInvalidUTF8FailsRatherThanReplacingCharacters() throws {
        let url = directory.appendingPathComponent("invalid.md")
        try Data([0xC3, 0x28]).write(to: url)
        XCTAssertThrowsError(try DocumentLoader.load(url: url)) { XCTAssertEqual($0 as? DocumentError, .invalidEncoding) }
    }

    func testOversizedFileIsRejected() throws {
        let url = directory.appendingPathComponent("large.md")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(DocumentLoader.maximumBytes + 1))
        try handle.close()
        XCTAssertThrowsError(try DocumentLoader.load(url: url)) { XCTAssertEqual($0 as? DocumentError, .tooLarge) }
    }

    func testRemoteAndUnsupportedFilesAreRejected() throws {
        XCTAssertThrowsError(try DocumentLoader.load(url: URL(string: "https://example.test/readme.md")!)) {
            XCTAssertEqual($0 as? DocumentError, .notLocalFile)
        }
        XCTAssertThrowsError(try DocumentLoader.load(url: directory.appendingPathComponent("script.js"))) {
            XCTAssertEqual($0 as? DocumentError, .unsupportedExtension("js"))
        }
    }
}
