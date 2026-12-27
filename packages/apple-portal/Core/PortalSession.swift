import Combine
import SwiftUI
import WebKit

/// The document owns the business session. Native controls invoke the mounted
/// page without copying login state, permissions or form data into Swift.
@MainActor
final class PortalSession: NSObject, ObservableObject {
    let route: PortalRoute
    var role: PortalRole { route.role }
    let personal = PersonalNavigation()
    let management = ManagementNavigation()
    let webView: WKWebView
    weak var notifications: PortalNotifications?

    @Published private var webHistory = (back: false, forward: false)
    @Published private var pageHistory = (back: false, forward: false)
    var canGoBack: Bool { webHistory.back || pageHistory.back }
    var canGoForward: Bool { webHistory.forward || pageHistory.forward }
    @Published private(set) var title = ""
    @Published private(set) var loading = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var language = "zh-Hans"
    @Published private(set) var scheme: ColorScheme?
    @Published private(set) var ready = false
    @Published private(set) var failedURL: URL?
    @Published var showingTools = false
    @Published var downloadError = false
    @Published var popup: PortalWindow?
    @Published var pageZoom = 1.0 {
        didSet { webView.pageZoom = pageZoom }
    }

    private var observations = [NSKeyValueObservation]()
    private var started = false
    private var downloads = [ObjectIdentifier: WKDownload]()
    private var files = [ObjectIdentifier: URL]()

