import AppKit
import LocalMDCore
import SwiftUI
import WebKit

struct MarkdownWebView: NSViewRepresentable {
    @ObservedObject var model: AppModel
    let document: OpenDocument
    let source: Bool
    let primary: Bool
    let dark: Bool

    func makeCoordinator() -> Coordinator { Coordinator(model: model, document: document, source: source, primary: primary) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(context.coordinator.resources, forURLScheme: "localmd")
        configuration.userContentController.add(context.coordinator, name: "localmd")
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.preferences.isTextInteractionEnabled = true
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.setValue(false, forKey: "drawsBackground")
        view.allowsBackForwardNavigationGestures = false
        view.setAccessibilityLabel(source ? "Markdown source, read only" : "Rendered Markdown document")
        context.coordinator.webView = view
        // The content policy is an additional barrier alongside the document CSP.
        let rules = "[{\"trigger\":{\"url-filter\":\"^https?://\"},\"action\":{\"type\":\"block\"}}]"
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "LocalMD-Offline-v1", encodedContentRuleList: rules) { list, _ in
            DispatchQueue.main.async {
                if let list { configuration.userContentController.add(list) }
                view.load(URLRequest(url: URL(string: "localmd://app/index.html")!))
            }
        }
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.document = document
        coordinator.source = source
        coordinator.primary = primary
        coordinator.dark = dark
        coordinator.resources.document = document
        coordinator.update()
    }

    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        view.configuration.userContentController.removeScriptMessageHandler(forName: "localmd")
        coordinator.webView = nil
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        weak var model: AppModel?
        weak var webView: WKWebView?
        var document: OpenDocument
        var source: Bool
        var primary: Bool
        var dark = false
        let resources: LocalResourceHandler
        private var ready = false
        private var lastRenderKey: String?
        private var lastSearchKey: String?
        private var lastTheme: String?
        private var lastFontSize: Double?
        private var lastNavigation = -1
        private var renderGeneration = 0
        private var rendering = false

        init(model: AppModel, document: OpenDocument, source: Bool, primary: Bool) {
            self.model = model
            self.document = document
            self.source = source
            self.primary = primary
            self.resources = LocalResourceHandler(document: document)
        }

        func update() {
            guard ready, let model, let webView else { return }
            let renderKey = "\(document.token):\(document.file.contentFingerprint):\(source)"
            let theme = dark ? "dark" : "light"
            if lastRenderKey != renderKey {
                lastRenderKey = renderKey
                lastSearchKey = nil
                lastTheme = theme
                lastFontSize = model.fontSize
                renderGeneration += 1
                let generation = renderGeneration
                rendering = true
                let payload: [String: Any] = [
                    "content": document.file.content,
                    "kind": source || document.file.kind == .plainText ? "plainText" : "markdown",
                    "theme": theme, "fontSize": model.fontSize, "documentToken": document.token
                ]
                webView.callAsyncJavaScript("return await window.localmd.render(payload)", arguments: ["payload": payload], in: nil, in: .page) { [weak self] result in
                    guard let self, generation == self.renderGeneration else { return }
                    self.rendering = false
                    if case .failure = result, self.primary {
                        self.model?.errorMessage = "The Markdown preview could not be rendered. Try Source view or reload the file."
                    }
                    self.update()
                }
                return
            }
            guard !rendering else { return }
            if lastTheme != theme {
                lastTheme = theme
                call("window.localmd.setTheme(theme)", arguments: ["theme": theme])
            }
            if lastFontSize != model.fontSize {
                lastFontSize = model.fontSize
                call("window.localmd.setFontSize(size)", arguments: ["size": model.fontSize])
            }
            let searchKey = "\(model.query):\(model.caseSensitive):\(model.wholeWord):\(model.matchIndex):\(primary)"
            if lastSearchKey != searchKey {
                lastSearchKey = searchKey
                call("return window.localmd.find(options)", arguments: ["options": ["query": primary && model.searchVisible ? model.query : "", "caseSensitive": model.caseSensitive, "wholeWord": model.wholeWord, "index": model.matchIndex]])
            }
            if primary, lastNavigation != model.navigationSerial, let heading = model.navigationHeading {
                lastNavigation = model.navigationSerial
                call("window.localmd.scrollToHeading(id)", arguments: ["id": heading])
            }
        }

        private func call(_ code: String, arguments: [String: Any]) {
            webView?.callAsyncJavaScript(code, arguments: arguments, in: nil, in: .page, completionHandler: nil)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame,
                  message.frameInfo.request.url?.host == "app",
                  let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            switch type {
            case "ready": ready = true; update()
            case "rendered":
                guard primary, body["documentToken"] as? String == document.token else { return }
                let values = body["headings"] as? [[String: Any]] ?? []
                model?.headings = values.prefix(1000).compactMap {
                    guard let id = $0["id"] as? String, let text = $0["text"] as? String, let level = $0["level"] as? Int else { return nil }
                    return DocumentHeading(id: id, text: text, level: level)
                }
            case "search":
                guard primary, !rendering, let count = body["total"] as? Int, let index = body["index"] as? Int else { return }
                if model?.matchCount != count { model?.matchCount = max(0, count) }
                if index >= 0, model?.matchIndex != index { model?.matchIndex = index }
            case "link":
                if let href = body["href"] as? String { model?.handleLink(href, from: document) }
            case "copy":
                if let text = body["text"] as? String, text.utf8.count <= 1024 * 1024 {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }
            case "error":
                if primary { model?.errorMessage = "A part of this document could not be rendered. The source file is unchanged." }
            default: break
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let url = navigationAction.request.url
            let isShell = url?.scheme == "localmd" && url?.host == "app" && url?.path == "/index.html"
            decisionHandler(isShell && navigationAction.navigationType == .other ? .allow : .cancel)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? { nil }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            ready = false
            lastRenderKey = nil
            webView.reload()
        }
    }
}

