import Foundation

public struct SearchMatch: Identifiable, Sendable, Equatable {
    public var id: Int { range.location }
    public let range: NSRange
    public let line: Int
    public let excerpt: String
}

public enum SearchEngine {
    /// Literal search with UTF-16 offsets suitable for AppKit text selections.
    /// Whole words include Unicode letters, digits, combining marks, and underscore.
    public static func find(_ query: String, in content: String, caseSensitive: Bool = false,
                            wholeWord: Bool = false, limit: Int = 10_000) -> [SearchMatch] {
        guard !query.isEmpty, !content.isEmpty, limit > 0 else { return [] }
        let escaped = NSRegularExpression.escapedPattern(for: query)
        let word = "[\\p{L}\\p{N}\\p{M}_]"
        let pattern = wholeWord ? "(?<!\(word))\(escaped)(?!\(word))" : escaped
        guard let expression = try? NSRegularExpression(pattern: pattern, options: caseSensitive ? [] : [.caseInsensitive]) else { return [] }
        let text = content as NSString
        var lineStarts = [0]
        var previousWasCR = false
        for (offset, unit) in content.utf16.enumerated() {
            if unit == 10 {
                if previousWasCR { lineStarts[lineStarts.count - 1] = offset + 1 }
                else { lineStarts.append(offset + 1) }
            } else if unit == 13 { lineStarts.append(offset + 1) }
            previousWasCR = unit == 13
        }
        var result: [SearchMatch] = []
        expression.enumerateMatches(in: content, range: NSRange(location: 0, length: text.length)) { match, _, stop in
            guard let match else { return }
            let range = match.range
            var low = 0
            var high = lineStarts.count
            while low < high {
                let middle = (low + high) / 2
                if lineStarts[middle] <= range.location { low = middle + 1 } else { high = middle }
            }
            let lineRange = text.lineRange(for: NSRange(location: range.location, length: 0))
            let excerpt = String(text.substring(with: lineRange).trimmingCharacters(in: .whitespacesAndNewlines).prefix(240))
            result.append(SearchMatch(range: range, line: max(1, low), excerpt: excerpt))
            if result.count >= limit { stop.pointee = true }
        }
        return result
    }
}
