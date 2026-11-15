import AppKit
import Combine
import LocalMDCore
import SwiftUI
import UniformTypeIdentifiers

enum ReadingMode: String, CaseIterable, Identifiable {
    case preview = "Preview", source = "Source", split = "Split"
    var id: String { rawValue }
}

enum AppTheme: String, CaseIterable, Identifiable {
    case system = "System", light = "Light", dark = "Dark"
    var id: String { rawValue }
    var colorScheme: ColorScheme? { self == .system ? nil : self == .dark ? .dark : .light }
}

struct DocumentHeading: Identifiable, Equatable {
    let id: String
    let text: String
    let level: Int
}

struct OpenDocument: Identifiable {
    let token: String
    var file: MarkdownDocument
    let allowedRoot: URL
    let isWelcome: Bool
    var id: String { file.id }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var documents: [OpenDocument] = []
    @Published var selectedID: String?
    @Published var workspace: URL?
    @Published var tree: [FileTreeNode] = []
    @Published var fileFilter = ""
    @Published var sidebarVisible = true
    @Published var outlineVisible = true
    @Published var mode: ReadingMode = .preview
    @Published var headings: [DocumentHeading] = []
    @Published var searchVisible = false
    @Published var query = ""
    @Published var caseSensitive = false
    @Published var wholeWord = false
    @Published var matchIndex = 0
    @Published var matchCount = 0
    @Published var navigationHeading: String?
    @Published var navigationSerial = 0
    @Published var errorMessage: String?
    @Published var isLoading = false
    @Published var fileWasReloaded = false
    @Published var focusSearchSerial = 0
    @Published var theme: AppTheme = AppTheme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "System") ?? .system {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "theme") }
    }
    @Published var fontSize: Double = {
        let stored = UserDefaults.standard.double(forKey: "fontSize")
        return stored == 0 ? 16 : min(24, max(12, stored))
    }() {
        didSet { UserDefaults.standard.set(fontSize, forKey: "fontSize") }
    }
    private var watcher: FileWatcher?
    private var directoryScope: URL?
    private var selectedFileScopes: [URL] = []
    private var scanGeneration = 0
    private var loadingCount = 0
    private var reloadTask: Task<Void, Never>?

    var selected: OpenDocument? { documents.first { $0.id == selectedID } }
    var visibleTree: [FileTreeNode] {
        guard !fileFilter.isEmpty else { return tree }
        func filter(_ nodes: [FileTreeNode]) -> [FileTreeNode] {
            nodes.compactMap { node in
                let children = node.children.map(filter)
                if node.name.localizedCaseInsensitiveContains(fileFilter) { return node }
                guard let children, !children.isEmpty else { return nil }
                return FileTreeNode(url: node.url, name: node.name, isDirectory: true, children: children)
            }
        }
        return filter(tree)
    }

    init() {
        if let url = AppResources.bundle.url(forResource: "Welcome", withExtension: "md"),
           let file = try? DocumentLoader.load(url: url) {
            documents = [OpenDocument(token: UUID().uuidString, file: file, allowedRoot: url.deletingLastPathComponent(), isWelcome: true)]
            selectedID = file.id
        }
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.title = "Open Markdown files"
        panel.prompt = "Open"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = ["md", "markdown", "mdown", "mkd", "mdx", "txt"].compactMap { UTType(filenameExtension: $0) }
        if panel.runModal() == .OK { openURLs(panel.urls) }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Open a project folder"
        panel.prompt = "Open Folder"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        if panel.runModal() == .OK, let url = panel.url { openFolder(url) }
    }

    func openURLs(_ urls: [URL]) {
        Task {
            for url in urls {
                guard url.isFileURL else { continue }
                var isDirectory: ObjCBool = false
                if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue {
                    openFolder(url)
                } else {
                    await openFile(url)
                }
            }
        }
    }

    func openFolder(_ url: URL) {
        if url.startAccessingSecurityScopedResource() {
            if let previous = directoryScope { selectedFileScopes.append(previous) }
            directoryScope = url
        }
        workspace = url.resolvingSymlinksInPath().standardizedFileURL
        tree = []
        if let workspace {
            for index in documents.indices where !documents[index].isWelcome {
                let current = documents[index]
                if ResourcePolicy.isContained(current.file.url, in: workspace), ResourcePolicy.isContained(current.allowedRoot, in: workspace) {
                    documents[index] = OpenDocument(token: current.token, file: current.file, allowedRoot: workspace, isWelcome: false)
                }
            }
        }
        fileFilter = ""
        sidebarVisible = true
        refreshTree(openReadme: true)
    }

    func refreshTree(openReadme: Bool = false) {
        guard let workspace else { return }
        scanGeneration += 1
        let generation = scanGeneration
        Task {
            beginLoading()
            defer { endLoading() }
            do {
                let nodes = try await Task.detached(priority: .userInitiated) { try FileTreeScanner.scan(root: workspace) }.value
                guard generation == scanGeneration else { return }
                tree = nodes
                if openReadme {
                    let first = nodes.first { !$0.isDirectory && $0.name.lowercased().hasPrefix("readme.") }
                        ?? nodes.first { !$0.isDirectory }
                    if let first { await openFile(first.url, allowedRoot: workspace) }
                }
            } catch {
                guard generation == scanGeneration else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    func openNode(_ node: FileTreeNode) {
        guard !node.isDirectory else { return }
        Task { await openFile(node.url, allowedRoot: workspace) }
    }

    func openFile(_ originalURL: URL, allowedRoot: URL? = nil) async {
        let url = originalURL.resolvingSymlinksInPath().standardizedFileURL
        if let index = documents.firstIndex(where: { $0.file.url == url }) {
            let existing = documents[index]
            let proposedRoot = allowedRoot ?? workspace
            if let proposedRoot, ResourcePolicy.isContained(url, in: proposedRoot),
               ResourcePolicy.isContained(existing.allowedRoot, in: proposedRoot) {
                documents[index] = OpenDocument(token: existing.token, file: existing.file, allowedRoot: proposedRoot, isWelcome: existing.isWelcome)
            }
            select(existing.id)
            return
        }
        guard DocumentKind.forURL(url) != nil else {
            errorMessage = "This file type is not supported. Open Markdown, MDX source, or plain text files."
            return
        }
        guard documents.filter({ !$0.isWelcome }).count < 32 else {
            errorMessage = "You have 32 open documents. Close a tab before opening another."
            return
        }
        let hasScope = originalURL.startAccessingSecurityScopedResource()
        if hasScope { selectedFileScopes.append(originalURL) }
        let root = allowedRoot ?? (workspace.flatMap { ResourcePolicy.isContained(url, in: $0) ? $0 : nil }) ?? url.deletingLastPathComponent()
        guard ResourcePolicy.isContained(url, in: root) else {
            errorMessage = "This file points outside the opened folder. Open it directly to grant access."
            return
        }
        beginLoading()
        defer { endLoading() }
        do {
            let file = try await Task.detached(priority: .userInitiated) { try DocumentLoader.load(url: url) }.value
            guard ResourcePolicy.isContained(file.url, in: root) else { throw ResourcePolicyError.outsideRoot }
            if !documents.contains(where: { $0.id == file.id }) {
                documents.removeAll { $0.isWelcome }
                documents.append(OpenDocument(token: UUID().uuidString, file: file, allowedRoot: root, isWelcome: false))
            }
            select(file.id, reloadFromDisk: false)
        } catch { errorMessage = error.localizedDescription }
    }

    func select(_ id: String, reloadFromDisk: Bool = true) {
        guard selectedID != id else { return }
        selectedID = id
        headings = []
        resetMatches()
        fileWasReloaded = false
        watchSelected()
        if reloadFromDisk { reload() }
    }

    func close(_ id: String) {
        guard let index = documents.firstIndex(where: { $0.id == id }) else { return }
        let wasSelected = selectedID == id
        documents.remove(at: index)
        if wasSelected {
            selectedID = nil
            if !documents.isEmpty { select(documents[min(index, documents.count - 1)].id) }
            else { headings = []; watcher = nil; resetMatches() }
        }
    }

    func closeSelected() { if let selectedID { close(selectedID) } }

    func reload() {
        guard let current = selected, !current.isWelcome else { return }
        reloadTask?.cancel()
        reloadTask = Task {
            do {
                guard ResourcePolicy.isContained(current.file.url, in: current.allowedRoot) else { throw ResourcePolicyError.outsideRoot }
                let updated = try await Task.detached(priority: .utility) { try DocumentLoader.load(url: current.file.url) }.value
                guard updated.id == current.id, ResourcePolicy.isContained(updated.url, in: current.allowedRoot) else { throw ResourcePolicyError.outsideRoot }
                guard !Task.isCancelled, let index = documents.firstIndex(where: { $0.id == current.id }) else { return }
                if documents[index].file.content != updated.content {
                    documents[index].file = updated
                    if selectedID == current.id { fileWasReloaded = true; resetMatches() }
                }
                watchSelected()
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = "The file could not be reloaded. It may have moved or become unreadable. Your current preview is still available."
            }
        }
    }

    func watchSelected() {
        watcher = nil
        guard let current = selected, !current.isWelcome else { return }
        let watchedID = current.id
        watcher = FileWatcher(url: current.file.url) { [weak self] in
            Task { @MainActor in
                guard self?.selectedID == watchedID else { return }
                self?.reload()
            }
        }
    }

    func showFind() { searchVisible = true; focusSearchSerial += 1 }
    func hideFind() { searchVisible = false; query = ""; resetMatches() }
    func nextMatch(_ delta: Int = 1) {
        guard !query.isEmpty else { showFind(); return }
        guard matchCount > 0 else { return }
        matchIndex = (matchIndex + delta + matchCount) % matchCount
    }
    func resetMatches() { matchIndex = 0; matchCount = 0 }
    func navigate(to heading: DocumentHeading) { navigationHeading = heading.id; navigationSerial += 1 }
    func zoom(_ delta: Double) { fontSize = min(24, max(12, fontSize + delta)) }
    func revealInFinder() {
        if let selected, !selected.isWelcome { NSWorkspace.shared.activateFileViewerSelecting([selected.file.url]) }
    }

    func handleLink(_ href: String, from current: OpenDocument) {
        guard href.count < 8192, let components = URLComponents(string: href) else { return }
        if let scheme = components.scheme?.lowercased() {
            guard ["https", "http", "mailto"].contains(scheme), let url = components.url else {
                errorMessage = "This link uses a blocked URL scheme."
                return
            }
            let alert = NSAlert()
            alert.messageText = "Open an external link?"
            alert.informativeText = "This leaves LocalMD and opens your default app.\n\n\(url.absoluteString)"
            alert.addButton(withTitle: "Open Link")
            alert.addButton(withTitle: "Cancel")
            alert.alertStyle = .informational
            if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(url) }
            return
        }
        guard !href.hasPrefix("//") else { errorMessage = "Network links are blocked."; return }
        let encoded = href.components(separatedBy: "#").first?.components(separatedBy: "?").first ?? ""
        guard !encoded.isEmpty else { return }
        do {
            let url = try ResourcePolicy.resolve(relativePath: encoded, documentURL: current.file.url, allowedRoot: current.allowedRoot)
            guard DocumentKind.forURL(url) != nil else {
                errorMessage = "Only Markdown and text links open inside LocalMD. Use Finder to open other attachments."
                return
            }
            let anchor = components.fragment
            Task {
                await openFile(url, allowedRoot: current.allowedRoot)
                if let anchor, !anchor.isEmpty {
                    navigationHeading = anchor
                    navigationSerial += 1
                }
            }
        } catch { errorMessage = "This link points outside the opened folder or cannot be read. Open the containing project folder to access it." }
    }

    private func beginLoading() { loadingCount += 1; isLoading = true }
    private func endLoading() { loadingCount = max(0, loadingCount - 1); isLoading = loadingCount > 0 }
}

/// Watches the parent as well as the file so atomic saves from editors are detected.
final class FileWatcher {
    private let queue = DispatchQueue(label: "io.localmd.file-watch", qos: .utility)
    private var sources: [DispatchSourceFileSystemObject] = []
    private var work: DispatchWorkItem?

    init(url: URL, onChange: @escaping () -> Void) {
        for path in [url.path, url.deletingLastPathComponent().path] {
            let descriptor = open(path, O_EVTONLY)
            guard descriptor >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .rename, .delete, .attrib], queue: queue)
            source.setEventHandler { [weak self] in
                guard let self else { return }
                self.work?.cancel()
                let work = DispatchWorkItem(block: onChange)
                self.work = work
                self.queue.asyncAfter(deadline: .now() + 0.25, execute: work)
            }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            sources.append(source)
        }
    }

    deinit { work?.cancel(); sources.forEach { $0.cancel() } }
}
