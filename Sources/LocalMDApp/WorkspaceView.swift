import AppKit
import LocalMDCore
import SwiftUI
import UniformTypeIdentifiers

private extension Color {
    static let localAccent = Color(red: 0.16, green: 0.43, blue: 0.34)
    static let sidebarLight = Color(red: 0.96, green: 0.96, blue: 0.94)
    static let paperLight = Color(red: 1, green: 0.996, blue: 0.984)
}

struct WorkspaceView: View {
    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var dropTargeted = false

    private var dark: Bool { colorScheme == .dark }
    private var paper: Color { dark ? Color(red: 0.11, green: 0.114, blue: 0.106) : .paperLight }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if model.sidebarVisible {
                    SidebarView(model: model)
                        .frame(width: 242)
                    Divider()
                }
                VStack(spacing: 0) {
                    tabBar
                    Divider()
                    if let current = model.selected {
                        documentHeader(current)
                        Divider()
                        if model.searchVisible {
                            FindBar(model: model)
                            Divider()
                        }
                        HStack(spacing: 0) {
                            documentBody(current)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            if model.outlineVisible && model.mode != .source {
                                Divider()
                                OutlineView(model: model).frame(width: 200)
                            }
                        }
                    } else {
                        emptyState
                    }
                }
                .background(paper)
            }
            Divider()
            statusBar
        }
        .tint(.localAccent)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button { model.sidebarVisible.toggle() } label: { Image(systemName: "sidebar.left") }
                    .help("Toggle sidebar (⌃⌘S)")
                    .accessibilityLabel("Toggle sidebar")
            }
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    Image(systemName: "doc.text.fill").foregroundStyle(Color.localAccent)
                    Text("LocalMD").font(.system(size: 14, weight: .semibold))
                    Text("/  a little clarity").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            ToolbarItemGroup(placement: .automatic) {
                Picker("Reading mode", selection: $model.mode) {
                    ForEach(ReadingMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 222)
                .disabled(model.selected == nil)
                Button(action: model.showFind) { Image(systemName: "magnifyingglass") }
                    .help("Find in document (⌘F)")
                    .accessibilityLabel("Find in document")
                    .disabled(model.selected == nil)
                Menu {
                    Picker("Appearance", selection: $model.theme) {
                        ForEach(AppTheme.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Divider()
                    Button("Larger Text") { model.zoom(1) }
                    Button("Smaller Text") { model.zoom(-1) }
                    Button("Reset Text Size") { model.fontSize = 16 }
                } label: { Image(systemName: "textformat.size") }
                .help("Appearance and text size")
                Button { model.outlineVisible.toggle() } label: { Image(systemName: "sidebar.right") }
                    .help("Toggle outline (⌃⌘T)")
                    .accessibilityLabel("Toggle outline")
            }
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Color.localAccent, style: StrokeStyle(lineWidth: 3, dash: [8]))
                    .padding(8).background(Color.localAccent.opacity(0.06))
                    .overlay(Label("Drop Markdown files or a project folder", systemImage: "doc.badge.plus").padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)))
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url { Task { @MainActor in model.openURLs([url]) } }
                }
            }
            return true
        }
        .alert("Unable to complete this action", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") { model.errorMessage = nil }
        } message: { Text(model.errorMessage ?? "") }
        .onChange(of: model.mode) { model.resetMatches() }
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(model.documents) { doc in
                    HStack(spacing: 8) {
                        Image(systemName: doc.isWelcome ? "sparkle" : "doc.text").foregroundStyle(doc.id == model.selectedID ? Color.localAccent : .secondary)
                        Button { model.select(doc.id) } label: {
                            Text(doc.isWelcome ? "Welcome" : doc.file.title).lineLimit(1)
                                .font(.system(size: 12, weight: doc.id == model.selectedID ? .medium : .regular))
                                .frame(maxWidth: 170, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Button { model.close(doc.id) } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .medium)).frame(width: 18, height: 22) }
                            .buttonStyle(.plain).foregroundStyle(.secondary).help("Close \(doc.file.title)")
                            .accessibilityLabel("Close \(doc.isWelcome ? "Welcome" : doc.file.title)")
                    }
                    .padding(.leading, 15).padding(.trailing, 8).frame(height: 42)
                    .background(doc.id == model.selectedID ? paper : Color.secondary.opacity(0.04))
                    .overlay(alignment: .bottom) { if doc.id == model.selectedID { Rectangle().fill(Color.localAccent).frame(height: 2) } }
                    .overlay(alignment: .trailing) { Divider() }
                    .contextMenu {
                        Button("Close Tab") { model.close(doc.id) }
                        Button("Close Other Tabs") {
                            model.documents.filter { $0.id != doc.id }.map(\.id).forEach(model.close)
                        }
                    }
                }
                Button(action: model.chooseFiles) { Image(systemName: "plus").font(.system(size: 12)).frame(width: 40, height: 42) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help("Open files (⌘O)")
            }
        }
        .background(dark ? Color.black.opacity(0.08) : Color(red: 0.97, green: 0.97, blue: 0.957))
    }

    private func documentHeader(_ doc: OpenDocument) -> some View {
        HStack(spacing: 8) {
            Image(systemName: doc.isWelcome ? "house" : "folder").font(.system(size: 11)).foregroundStyle(.tertiary)
            if !doc.isWelcome {
                Text(doc.file.url.deletingLastPathComponent().lastPathComponent).foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.system(size: 8)).foregroundStyle(.tertiary)
            }
            Text(doc.isWelcome ? "Getting started" : doc.file.title).foregroundStyle(.secondary).lineLimit(1)
            if doc.file.url.pathExtension.lowercased() == "mdx" {
                Text("MDX · source only").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer()
            Label("Read only", systemImage: "lock").font(.system(size: 10)).foregroundStyle(.tertiary)
        }
        .font(.system(size: 11))
        .padding(.horizontal, 22).frame(height: 39)
    }

    @ViewBuilder private func documentBody(_ doc: OpenDocument) -> some View {
        if model.mode == .split {
            HSplitView {
                VStack(spacing: 0) {
                    paneLabel("MARKDOWN", icon: "chevron.left.forwardslash.chevron.right")
                    MarkdownWebView(model: model, document: doc, source: true, primary: false, dark: dark)
                }.frame(minWidth: 230)
                VStack(spacing: 0) {
                    paneLabel("PREVIEW", icon: "doc.richtext")
                    MarkdownWebView(model: model, document: doc, source: false, primary: true, dark: dark)
                }.frame(minWidth: 230)
            }
        } else {
            MarkdownWebView(model: model, document: doc, source: model.mode == .source, primary: true, dark: dark)
        }
    }

    private func paneLabel(_ text: String, icon: String) -> some View {
        HStack { Label(text, systemImage: icon); Spacer() }
            .font(.system(size: 9, weight: .semibold)).tracking(1.2).foregroundStyle(.tertiary)
            .padding(.horizontal, 22).frame(height: 31)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.text.magnifyingglass").font(.system(size: 43, weight: .ultraLight)).foregroundStyle(Color.localAccent)
            Text("Your next idea starts here.").font(.system(size: 25, weight: .semibold, design: .rounded))
            Text("Open a Markdown file or a project folder.\nYour files stay on your machine.")
                .font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(5)
            HStack(spacing: 10) {
                Button("Open File…", action: model.chooseFiles).buttonStyle(.borderedProminent)
                Button("Open Folder…", action: model.chooseFolder)
            }.padding(.top, 8)
            Text("or drop files anywhere in this window").font(.system(size: 11)).foregroundStyle(.tertiary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var statusBar: some View {
        HStack(spacing: 9) {
            Circle().fill(Color.localAccent).frame(width: 5, height: 5)
            Text("LOCAL ONLY").font(.system(size: 9, weight: .semibold)).tracking(1)
            if model.isLoading { ProgressView().controlSize(.mini).scaleEffect(0.7) }
            if model.fileWasReloaded { Text("· Updated from disk").foregroundStyle(.secondary) }
            Spacer()
            if let current = model.selected {
                Text("\(current.file.wordCount.formatted()) words")
                Text("·").foregroundStyle(.tertiary)
                Text("\(current.file.readingMinutes) min read")
                Text("·").foregroundStyle(.tertiary)
                Text("UTF-8")
                Text("·").foregroundStyle(.tertiary)
                Text("\(Int(model.fontSize))px")
            }
        }
        .font(.system(size: 10)).foregroundStyle(.secondary)
        .padding(.horizontal, 16).frame(height: 29)
        .background(dark ? Color.black.opacity(0.12) : Color.sidebarLight)
    }
}

struct SidebarView: View {
    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var expanded: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "square.stack.3d.up").font(.system(size: 17, weight: .light)).foregroundStyle(Color.localAccent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("WORKSPACE").font(.system(size: 9, weight: .semibold)).tracking(1.5).foregroundStyle(.secondary)
                    Text(model.workspace?.lastPathComponent ?? "Your documents").font(.system(size: 14, weight: .semibold)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if model.workspace != nil {
                    Button { model.refreshTree() } label: { Image(systemName: "arrow.clockwise").font(.system(size: 11)) }
                        .buttonStyle(.plain).foregroundStyle(.secondary).help("Refresh folder")
                }
            }.padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 22)

            HStack(spacing: 7) {
                Image(systemName: "line.3.horizontal.decrease").font(.system(size: 11)).foregroundStyle(.tertiary)
                TextField("Filter files…", text: $model.fileFilter).textFieldStyle(.plain).font(.system(size: 12))
                    .accessibilityLabel("Filter files by name")
                if !model.fileFilter.isEmpty {
                    Button { model.fileFilter = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10).frame(height: 31)
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 6))
            .padding(.horizontal, 15).padding(.bottom, 22)

            HStack {
                Text(model.workspace == nil ? "OPEN DOCUMENTS" : "PROJECT FILES").font(.system(size: 9, weight: .semibold)).tracking(1.1)
                Spacer()
                Text("\(fileCount(model.visibleTree))").font(.system(size: 10, design: .monospaced)).opacity(model.workspace == nil ? 0 : 0.6)
            }.foregroundStyle(.secondary).padding(.horizontal, 20).padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 1) {
                    if model.workspace != nil {
                        ForEach(model.visibleTree) { node in treeRow(node, depth: 0) }
                        if model.visibleTree.isEmpty {
                            Text(model.fileFilter.isEmpty ? "No Markdown files in this folder." : "No matching files.")
                                .font(.system(size: 12)).foregroundStyle(.secondary).padding(18)
                        }
                    } else {
                        ForEach(model.documents.filter { model.fileFilter.isEmpty || $0.file.title.localizedCaseInsensitiveContains(model.fileFilter) }) { doc in
                            fileButton(name: doc.isWelcome ? "Welcome" : doc.file.title, selected: doc.id == model.selectedID, depth: 0, icon: doc.isWelcome ? "sparkle" : "doc.text") { model.select(doc.id) }
                        }
                    }
                }.padding(.horizontal, 10)
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 12) {
                Divider()
                Button(action: model.chooseFolder) {
                    HStack { Image(systemName: "folder.badge.plus"); Text("Open a folder"); Spacer(); Text("⇧⌘O").font(.system(size: 10, design: .monospaced)).foregroundStyle(.tertiary) }
                }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(.secondary)
                Button(action: model.chooseFiles) {
                    HStack { Image(systemName: "doc.badge.plus"); Text("Open files"); Spacer(); Text("⌘O").font(.system(size: 10, design: .monospaced)).foregroundStyle(.tertiary) }
                }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Image(systemName: "lock.shield").font(.system(size: 10))
                    Text("No sync. No distractions.").font(.system(size: 10))
                }.foregroundStyle(.tertiary).padding(.top, 9)
            }.padding(.horizontal, 20).padding(.bottom, 23)
        }
        .background(colorScheme == .dark ? Color(red: 0.09, green: 0.097, blue: 0.087) : Color.sidebarLight)
    }

    private func fileCount(_ nodes: [FileTreeNode]) -> Int { nodes.reduce(0) { $0 + ($1.isDirectory ? fileCount($1.children ?? []) : 1) } }

    private func treeRow(_ node: FileTreeNode, depth: Int) -> AnyView {
        let isExpanded = expanded.contains(node.id) || !model.fileFilter.isEmpty
        return AnyView(VStack(spacing: 1) {
            if node.isDirectory {
                Button {
                    if expanded.contains(node.id) { expanded.remove(node.id) } else { expanded.insert(node.id) }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right").font(.system(size: 8, weight: .semibold)).frame(width: 9)
                        Image(systemName: isExpanded ? "folder.fill" : "folder").font(.system(size: 12)).foregroundStyle(.secondary)
                        Text(node.name).lineLimit(1).font(.system(size: 12))
                        Spacer(minLength: 0)
                    }.padding(.leading, CGFloat(9 + depth * 14)).padding(.trailing, 8).frame(height: 30).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(.secondary)
                if isExpanded { ForEach(node.children ?? []) { treeRow($0, depth: depth + 1) } }
            } else {
                fileButton(name: node.name, selected: node.id == model.selectedID, depth: depth, icon: "doc.text") { model.openNode(node) }
            }
        })
    }

    private func fileButton(name: String, selected: Bool, depth: Int, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon).font(.system(size: 12)).foregroundStyle(selected ? Color.localAccent : .secondary)
                Text(name).font(.system(size: 12, weight: selected ? .medium : .regular)).lineLimit(1)
                Spacer(minLength: 0)
                if selected { Circle().fill(Color.localAccent).frame(width: 4, height: 4) }
            }
            .padding(.leading, CGFloat(14 + depth * 14)).padding(.trailing, 12).frame(height: 32)
            .background(selected ? Color.localAccent.opacity(0.09) : Color.clear, in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct OutlineView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("ON THIS PAGE").font(.system(size: 9, weight: .semibold)).tracking(1.3).foregroundStyle(.secondary)
                .padding(.top, 28).padding(.bottom, 19).padding(.horizontal, 20)
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(model.headings) { heading in
                        Button { model.navigate(to: heading) } label: {
                            Text(heading.text).font(.system(size: 11, weight: heading.level == 1 ? .medium : .regular))
                                .foregroundStyle(heading.level == 1 ? .primary : .secondary)
                                .lineLimit(2).multilineTextAlignment(.leading)
                                .padding(.leading, CGFloat(20 + max(0, heading.level - 2) * 10)).padding(.trailing, 15)
                                .padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    if model.headings.isEmpty {
                        Text("Headings will appear here.").font(.system(size: 11)).foregroundStyle(.tertiary).padding(.horizontal, 20)
                    }
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 7) {
                Text("FIND YOUR WAY").font(.system(size: 8, weight: .semibold)).tracking(1.2)
                HStack { Text("Find in document"); Spacer(); Text("⌘F") }
                HStack { Text("Next match"); Spacer(); Text("⌘G") }
                HStack { Text("Reload file"); Spacer(); Text("⌘R") }
            }.font(.system(size: 10)).foregroundStyle(.tertiary).padding(20)
        }
    }
}

