// Compile together with Personal/PersonalBridge.swift. Run fixture-server.mjs
// with the local H5 production build. No device, remote account or token needed.
import AppKit
import WebKit

@main @MainActor
private final class PersonalBridgeTests: NSObject, WKScriptMessageHandler {
    private let state = PersonalNavigation()
    private var checks = 0
    private let origin = URL(string: "http://127.0.0.1:18764")!
    private lazy var view: WKWebView = {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.inactiveSchedulingPolicy = .none
        config.userContentController.add(self, name: "portal")
        config.userContentController.addUserScript(WKUserScript(
            source: PersonalBridge.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true
        ))
        return WKWebView(frame: NSRect(x: 0, y: 0, width: 390, height: 780), configuration: config)
    }()

    static func main() async {
        _ = NSApplication.shared
        let suite = PersonalBridgeTests()
        do {
            try await suite.run()
            print("Personal H5 bridge: \(suite.checks) checks passed")
        } catch {
            print("Personal H5 bridge failed: \(error)")
            exit(1)
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], body["type"] as? String == "personal" else { return }
        state.receive(body)
    }

    private var revision: Int { state.tabs?.revision ?? -1 }
    private var items: [PersonalNavigation.Tabs.Item] { state.tabs?.items ?? [] }

    private func check(_ name: String, _ predicate: () async throws -> Bool) async throws {
        for _ in 0..<125 {
            if try await predicate() { checks += 1; return }
            try await Task.sleep(for: .milliseconds(40))
        }
        let info = try await view.evaluateJavaScript("""
            JSON.stringify({lang:document.documentElement.lang,
              screen:document.querySelector('.h5-screen')?.dataset,
              hasTabs:!!document.querySelector('.h5-bottom-nav'),
              modal:!!document.querySelector('dialog[open], [aria-modal=true]'),
              message:document.querySelector('[role=alert]')?.innerText.slice(0,80)
            })
            """) as? String
        print(info ?? "No page")
        throw Failure(description: "\(name) at \(view.url?.path ?? "no page"), items \(items.map(\.path))")
    }

    private struct Failure: Error, CustomStringConvertible { let description: String }

    private func open(_ path: String) async throws {
        state.reset()
        view.load(URLRequest(url: origin.appendingPathComponent(path)))
        try await check("load \(path)") { !view.isLoading && view.url?.host == "127.0.0.1" }
    }

    private func js(_ code: String) async throws {
        _ = try await view.evaluateJavaScript("(() => { \(code) })()")
    }

    private func assertJS(_ predicate: String) async throws {
        try await check(predicate) { try await view.evaluateJavaScript(predicate) as? Bool == true }
    }

    private func exerciseTabs(_ paths: [String]) async throws {
        try await check("role links") { items.map(\.path) == paths }
        try await assertJS("getComputedStyle(document.querySelector('.h5-bottom-nav')).visibility === 'visible'")
        try await js("askXuanPersonalTabs.mounted(\(revision), 72)")
        try await assertJS("document.querySelector('.h5-bottom-nav').style.visibility === 'hidden' && document.querySelector('.h5-bottom-nav').offsetHeight >= 72")
        try await js("window.before = history.length")
        for index in (1..<paths.count) + [0] {
            try await js("askXuanPersonalTabs.select(\(revision),\(index))")
            try await check("switch \(paths[index])") {
                view.url?.path == paths[index] && state.tabs?.selected == index
            }
            try await assertJS("history.length === window.before")
        }
    }

    private func run() async throws {
        try await open("/c")
        try await exerciseTabs(["/c", "/c/chats", "/c/ai", "/c/shop", "/c/profile"])
        try await js("""
        const label = document.querySelector('a[href="/c/chats"].h5-nav-item .h5-nav-content > span:last-child');
        label.insertAdjacentHTML('beforebegin', '<span>99+</span>');
        """)
        try await check("badge") { items.contains { $0.badge == "99+" } }
        try await js("document.querySelector('a.h5-nav-item').setAttribute('aria-disabled','true')")
        try await check("disabled link fallback") { items.isEmpty }
        try await assertJS("getComputedStyle(document.querySelector('.h5-bottom-nav')).visibility === 'visible'")
        try await js("document.querySelector('a.h5-nav-item').removeAttribute('aria-disabled')")
        try await check("link restored") { items.count == 5 }
        try await js("document.querySelector('a.h5-nav-item').href = '/m'")
        try await check("wrong role fallback") { items.isEmpty }
        try await js("document.querySelector('a.h5-nav-item').href = '/c'")
        try await check("role restored") { items.count == 5 }
        try await js("document.body.appendChild(document.createElement('dialog')).showModal()")
        try await check("modal") { items.isEmpty }
        try await js("document.querySelector('dialog[open]').close()")
        try await check("modal dismissed") { items.count == 5 }
        view.setFrameSize(NSSize(width: 1024, height: 780))
        try await check("wide navigation") { items.isEmpty }
        view.setFrameSize(NSSize(width: 390, height: 780))
        try await check("compact navigation") { items.count == 5 }
        try await js(#"document.querySelector('.h5-shell-header a[href="/c/search"]').click()"#)
        try await check("search hides tabs") { view.url?.path == "/c/search" && items.isEmpty }
        try await js("history.back()")
        try await check("back restores home") {
            view.url?.path == "/c" && items.count == 5 && state.tabs?.selected == 0
        }
        try await js("localStorage.setItem('askxuan-language-customer','en'); localStorage.setItem('askxuan-theme','dark')")
        try await open("/c/ai/reports")
        try await check("localized AI reports") {
            state.tabs?.selected == 2 && state.tabs?.language == "en" && state.tabs?.dark == true && items.first?.title == "Home"
        }
        try await open("/c/ai/charts")
        try await check("AI charts") { state.tabs?.selected == 2 }
        try await open("/c/search")
        try await assertJS("document.querySelector('[data-tab-page=false]') != null")
        try await check("detail") { items.isEmpty }
        try await open("/m")
        try await check("guest master login") { view.url?.path == "/m/login" && items.isEmpty }
        try await js("""
        localStorage.setItem('askxuan-language-master', 'zh-Hant');
        localStorage.setItem('h5-auth', JSON.stringify({
          state: {role: 'master', displayName: '本地示例', masterId: 1, userId: 1}, version: 0
        }));
        """)
        try await open("/m")
        try await exerciseTabs(["/m", "/m/bookings", "/m/chats", "/m/profile"])
        try await check("traditional Chinese") { state.tabs?.language == "zh-Hant" && items.first?.title == "工作臺" }
    }
}
