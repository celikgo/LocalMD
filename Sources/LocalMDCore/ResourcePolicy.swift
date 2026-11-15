import Foundation

public enum ResourcePolicyError: LocalizedError, Equatable {
    case invalidPath
    case outsideRoot

    public var errorDescription: String? {
        switch self {
        case .invalidPath: "Only relative local file paths are supported."
        case .outsideRoot: "This link leaves the opened folder. Open the destination explicitly to grant access."
        }
    }
}

/// All untrusted document links and images pass through the same path boundary.
public enum ResourcePolicy {
    public static func isContained(_ candidate: URL, in root: URL) -> Bool {
        guard candidate.isFileURL, root.isFileURL else { return false }
        let rootParts = canonicalURL(root).pathComponents
        let candidateParts = canonicalURL(candidate).pathComponents
        return candidateParts.starts(with: rootParts)
    }

    public static func resolve(relativePath: String, documentURL: URL, allowedRoot: URL) throws -> URL {
        guard documentURL.isFileURL, allowedRoot.isFileURL,
              !relativePath.isEmpty, !relativePath.contains("\0"),
              let decoded = relativePath.removingPercentEncoding,
              !decoded.isEmpty, !decoded.contains("\0"),
              !decoded.hasPrefix("/"), !decoded.hasPrefix("\\"),
              !decoded.contains("\\"),
              !decoded.contains(":") else { throw ResourcePolicyError.invalidPath }
        // URL path decoding happens exactly once here. A remaining encoded delimiter is
        // a literal filename component, never fed into another URL parser by this API.
        let destination = canonicalURL(documentURL.deletingLastPathComponent().appendingPathComponent(decoded))
        guard isContained(destination, in: allowedRoot) else { throw ResourcePolicyError.outsideRoot }
        return destination
    }

    /// Foundation leaves symlink ancestors unresolved when the final file does not
    /// exist. Resolve the closest existing ancestor before reattaching the suffix.
    private static func canonicalURL(_ url: URL) -> URL {
        var ancestor = url.standardizedFileURL
        var suffix: [String] = []
        while !FileManager.default.fileExists(atPath: ancestor.path), ancestor.path != "/" {
            suffix.append(ancestor.lastPathComponent)
            ancestor.deleteLastPathComponent()
        }
        var resolved = ancestor.resolvingSymlinksInPath()
        for component in suffix.reversed() { resolved.appendPathComponent(component) }
        return resolved.standardizedFileURL
    }
}