struct FindBar: View {
    @ObservedObject var model: AppModel
    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
                FindTextField(text: $model.query, placeholder: model.mode == .source ? "Find in source…" : "Find in document…", focusRequest: model.focusSearchSerial, next: { model.nextMatch($0) }, close: model.hideFind)
                    .onChange(of: model.query) { model.resetMatches() }
                Text(model.query.isEmpty ? "" : model.matchCount == 0 ? "No matches" : "\(model.matchIndex + 1) of \(model.matchCount)")
                    .font(.system(size: 10, design: .monospaced)).foregroundStyle(model.matchCount == 0 && !model.query.isEmpty ? .orange : .secondary).fixedSize()
            }
            .padding(.horizontal, 10).frame(height: 28)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.localAccent.opacity(0.35), lineWidth: 1))
            Toggle("Aa", isOn: $model.caseSensitive).help("Match case").accessibilityLabel("Match case")
            Toggle("Ab", isOn: $model.wholeWord).help("Whole words").accessibilityLabel("Match whole words")
            Button { model.nextMatch(-1) } label: { Image(systemName: "chevron.up") }.help("Previous match (⇧⌘G)").disabled(model.matchCount == 0).accessibilityLabel("Previous match")
            Button { model.nextMatch() } label: { Image(systemName: "chevron.down") }.help("Next match (⌘G)").disabled(model.matchCount == 0).accessibilityLabel("Next match")
            Button("Done", action: model.hideFind).font(.system(size: 11))
        }
        .toggleStyle(.button).buttonStyle(.borderless).controlSize(.small)
        .padding(.horizontal, 20).frame(height: 47)
        .onChange(of: model.caseSensitive) { model.resetMatches() }
        .onChange(of: model.wholeWord) { model.resetMatches() }
        .onExitCommand { model.hideFind() }
    }
}

/// AppKit explicitly takes first responder when ⌘F is used, including when
/// a sidebar field or the WebKit view currently owns keyboard focus.
private struct FindTextField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let focusRequest: Int
    let next: (Int) -> Void
    let close: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 12)
        field.textColor = .labelColor
        field.delegate = context.coordinator
        field.setAccessibilityLabel("Find text in current document")
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return field
    }
    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        field.placeholderString = placeholder
        if field.stringValue != text { field.stringValue = text }
        if context.coordinator.lastFocus != focusRequest {
            context.coordinator.lastFocus = focusRequest
            DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        }
    }
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: FindTextField
        var lastFocus = -1
        init(_ parent: FindTextField) { self.parent = parent }
        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField { parent.text = field.stringValue }
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.next(NSEvent.modifierFlags.contains(.shift) ? -1 : 1)
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) { parent.close(); return true }
            return false
        }
    }
}
