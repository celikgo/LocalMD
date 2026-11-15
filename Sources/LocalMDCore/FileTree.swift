import Foundation

public struct FileTreeNode: Identifiable, Sendable, Equatable {
    public var id: String { url.path }
    public let url: URL
    public let name: String
    public let isDirectory: Bool
    public let children: [FileTreeNode]?

    public init(url: URL, name: String, isDirectory: Bool, children: [FileTreeNode]? = nil) {
        self.url = url
        self.name = name
        self.isDirectory = isDirectory
        self.children = children
    }
}

public enum FileTreeError: LocalizedError {
    case notDirectory
    case unreadable
    case limitReached

    public var errorDescription: String? {
        switch self {
        case .notDirectory: "Choose a local folder to browse its Markdown files."
        case .unreadable: "This folder could not be read. Check your access permissions."
        case .limitReached: "This folder exceeds the scan limit (10,000 entries or 24 levels). Open a smaller subfolder."
        }
    }
}

public enum FileTreeScanner {
    public static let maximumEntries = 10_000
    public static let maximumDepth = 24
    public static let excludedDirectories: Set<String> = [
        "node_modules", "vendor", "build", "dist", "target", "DerivedData", "Pods", "Carthage", "__pycache__"
    ]

    /// No symlink directory traversal; folders without supported files are omitted.
    /// A limit is reported, never silently presented as a complete tree.
    public static func scan(root: URL) throws -> [FileTreeNode] {
        guard root.isFileURL else { throw FileTreeError.notDirectory }
        let canonical = root.standardizedFileURL.resolvingSymlinksInPath()
        guard (try? canonical.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
            throw FileTreeError.notDirectory
        }
        var count = 0
        return try scanDirectory(canonical, root: canonical, depth: 0, count: &count)
    }

    private static func scanDirectory(_ directory: URL, root: URL, depth: Int, count: inout Int) throws -> [FileTreeNode] {
        guard depth <= maximumDepth else { throw FileTreeError.limitReached }
        let children: [URL]
        do {
            children = try FileManager.default.contentsOfDirectory(at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles])
        } catch { throw FileTreeError.unreadable }
        var nodes: [FileTreeNode] = []
        for url in children {
            count += 1
            guard count <= maximumEntries else { throw FileTreeError.limitReached }
            guard let attributes = try? url.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]),
                  attributes.isSymbolicLink != true, ResourcePolicy.isContained(url, in: root) else { continue }
            if attributes.isDirectory == true {
                guard !excludedDirectories.contains(url.lastPathComponent) else { continue }
                let nested = try scanDirectory(url, root: root, depth: depth + 1, count: &count)
                if !nested.isEmpty {
                    nodes.append(FileTreeNode(url: url, name: url.lastPathComponent, isDirectory: true, children: nested))
                }
            } else if attributes.isRegularFile == true, DocumentKind.forURL(url) != nil {
                nodes.append(FileTreeNode(url: url, name: url.lastPathComponent, isDirectory: false))
            }
        }
        return nodes.sorted {
            if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}