final class LocalResourceHandler: NSObject, WKURLSchemeHandler {
    var document: OpenDocument
    private let assetRoot: URL
    private let maximumImageBytes = 15 * 1024 * 1024
    private let types: [String: String] = [
        "html": "text/html", "js": "text/javascript", "css": "text/css", "woff": "font/woff", "woff2": "font/woff2", "ttf": "font/ttf",
        "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif", "webp": "image/webp", "avif": "image/avif", "svg": "image/svg+xml", "bmp": "image/bmp", "ico": "image/x-icon"
    ]

    init(document: OpenDocument) {
        self.document = document
        self.assetRoot = AppResources.bundle.url(forResource: "Renderer", withExtension: nil)!
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        do {
            guard let url = urlSchemeTask.request.url, url.scheme == "localmd" else { throw URLError(.unsupportedURL) }
            let target: URL
            let encodedPath = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath ?? ""
            if url.host == "app" {
                let relative = String(encodedPath.dropFirst())
                target = try ResourcePolicy.resolve(relativePath: relative, documentURL: assetRoot.appendingPathComponent("index.html"), allowedRoot: assetRoot)
            } else if url.host == "document" {
                let parts = encodedPath.dropFirst().split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
                guard parts.count == 2, parts[0] == Substring(document.token) else { throw URLError(.noPermissionsToReadFile) }
                target = try ResourcePolicy.resolve(relativePath: String(parts[1]), documentURL: document.file.url, allowedRoot: document.allowedRoot)
                guard types[target.pathExtension.lowercased()]?.hasPrefix("image/") == true else { throw URLError(.unsupportedURL) }
            } else { throw URLError(.unsupportedURL) }
            guard let mime = types[target.pathExtension.lowercased()] else { throw URLError(.unsupportedURL) }
            let attributes = try FileManager.default.attributesOfItem(atPath: target.path)
            guard (attributes[.type] as? FileAttributeType) == .typeRegular else { throw URLError(.noPermissionsToReadFile) }
            if url.host == "document", (attributes[.size] as? NSNumber)?.intValue ?? Int.max > maximumImageBytes { throw URLError(.dataLengthExceedsMaximum) }
            let handle = try FileHandle(forReadingFrom: target)
            defer { try? handle.close() }
            let maximumBytes = url.host == "document" ? maximumImageBytes : 20 * 1024 * 1024
            let data = try handle.read(upToCount: maximumBytes + 1) ?? Data()
            guard data.count <= maximumBytes else { throw URLError(.dataLengthExceedsMaximum) }
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": mime, "Content-Length": "\(data.count)", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff", "Content-Security-Policy": mime == "image/svg+xml" ? "default-src 'none'; style-src 'unsafe-inline'" : "default-src 'none'; script-src localmd:; style-src localmd: 'unsafe-inline'; img-src localmd:; font-src localmd:; connect-src 'none'; frame-src 'none'; object-src 'none'; base-uri 'none'; form-action 'none'"])!
            urlSchemeTask.didReceive(response)
            urlSchemeTask.didReceive(data)
            urlSchemeTask.didFinish()
        } catch { urlSchemeTask.didFailWithError(error) }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}