    init(route: PortalRoute) {
        self.route = route
        let config = WKWebViewConfiguration()
        config.applicationNameForUserAgent = "AskXuan/\(route.role.rawValue)"
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.preferences.isElementFullscreenEnabled = true
        // Signed backup URLs arrive after an asynchronous request, outside the tap event.
        config.preferences.javaScriptCanOpenWindowsAutomatically = route.role == .platform
        // Each bundle gets its own persistent container. Local tests must never reuse it.
        #if DEBUG
        if ["localhost", "127.0.0.1"].contains(route.origin.host) { config.websiteDataStore = .nonPersistent() }
        #endif
        let controller = config.userContentController
        let script = route.role.isPersonal ? PersonalBridge.script : ManagementBridge.script
        for source in [Self.appearanceScript, script, route.role.isPersonal ? PortalNotifications.script : ""] where !source.isEmpty {
            controller.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        controller.add(PortalMessageHandler(self), name: "portal")
        configure(webView)
        webView.accessibilityIdentifier = "portal.\(role.rawValue)"
        webView.isFindInteractionEnabled = true
        let tools = UILongPressGestureRecognizer(target: self, action: #selector(toolGesture(_:)))
        tools.numberOfTouchesRequired = 2
        webView.addGestureRecognizer(tools)
        observations = [
            webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.webHistory.back = view.canGoBack }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.webHistory.forward = view.canGoForward }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.loading = view.isLoading }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.progress = view.estimatedProgress }
            },
            webView.observe(\.url, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.updateHistory() }
            },
            webView.observe(\.title, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.title = view.title ?? "" }
            }
        ]
    }

    private func configure(_ view: WKWebView) {
        view.navigationDelegate = self
        view.uiDelegate = self
        view.isOpaque = false
        view.backgroundColor = .clear
        view.underPageBackgroundColor = UIColor(named: "Paper")
        view.allowsBackForwardNavigationGestures = true
        // SwiftUI owns the safe areas, including keyboard and management toolbar.
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.keyboardDismissMode = .interactive
        view.scrollView.backgroundColor = .clear
    }

    func start() {
        guard !started else { return }
        home()
    }

    func open(_ link: URL) {
        guard let url = route.destination(link) else { return }
        started = true
        popup = nil
        failedURL = nil
        webView.load(URLRequest(url: url))
    }

    func home() { open(route.home) }

    func reload() {
        if let failedURL { open(failedURL) }
        else if let url = webView.url, route.owns(url) { webView.reload() }
        else { home() }
    }

    // Vue pushes several entries without loading another document. Native
    // goBack() may skip them. Ask the same router history used by the page.
    private func updateHistory() {
        guard let url = webView.url, route.owns(url) else { return }
        webView.evaluateJavaScript("[!!history.state?.back || history.state?.idx > 0, !!history.state?.forward]") { [weak self] value, _ in
            guard let self, self.webView.url == url, let flags = value as? [Bool], flags.count == 2 else { return }
            self.pageHistory = (flags[0], flags[1])
        }
    }

    func back() {
        if failedURL != nil {
            failedURL = nil
            if !ready { home() }
        } else if canGoBack { run("history.back()") }
    }

    func forward() { if canGoForward { run("history.forward()") } }

    func run(_ javaScript: String) {
        guard let url = webView.url, route.owns(url) else { return }
        webView.evaluateJavaScript(javaScript, completionHandler: nil)
    }

    func presentTools() {
        webView.endEditing(true)
        showingTools = true
    }

    @objc private func toolGesture(_ recognizer: UILongPressGestureRecognizer) {
        if recognizer.state == .began { presentTools() }
    }

    func text(_ simplified: String, _ traditional: String, _ english: String) -> String {
        switch language {
        case "zh-Hant": traditional
        case "en": english
        default: simplified
        }
    }

    private static let appearanceScript = #"""
    (() => {
      const root = document.documentElement;
      const send = value => window.webkit.messageHandlers.portal.postMessage(value);
      const sync = () => send({type:'appearance', theme:localStorage.getItem('askxuan-theme') || 'system', language:root.lang});
      new MutationObserver(sync).observe(root, {attributeFilter:['lang','data-theme','data-theme-preference']});
      window.addEventListener('pageshow', sync);
      window.print = () => send({type:'print'});
      sync();
    })();
    """#

    fileprivate func receive(_ message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let source = message.frameInfo.request.url,
              route.owns(source), let view = message.webView, let current = view.url, route.owns(current),
              let payload = message.body as? [String: Any], let type = payload["type"] as? String else { return }
        if type == "print" { printPage(view); return }
        guard view === webView else { return }
        switch type {
        case "personal" where role.isPersonal: personal.receive(payload)
        case "notifications" where role.isPersonal: notifications?.receive(payload)
        case "management" where !role.isPersonal: management.receive(payload)
        case "appearance":
            if let value = payload["language"] as? String, ["zh-Hans","zh-Hant","en"].contains(value) {
                language = value
            }
            switch payload["theme"] as? String {
            case "light": scheme = .light
            case "dark": scheme = .dark
            default: scheme = nil
            }
        default: break
        }
    }
}

private final class PortalMessageHandler: NSObject, WKScriptMessageHandler {
    weak var session: PortalSession?
    init(_ session: PortalSession) { self.session = session }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        session?.receive(message)
    }
}

struct PortalWindow: Identifiable {
    enum Kind { case page, preview, checkout }
    let id = UUID()
    let view: WKWebView
    let kind: Kind
}

extension PortalSession: WKNavigationDelegate {
    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler decide: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { decide(.cancel); return }
        if action.targetFrame?.isMainFrame == false { decide(.allow); return }
        let blob = url.scheme == "blob" && URL(string: String(url.absoluteString.dropFirst(5))).map(route.sameOrigin) == true
        if (action.shouldPerformDownload && (route.sameOrigin(url) || blob || url.scheme == "data")) || blob {
            decide(.download)
            return
        }
        if let popup, popup.view === view {
            switch popup.kind {
            case .checkout:
                if route.owns(url) { decide(.cancel); open(url); return }
                decide(url.scheme == "https" ? .allow : .cancel)
                return
            case .preview:
                decide(url.scheme == "https" || route.sameOrigin(url) ? .allow : .cancel)
                return
            case .page:
                if url.path == role.root, route.owns(url) {
                    decide(.cancel)
                    self.popup = nil
                    return
                }
            }
        }
        if route.owns(url) { decide(.allow); return }
        decide(.cancel)
        if role == .customer, url.scheme == "https", url.host == "checkout.stripe.com" {
            presentIsolated(action.request, kind: .checkout)
        } else if action.targetFrame == nil {
            handlePopup(action)
        } else if let preview = route.publicPreview(url) {
            UIApplication.shared.open(preview)
        } else if route.sameOrigin(url), ["/uploads/", "/api/", "/media/", "/files/"].contains(where: url.path.hasPrefix) {
            startDownload(action.request)
        } else if !route.sameOrigin(url), ["https", "mailto", "tel", "sms"].contains(url.scheme),
                  url.user == nil, url.password == nil, action.navigationType == .linkActivated {
            UIApplication.shared.open(url)
        }
    }

    private func handlePopup(_ action: WKNavigationAction) {
        guard let url = action.request.url, let source = action.sourceFrame.request.url,
              action.sourceFrame.isMainFrame, route.owns(source),
              url.user == nil, url.password == nil,
              route.sameOrigin(url) || url.scheme == "https" else { return }
        if let preview = route.publicPreview(url) {
            UIApplication.shared.open(preview)
        } else if role == .platform && url.lastPathComponent.hasSuffix(".sql.gz") {
            startDownload(action.request)
        } else if !role.isPersonal, !route.sameOrigin(url) || !PortalRole.allCases.contains(where: { $0.contains(url.path) }) {
            presentIsolated(action.request, kind: .preview)
        } else if !route.sameOrigin(url), action.navigationType == .linkActivated {
            UIApplication.shared.open(url)
        }
    }

    private func presentIsolated(_ request: URLRequest, kind: PortalWindow.Kind) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = kind == .checkout
        let view = WKWebView(frame: .zero, configuration: config)
        configure(view)
        popup = PortalWindow(view: view, kind: kind)
        view.load(request)
    }

    private func startDownload(_ request: URLRequest) {
        webView.startDownload(using: request) { [weak self] in self?.track($0) }
    }

    func webView(_ view: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler decide: @escaping (WKNavigationResponsePolicy) -> Void) {
        if response.isForMainFrame, let url = response.response.url,
           (view === webView || popup?.kind == .page), !route.owns(url) {
            decide(.cancel)
            return
        }
        let http = response.response as? HTTPURLResponse
        let attachment = http?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().contains("attachment") == true
        if !response.canShowMIMEType || attachment { decide(.download); return }
        if view === webView, response.isForMainFrame, let http, http.statusCode >= 400, let url = http.url {
            failedURL = url
            decide(.cancel)
            return
        }
        decide(.allow)
    }

    func webView(_ view: WKWebView, didCommit navigation: WKNavigation!) {
        guard view === webView else { return }
        pageHistory = (false, false)
        personal.reset()
        management.reset()
        failedURL = nil
    }

    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) {
        if view === webView {
            ready = true
            updateHistory()
        }
    }

    func webView(_ view: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failed(view, error)
    }

    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        failed(view, error)
    }

    private func failed(_ view: WKWebView, _ error: Error) {
        let problem = error as NSError
        if problem.domain == NSURLErrorDomain && problem.code == NSURLErrorCancelled { return }
        if problem.domain == WKError.errorDomain && problem.code == 102 { return }
        if view !== webView { popup = nil; return }
        let url = problem.userInfo[NSURLErrorFailingURLErrorKey] as? URL ?? view.url
        failedURL = url.flatMap { route.owns($0) ? $0 : nil } ?? route.home
    }

    func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
        if view === webView { failedURL = view.url ?? route.home }
        else { popup = nil }
    }
}

extension PortalSession: WKUIDelegate {
    func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard action.targetFrame == nil, let url = action.request.url else { return nil }
        guard route.owns(url) else { handlePopup(action); return nil }
        // A separate window keeps the source page, e.g. a half-completed DIY design.
        let next = WKWebView(frame: .zero, configuration: configuration)
        configure(next)
        popup = PortalWindow(view: next, kind: .page)
        return next
    }

    func webViewDidClose(_ view: WKWebView) {
        if popup?.view === view { popup = nil }
    }

    private func presenter(for view: WKWebView) -> UIViewController? {
        var host = view.window?.rootViewController
        while let presented = host?.presentedViewController { host = presented }
        return host
    }

    func webView(_ view: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        guard let host = presenter(for: view) else { completionHandler(); return }
        let alert = UIAlertController(title: frame.securityOrigin.host, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: text("好", "好", "OK"), style: .default) { _ in completionHandler() })
        host.present(alert, animated: true)
    }

    func webView(_ view: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        guard let host = presenter(for: view) else { completionHandler(false); return }
        let alert = UIAlertController(title: frame.securityOrigin.host, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: text("取消", "取消", "Cancel"), style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: text("确定", "確定", "OK"), style: .default) { _ in completionHandler(true) })
        host.present(alert, animated: true)
    }

    func webView(_ view: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        guard let host = presenter(for: view) else { completionHandler(nil); return }
        let alert = UIAlertController(title: frame.securityOrigin.host, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: text("取消", "取消", "Cancel"), style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: text("确定", "確定", "OK"), style: .default) { [weak alert] _ in
            completionHandler(alert?.textFields?.first?.text)
        })
        host.present(alert, animated: true)
    }

    func printPage(_ view: WKWebView) {
        let printer = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.jobName = view.title ?? role.title
        printer.printInfo = info
        printer.printFormatter = view.viewPrintFormatter()
        printer.present(from: CGRect(x: view.bounds.midX, y: view.bounds.maxY, width: 1, height: 1),
                        in: view, animated: true)
    }
}

extension PortalSession: WKDownloadDelegate {
    func webView(_ view: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        track(download)
    }

    func webView(_ view: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        track(download)
    }

    private func track(_ download: WKDownload) {
        downloads[ObjectIdentifier(download)] = download
        download.delegate = self
    }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let name = (suggestedFilename as NSString).lastPathComponent
        guard !["", ".", "..", "/"].contains(name) else { completionHandler(nil); return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let destination = folder.appendingPathComponent(name)
            files[ObjectIdentifier(download)] = destination
            completionHandler(destination)
        } catch {
            downloadError = true
            completionHandler(nil)
        }
    }

    func downloadDidFinish(_ download: WKDownload) {
        let key = ObjectIdentifier(download)
        downloads.removeValue(forKey: key)
        guard let file = files.removeValue(forKey: key) else { return }
        let source = popup?.view ?? webView
        guard let host = presenter(for: source) else {
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
            downloadError = true
            return
        }
        let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        share.popoverPresentationController?.sourceView = source
        share.popoverPresentationController?.sourceRect = CGRect(x: source.bounds.midX, y: source.bounds.maxY, width: 1, height: 1)
        share.completionWithItemsHandler = { _, _, _, _ in
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
        host.present(share, animated: true)
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let key = ObjectIdentifier(download)
        downloads.removeValue(forKey: key)
        if let file = files.removeValue(forKey: key) {
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
        downloadError = (error as NSError).code != NSURLErrorCancelled
    }
}
