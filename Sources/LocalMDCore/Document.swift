import Foundation

/// MDX is intentionally treated as source. LocalMD never executes JSX or imports.
public enum DocumentKind: String, Codable, Sendable {
    case markdown
    case plainText

    public static let markdownExtensions: Set<String> = ["md", "markdown", "mdown", "mkd"]
    public static let supportedExtensions = markdownExtensions.union(["txt", "mdx"])

    public static func forURL(_ url: URL) -> DocumentKind? {
        let ext = url.pathExtension.lowercased()
        guard supportedExtensions.contains(ext) else { return nil }
        return markdownExtensions.contains(ext) ? .markdown : .plainText
    }
}

public struct MarkdownDocument: Identifiable, Sendable, Equatable {
    public var id: String { url.path }
    public let url: URL
    public let title: String
    public let content: String
    public let kind: DocumentKind
    public let byteCount: Int
    public let modifiedAt: Date?
    /// Calculated once while loading, rather than rescanning large files on UI updates.
    public let wordCount: Int
    /// A process-local rendering key. Never use it as a persistent identifier or integrity checksum.
    public let contentFingerprint: Int
    public var readingMinutes: Int { max(1, (wordCount + 219) / 220) }

    public init(url: URL, title: String, content: String, kind: DocumentKind, byteCount: Int, modifiedAt: Date?) {
        self.url = url
        self.title = title
        self.content = content
        self.kind = kind
        self.byteCount = byteCount
        self.modifiedAt = modifiedAt
        self.wordCount = content.split(whereSeparator: \.isWhitespace).count
        self.contentFingerprint = content.hashValue
    }
}

public enum DocumentError: LocalizedError, Equatable {
    case notLocalFile
    case unsupportedExtension(String)
    case notRegularFile
    case tooLarge
    case invalidEncoding
    case unreadable

    public var errorDescription: String? {
        switch self {
        case .notLocalFile: "Only local files can be opened."
        case .unsupportedExtension(let ext): "The .\(ext) format is not supported. Open a Markdown, MDX, or text file."
        case .notRegularFile: "Choose a file rather than a folder or special device."
        case .tooLarge: "This file exceeds the 10 MB reading limit."
        case .invalidEncoding: "This file is not valid UTF-8 text. Convert its encoding to UTF-8 and try again."
        case .unreadable: "This file could not be read. Check that it exists and that you have permission to open it."
        }
    }
}

public enum DocumentLoader {
    public static let maximumBytes = 10 * 1024 * 1024

    /// Bounded reads prevent a file growing after the metadata check from allocating arbitrarily large buffers.
    public static func load(url: URL) throws -> MarkdownDocument {
        guard url.isFileURL else { throw DocumentError.notLocalFile }
        guard let kind = DocumentKind.forURL(url) else {
            throw DocumentError.unsupportedExtension(url.pathExtension)
        }
        let canonical = url.standardizedFileURL.resolvingSymlinksInPath()
        let metadata: URLResourceValues
        do { metadata = try canonical.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]) }
        catch { throw DocumentError.unreadable }
        guard metadata.isRegularFile == true else { throw DocumentError.notRegularFile }
        guard (metadata.fileSize ?? 0) <= maximumBytes else { throw DocumentError.tooLarge }
        let data: Data
        do {
            let handle = try FileHandle(forReadingFrom: canonical)
            defer { try? handle.close() }
            data = try handle.read(upToCount: maximumBytes + 1) ?? Data()
        } catch { throw DocumentError.unreadable }
        guard data.count <= maximumBytes else { throw DocumentError.tooLarge }
        // UTF-8 BOM is encoding metadata, not document content.
        let textData = data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data[...]
        guard let text = String(data: textData, encoding: .utf8) else { throw DocumentError.invalidEncoding }
        return MarkdownDocument(url: canonical, title: url.lastPathComponent, content: text, kind: kind,
                                byteCount: data.count, modifiedAt: metadata.contentModificationDate)
    }
}
