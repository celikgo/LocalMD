import Foundation
import XCTest
@testable import LocalMDCore

final class SearchTests: XCTestCase {
    func testSearchIsLiteralAndCaseInsensitiveByDefault() {
        let matches = SearchEngine.find("[api].*", in: "a [API].* b [api]xxx")
        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches.first?.range, NSRange(location: 2, length: 7))
        XCTAssertTrue(SearchEngine.find("API", in: "api", caseSensitive: true).isEmpty)
    }

    func testUnicodeRangesAndMixedLineEndings() {
        let content = "🧪 first\r\nTürkçe\rthird\n🦊 Türkçe"
        let matches = SearchEngine.find("Türkçe", in: content)
        XCTAssertEqual(matches.map(\.line), [2, 4])
        for match in matches {
            XCTAssertEqual((content as NSString).substring(with: match.range), "Türkçe")
        }
    }

    func testWholeWordUsesUnicodeAndUnderscoreBoundaries() {
        let content = "api api_client xapi api2 éapi apié apí [API]"
        let matches = SearchEngine.find("api", in: content, wholeWord: true)
        XCTAssertEqual(matches.count, 2)
        XCTAssertEqual(matches.map { (content as NSString).substring(with: $0.range) }, ["api", "API"])
    }

    func testLimitsAndEmptyQueries() {
        XCTAssertEqual(SearchEngine.find("a", in: String(repeating: "a ", count: 100), limit: 3).count, 3)
        XCTAssertTrue(SearchEngine.find("", in: "anything").isEmpty)
        XCTAssertTrue(SearchEngine.find("a", in: "a", limit: 0).isEmpty)
    }

    func testMultilineMatchReportsStartingLine() {
        let match = SearchEngine.find("first\nsecond", in: "heading\nfirst\nsecond\nend").first
        XCTAssertEqual(match?.line, 2)
        XCTAssertEqual(match?.excerpt, "first")
    }
}
