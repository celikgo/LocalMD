import AppKit
import Foundation
import WebKit
import XCTest
import LocalMDCore
@testable import LocalMDApp

final class WebKitRendererTests: XCTestCase {
    /// Exercises the actual bundled JS in Apple's rendering engine through the native
    /// resource handler. This catches packaging, CSP, URL decoding, and engine differences
    /// that a JavaScript DOM test alone cannot cover.
    @MainActor
    func testBundledRendererLoadsOfflineWithRichMarkdownAndNestedImage() async throws {
        _ = NSApplication.shared
        let fixture = try TestWorkspace()
        defer { fixture.remove() }
        let markdown = """
        # Renderer smoke

        The API **client** handles requests.[^note]

        | Method | Path |
        | --- | --- |
        | GET | /api |

        ```typescript
        const client = true;
        ```

        Inline math: $E = mc^2$.

        ```mermaid
        flowchart LR
          Client --> Server
        ```

        ![Local image](assets/preview%20image.png)
        ![Remote image](https://example.invalid/tracker.png)

        [^note]: A local footnote.
        """
        let documentURL = try fixture.write("README.md", markdown)
        let imageDirectory = try fixture.directory("assets")
        let png = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a6e0AAAAASUVORK5CYII="))
        try png.write(to: imageDirectory.appendingPathComponent("preview image.png"))
        let document = OpenDocument(token: UUID().uuidString,
            file: try DocumentLoader.load(url: documentURL), allowedRoot: fixture.root, isWelcome: false)
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let resources = LocalResourceHandler(document: document)
        configuration.setURLSchemeHandler(resources, forURLScheme: "localmd")
        let ready = expectation(description: "Bundled renderer ready")
        let harness = RendererMessageHarness(ready: ready)
        configuration.userContentController.add(harness, name: "localmd")
        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 1000, height: 700), configuration: configuration)
        webView.navigationDelegate = harness
        defer {
            webView.stopLoading()
            configuration.userContentController.removeScriptMessageHandler(forName: "localmd")
        }
        webView.load(URLRequest(url: URL(string: "localmd://app/index.html")!))
        await fulfillment(of: [ready], timeout: 6)
        guard harness.isReady else {
            XCTFail("Renderer did not initialize: \(harness.navigationError?.localizedDescription ?? "no bridge message")")
            throw IntegrationTestError.rendererNotReady
        }
        let payload: [String: Any] = ["content": markdown, "kind": "markdown", "theme": "light", "fontSize": 16, "documentToken": document.token]
        _ = try await call(webView, "return await window.localmd.render(payload)", arguments: ["payload": payload])
        let result = try await call(webView, """
        const image = document.querySelector('img[alt="Local image"]');
        if (image && !image.complete) {
          await Promise.race([
            new Promise(resolve => { image.addEventListener('load', resolve, {once:true}); image.addEventListener('error', resolve, {once:true}); }),
            new Promise(resolve => setTimeout(resolve, 1500))
          ]);
        }
        return {
          heading: document.querySelector('h1')?.id,
          tableRows: document.querySelectorAll('table tbody tr').length,
          math: document.querySelectorAll('.katex').length,
          diagram: document.querySelectorAll('.diagram svg').length,
          footnotes: document.querySelectorAll('.footnotes').length,
          highlightedCode: document.querySelectorAll('.hljs-keyword').length,
          imageWidth: image?.naturalWidth || 0,
          remoteImages: document.querySelectorAll('img[src^="http"]').length,
          blockedPlaceholder: document.querySelectorAll('.image-unavailable').length
        };
        """) as? [String: Any]
        let stats = try XCTUnwrap(result)
        XCTAssertEqual(stats["heading"] as? String, "renderer-smoke")
        XCTAssertEqual(stats["tableRows"] as? Int, 1)
        XCTAssertEqual(stats["math"] as? Int, 1)
        XCTAssertEqual(stats["diagram"] as? Int, 1)
        XCTAssertEqual(stats["footnotes"] as? Int, 1)
        XCTAssertGreaterThan(stats["highlightedCode"] as? Int ?? 0, 0)
        XCTAssertEqual(stats["imageWidth"] as? Int, 1, "Nested percent-encoded local image must load through the native path boundary")
        XCTAssertEqual(stats["remoteImages"] as? Int, 0)
        XCTAssertEqual(stats["blockedPlaceholder"] as? Int, 1)

        let search = try await call(webView, "return window.localmd.find({query:'API client', wholeWord:true, index:0})") as? [String: Any]
        XCTAssertEqual(search?["total"] as? Int, 1, "Search must match text spanning inline markup")
        let policy = try await call(webView, """
        const violations = [];
        document.addEventListener('securitypolicyviolation', event => violations.push(event.effectiveDirective), {once:true});
        let rejected = false;
        try { await fetch('https://example.invalid/localmd-network-probe'); } catch { rejected = true; }
        await new Promise(resolve => setTimeout(resolve, 30));
        return { rejected, violations };
        """) as? [String: Any]
        XCTAssertEqual(policy?["rejected"] as? Bool, true)
        XCTAssertTrue((policy?["violations"] as? [String] ?? []).contains("connect-src"), "CSP must block before any outbound request")
        XCTAssertNil(harness.navigationError)
        XCTAssertTrue(harness.renderErrors.isEmpty)
    }

    @MainActor
    private func call(_ webView: WKWebView, _ code: String, arguments: [String: Any] = [:]) async throws -> Any {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Any, Error>) in
            webView.callAsyncJavaScript(code, arguments: arguments, in: nil, in: .page) {
                continuation.resume(with: $0)
            }
        }
    }
}

@MainActor
private final class RendererMessageHarness: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    private let ready: XCTestExpectation
    var isReady = false
    var navigationError: Error?
    var renderErrors: [[String: Any]] = []

    init(ready: XCTestExpectation) { self.ready = ready }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        if type == "ready", !isReady { isReady = true; ready.fulfill() }
        if type == "error" { renderErrors.append(body) }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        navigationError = error
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        navigationError = error
    }
}
