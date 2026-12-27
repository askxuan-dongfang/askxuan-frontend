import AppKit
import SwiftUI
import WebKit

@MainActor
final class AdminSession: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, WKScriptMessageHandler {
    let route: PortalRoute
    let webView: WKWebView
    @Published private(set) var loading = false
    @Published private(set) var progress = 0.0
    @Published private var webHistory = (back: false, forward: false)
    @Published private var pageHistory = (back: false, forward: false)
    var canGoBack: Bool { webHistory.back || pageHistory.back }
    var canGoForward: Bool { webHistory.forward || pageHistory.forward }
    let navigation = ManagementNavigation()
    @Published private(set) var appearance: ColorScheme?
    @Published private(set) var failure: String?
    @Published var downloadMessage: String?
    @Published var preview: WKWebView?
    private var retryURL: URL?
    private var observations: [NSKeyValueObservation] = []
    private var activeDownloads: [ObjectIdentifier: WKDownload] = [:]
    private var destinations: [ObjectIdentifier: URL] = [:]

    init(route: PortalRoute = .configured, store: WKWebsiteDataStore? = nil) {
        self.route = route
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store ?? WKWebsiteDataStore(forIdentifier: route.storeID)
        configuration.applicationNameForUserAgent = "AskXuanMac/0.0.1"
        // Backups use a signed window.open after the request finishes. Check every popup below.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        let bridge = webView.configuration.userContentController
        bridge.add(WeakMessageHandler(self), name: "portal")
        bridge.addUserScript(WKUserScript(source: ManagementBridge.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        bridge.addUserScript(WKUserScript(source: Self.bridgeScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        observations = [
            webView.observe(\.isLoading, options: [.new]) { [weak self] view, _ in Task { @MainActor in self?.loading = view.isLoading } },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in Task { @MainActor in self?.progress = view.estimatedProgress } },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in Task { @MainActor in self?.webHistory.back = view.canGoBack } },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in Task { @MainActor in self?.webHistory.forward = view.canGoForward } },
            webView.observe(\.url, options: [.new]) { [weak self] _, _ in Task { @MainActor in self?.updatePageHistory() } }
        ]
    }

    // Let the web app decide which menus exist for this account. No login data crosses the bridge.
    private static let bridgeScript = """
        (() => {
          const send = message => window.webkit.messageHandlers.portal.postMessage(message);
          window.addEventListener('askxuan:language-change', e => send({ language: e.detail.preference }));
          window.addEventListener('askxuan:admin-theme-change', e => send({ theme: e.detail.preference }));
          window.print = () => send({ print: true });
        })();
        """

    func updateLanguage(_ preference: LanguagePreference) {
        L10n.store.preference = preference
        guard let url = webView.url, route.owns(url) else { return }
        webView.callAsyncJavaScript("""
            localStorage.setItem('askxuan-language', value);
            window.dispatchEvent(new StorageEvent('storage', { key: 'askxuan-language' }));
            """, arguments: ["value": preference.rawValue], in: nil, in: .page)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let url = message.frameInfo.request.url,
              route.owns(url), let item = message.body as? [String: Any] else { return }
        if let raw = item["language"] as? String, let preference = LanguagePreference(rawValue: raw) {
            L10n.store.preference = preference
        } else if let theme = item["theme"] as? String {
            appearance = theme == "dark" ? .dark : theme == "light" ? .light : nil
        } else if item["type"] as? String == "management" {
            navigation.receive(item)
        } else if item["print"] as? Bool == true {
            printPage()
        }
    }

    func choose(_ id: Int) {
        webView.evaluateJavaScript(ManagementBridge.choose(id))
    }

    func searchMenu() {
        webView.window?.makeFirstResponder(webView)
        webView.evaluateJavaScript("""
            (() => {
              document.querySelector('.ax-admin-nav-toggle[aria-expanded="false"]')?.click();
              queueMicrotask(() => {
                const field = document.querySelector('#admin-navigation .menu-search input');
                field?.focus();
                field?.select();
              });
            })()
            """)
    }

    func load(_ url: URL) {
        guard route.owns(url) else { return }
        failure = nil
        retryURL = url
        webView.load(URLRequest(url: url))
    }

    func home() { load(route.home) }

    func reload() {
        if failure != nil, let retryURL { load(retryURL) }
        else if webView.url == nil { home() }
        else { failure = nil; webView.reload() }
    }

    // WebKit can skip script-created history entries after multiple rapid Vue transitions.
    private func updatePageHistory() {
        guard let url = webView.url, route.owns(url) else { return }
        webView.evaluateJavaScript("[!!history.state?.back, !!history.state?.forward]") { [weak self] value, _ in
            guard let self, self.webView.url == url, let flags = value as? [Bool], flags.count == 2 else { return }
            self.pageHistory = (flags[0], flags[1])
        }
    }

    func back() {
        webView.evaluateJavaScript("history.back()")
    }

    func forward() {
        webView.evaluateJavaScript("history.forward()")
    }

    func zoom(by delta: Double) { webView.pageZoom = min(2, max(0.5, webView.pageZoom + delta)) }

    func openInBrowser() {
        if let url = webView.url, let safe = route.browserURL(url) {
            NSWorkspace.shared.open(safe)
        }
    }

    func printPage() {
        guard let window = webView.window else { return }
        let operation = webView.printOperation(with: NSPrintInfo.shared)
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { failure = nil }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        self.navigation.reset()
        pageHistory = (false, false)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        retryURL = nil
        updatePageHistory()
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { show(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { show(error) }
    private func show(_ error: Error) {
        let detail = error as NSError
        guard detail.code != NSURLErrorCancelled,
              !(detail.domain == "WebKitErrorDomain" && detail.code == 102) else { return }
        if let url = detail.userInfo[NSURLErrorFailingURLErrorKey] as? URL, route.owns(url) {
            retryURL = url
        }
        failure = error.localizedDescription
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { failure = "页面进程已暂停，请重新载入。" }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { decisionHandler(.cancel); return }
        let firstParty = route.sameOrigin(url)
        let blob = url.scheme == "blob" && URL(string: String(url.absoluteString.dropFirst(5))).map { route.sameOrigin($0) } == true
        if action.shouldPerformDownload && (firstParty || blob) { decisionHandler(.download); return }
        if action.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }
        if action.targetFrame == nil {
            openPopup(url, from: action.sourceFrame)
            decisionHandler(.cancel)
            return
        }
        if route.owns(url) { decisionHandler(.allow); return }
        if action.navigationType == .linkActivated {
            if let preview = route.customerPreview(url) {
                NSWorkspace.shared.open(preview)
            } else if ["mailto", "tel"].contains(url.scheme ?? "") {
                NSWorkspace.shared.open(url)
            } else if !firstParty, url.scheme == "https", url.query == nil, url.user == nil, url.password == nil {
                NSWorkspace.shared.open(url)
            }
        }
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if response.isForMainFrame, let url = response.response.url, !route.owns(url) {
            decisionHandler(.cancel)
            return
        }
        if response.isForMainFrame, let http = response.response as? HTTPURLResponse, http.statusCode >= 400 {
            if let url = http.url, route.owns(url) { retryURL = url }
            failure = L10n.text("服务器返回 \(http.statusCode)，请稍后重试。")
            decisionHandler(.cancel)
            return
        }
        let disposition = (response.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition") ?? ""
        decisionHandler(!response.canShowMIMEType || disposition.lowercased().contains("attachment") ? .download : .allow)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url { openPopup(url, from: action.sourceFrame) }
        return nil
    }

    private func openPopup(_ url: URL, from frame: WKFrameInfo) {
        guard frame.isMainFrame, let source = frame.request.url, route.owns(source),
              url.user == nil, url.password == nil else { return }
        let sameSite = route.sameOrigin(url)
        guard sameSite || url.scheme == "https" else { return }
        if let publicURL = route.customerPreview(url) {
            NSWorkspace.shared.open(publicURL)
        } else if route.role == .platform && url.lastPathComponent.hasSuffix(".sql.gz") {
            // Presigned backups stay in WebKit, never in browser history or SwiftUI view state.
            webView.startDownload(using: URLRequest(url: url)) { [weak self] in self?.track($0) }
        } else if route.owns(url) {
            load(url)
        } else if !sameSite || !PortalRole.allCases.contains(where: { $0.contains(url.path) }) {
            // A preview must not navigate away from a half-edited form or read admin storage.
            let config = WKWebViewConfiguration()
            config.websiteDataStore = .nonPersistent()
            config.defaultWebpagePreferences.allowsContentJavaScript = false
            let imageView = WKWebView(frame: .zero, configuration: config)
            imageView.allowsMagnification = true
            imageView.load(URLRequest(url: url))
            preview = imageView
        }
    }
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        present(panel) { result in completionHandler(result == .OK ? panel.urls : nil) }
    }
    private func present(_ panel: NSSavePanel, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        if let window = webView.window { panel.beginSheetModal(for: window, completionHandler: completion) }
        else { panel.begin(completionHandler: completion) }
    }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        alert(L10n.lookup(message), buttons: ["好"]) { _ in completionHandler() }
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        alert(L10n.lookup(message), buttons: ["确定", "取消"]) { completionHandler($0 == .alertFirstButtonReturn) }
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let field = NSTextField(string: defaultText ?? "")
        field.frame = NSRect(x: 0, y: 0, width: 320, height: 24)
        alert(L10n.lookup(prompt), buttons: ["确定", "取消"], accessory: field) { completionHandler($0 == .alertFirstButtonReturn ? field.stringValue : nil) }
    }
    private func alert(_ message: String, buttons: [String], accessory: NSView? = nil, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        let alert = NSAlert(); alert.messageText = L10n.lookup(route.adminTitle); alert.informativeText = L10n.lookup(message)
        buttons.forEach { alert.addButton(withTitle: L10n.lookup($0)) }; alert.accessoryView = accessory
        if let window = webView.window { alert.beginSheetModal(for: window, completionHandler: completion) }
        else { completion(.alertSecondButtonReturn) }
    }
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { track(download) }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { track(download) }
    private func track(_ download: WKDownload) { activeDownloads[ObjectIdentifier(download)] = download; download.delegate = self }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let panel = NSSavePanel(); panel.nameFieldStringValue = (suggestedFilename as NSString).lastPathComponent
        present(panel) { [weak self] result in
            let url = result == .OK ? panel.url : nil
            if let url { self?.destinations[ObjectIdentifier(download)] = url }
            completionHandler(url)
        }
    }
    func downloadDidFinish(_ download: WKDownload) {
        let key = ObjectIdentifier(download)
        if let url = destinations.removeValue(forKey: key) { downloadMessage = "已保存：\(url.lastPathComponent)" }
        activeDownloads.removeValue(forKey: key)
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let key = ObjectIdentifier(download); destinations.removeValue(forKey: key); activeDownloads.removeValue(forKey: key)
        if (error as NSError).code != NSURLErrorCancelled { downloadMessage = "下载失败：\(error.localizedDescription)" }
    }
}

@MainActor
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var session: AdminSession?
    init(_ session: AdminSession) { self.session = session }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        session?.userContentController(userContentController, didReceive: message)
    }
}
