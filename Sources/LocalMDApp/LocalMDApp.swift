import AppKit
import SwiftUI

@main
struct LocalMDApp: App {
    @NSApplicationDelegateAdaptor(ApplicationDelegate.self) private var delegate
    @StateObject private var model = AppModel()

    init() {
        if CommandLine.arguments.contains("--verify-resources") {
            let bundle = AppResources.bundle
            let required = ["Renderer/index.html", "Renderer/renderer.js", "Renderer/reader.css", "Welcome.md"]
            guard let root = bundle.resourceURL, required.allSatisfy({ FileManager.default.fileExists(atPath: root.appendingPathComponent($0).path) }) else {
                fputs("LocalMD resources are incomplete.\n", stderr)
                exit(1)
            }
            print(bundle.bundleURL.path)
            exit(0)
        }
    }

    var body: some Scene {
        Window("LocalMD", id: "workspace") {
            WorkspaceView(model: model)
                .frame(minWidth: 840, minHeight: 540)
                .preferredColorScheme(model.theme.colorScheme)
                .onAppear {
                    delegate.model = model
                    delegate.openPendingFiles()
                }
        }
        .defaultSize(width: 1280, height: 840)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open File…", action: model.chooseFiles).keyboardShortcut("o")
                Button("Open Folder…", action: model.chooseFolder).keyboardShortcut("o", modifiers: [.command, .shift])
                Divider()
                Button("Close Tab", action: model.closeSelected).keyboardShortcut("w").disabled(model.selected == nil)
            }
            CommandGroup(replacing: .saveItem) {
                Button("Reload from Disk", action: model.reload).keyboardShortcut("r").disabled(model.selected?.isWelcome != false)
                Button("Reveal in Finder", action: model.revealInFinder).keyboardShortcut("r", modifiers: [.command, .shift]).disabled(model.selected?.isWelcome != false)
            }
            CommandGroup(after: .textEditing) {
                Divider()
                Button("Find in Document…", action: model.showFind).keyboardShortcut("f").disabled(model.selected == nil)
                Button("Find Next") { model.nextMatch() }.keyboardShortcut("g")
                Button("Find Previous") { model.nextMatch(-1) }.keyboardShortcut("g", modifiers: [.command, .shift])
            }
            CommandGroup(after: .toolbar) {
                Picker("Reading Mode", selection: $model.mode) {
                    ForEach(ReadingMode.allCases) { Text($0.rawValue).tag($0) }
                }
                Divider()
                Button(model.sidebarVisible ? "Hide Sidebar" : "Show Sidebar") { model.sidebarVisible.toggle() }.keyboardShortcut("s", modifiers: [.command, .control])
                Button(model.outlineVisible ? "Hide Outline" : "Show Outline") { model.outlineVisible.toggle() }.keyboardShortcut("t", modifiers: [.command, .control])
                Divider()
                Button("Increase Text Size") { model.zoom(1) }.keyboardShortcut("+")
                Button("Decrease Text Size") { model.zoom(-1) }.keyboardShortcut("-")
                Button("Actual Text Size") { model.fontSize = 16 }.keyboardShortcut("0")
                Picker("Appearance", selection: $model.theme) {
                    ForEach(AppTheme.allCases) { Text($0.rawValue).tag($0) }
                }
            }
        }
    }
}

@MainActor
final class ApplicationDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel?
    private var pending: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        pending += CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-") }.map { URL(fileURLWithPath: $0) }
        openPendingFiles()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let model { model.openURLs(urls) } else { pending += urls }
    }

    func openPendingFiles() {
        guard let model, !pending.isEmpty else { return }
        let urls = pending
        pending = []
        model.openURLs(urls)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
