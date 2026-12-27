// Run against Tests/fixture-server.mjs with both administration bundles built.
// swiftc Management/ManagementBridge.swift Tests/ManagementBridgeCheck.swift -o /tmp/management-check
import AppKit
import WebKit

private struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

@MainActor
private final class Probe: NSObject, WKScriptMessageHandler {
    let state = ManagementNavigation()

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if let payload = message.body as? [String: Any], payload["type"] as? String == "management" {
            state.receive(payload)
        }
    }
}

@main @MainActor
private struct ManagementBridgeCheck {
    static func main() async {
        _ = NSApplication.shared
        do {
            for width in [390, 1024, 1366] {
                try await verify("platform_super", width: width, groupCount: 9, entries: 44,
                                 term: "发货", destination: "/admin/commerce/orders")
                try await verify("temple_admin", width: width, groupCount: 7, entries: 16,
                                 term: "排班", destination: "/temple/schedules")
            }
            try await verify("catalog_operator", width: 390, groupCount: 1, entries: 2,
                             term: "商品分类", destination: "/admin/commerce/categories")
            try await verify("empty_operator", width: 390, groupCount: 0, entries: 0,
                             term: "", destination: "/admin/access-denied")
            try await verify("shop_admin", width: 390, groupCount: 5, entries: 11,
                             term: "商品管理", destination: "/admin/commerce/products")
            try await verify("platform_service", width: 390, groupCount: 6, entries: 14, term: "法师列表", destination: "/admin/master/list")
        } catch {
            print("FAIL", error)
            exit(1)
        }
    }

    static func verify(_ role: String, width: Int, groupCount: Int, entries: Int,
                       term: String, destination: String) async throws {
        let temple = role == "temple_admin"
        let section = temple ? "temple" : "admin"
        let key = temple ? "temple" : "platform"
        let client = role == "shop_admin" ? "shop" : key
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.inactiveSchedulingPolicy = .none
        let probe = Probe()
        config.userContentController.add(probe, name: "portal")
        // Same local-only UI fixtures as e2e/tests/unified-admin.spec.ts.
        let seed = """
        if (location.origin === 'http://127.0.0.1:18764') {
          const data = {userId: 9901, roles: ['\(role)'], clientId: '\(client)-admin', exp: 4000000000}
          localStorage.setItem('df_\(key)_admin_token', 'e30.' + btoa(JSON.stringify(data)) + '.fixture')
          localStorage.setItem('askxuan-language', 'zh-Hans')
        }
        """
        config.userContentController.addUserScript(.init(source: seed, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.userContentController.addUserScript(.init(source: ManagementBridge.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        let page = WKWebView(frame: NSRect(x: 0, y: 0, width: width, height: 830), configuration: config)
        let state = probe.state
        func run(_ script: String) async throws {
            _ = try await page.evaluateJavaScript(script + "; true")
        }
        func waitFor(_ message: String, until ready: () -> Bool) async throws {
            for _ in 0..<150 {
                if ready() { return }
                try await Task.sleep(for: .milliseconds(40))
            }
            let labels = state.menu?.groups.map(\.title) ?? []
            throw Failure("\(role) \(width) \(page.url?.path ?? "") \(labels) • \(message)")
        }
        let entry = role.hasSuffix("_operator") ? "settings/backup" : ""
        let url = URL(string: "http://127.0.0.1:18764/\(section)/\(entry)")!
        page.load(URLRequest(url: url))
        if role == "empty_operator" {
            try await waitFor("missing access-denied page") { !page.isLoading && page.url?.path == destination }
            guard state.menu?.groups.isEmpty != false else { throw Failure("empty role has navigation") }
            print("PASS", role, width, "no menu", destination)
            return
        }
        try await waitFor("missing menu") { state.menu?.groups.isEmpty == false }
        guard let menu = state.menu, menu.groups.count == groupCount else {
            throw Failure("\(role) \(width) group count mismatch")
        }
        var count = 0
        for group in menu.groups {
            if group.direct {
                if width == 390 {
                    try await run(ManagementBridge.choose(group.id))
                    try await waitFor("direct link " + group.title) {
                        state.menu?.groups.contains { $0.title == group.title && $0.current } == true
                    }
                }
                count += 1
                continue
            }
            func children() -> [ManagementNavigation.Menu.Entry] {
                state.menu?.groups.first { $0.id == group.id }?.items ?? []
            }
            if children().isEmpty { try await run(ManagementBridge.choose(group.id)) }
            try await waitFor("no entries for \(group.title)") { !children().isEmpty }
            let entries = children()
            count += entries.count
            if width == 390 {
                for target in entries {
                    guard let item = children().first(where: { $0.title == target.title }) else {
                        throw Failure("lost entry " + target.title)
                    }
                    try await run(ManagementBridge.choose(item.id))
                    try await waitFor("navigation to " + item.title) {
                        children().contains { $0.title == item.title && $0.current }
                    }
                }
            }
        }
        if count != entries { throw Failure("\(role) \(width) \(count) entries instead of \(entries)") }
        let missing = role == "catalog_operator" ? "订单" : role == "shop_admin" || role == "platform_service" ? "数据备份" : "空条件\\\"'"
        try await run(ManagementBridge.search(missing))
        try await waitFor("unexpected result for \(missing)") { state.menu?.query == missing && state.menu?.matches.isEmpty == true }
        try await run(ManagementBridge.search(term))
        try await waitFor("search \(term)") { state.menu?.query == term && state.menu?.matches.isEmpty == false }
        guard let first = state.menu?.matches.first else { throw Failure("missing first search result") }
        try await run(ManagementBridge.choose(first.id))
        try await run(ManagementBridge.finish)
        try await waitFor("expected \(destination)") { page.url?.path == destination && state.menu?.query == "" }
        if width == 1024 {
            let restored = try await page.evaluateJavaScript("!!document.querySelector('.menu-navigation.is-rail')")
            guard restored as? Bool == true else { throw Failure("tablet rail not restored") }
        }
        try await run("document.body.classList.add('el-message-box-parent--hidden')")
        try await waitFor("native navigation still available over a modal") { state.menu == nil }
        try await run("document.body.classList.remove('el-message-box-parent--hidden')")
        try await waitFor("menu missing after dismissing a modal") { state.menu != nil }
        if width == 390 {
            state.reset()
            try await run("window.dispatchEvent(new PageTransitionEvent('pageshow',{persisted:true}))")
            try await waitFor("menu missing on history restore") { state.menu != nil }
        }
        try await run("document.querySelector('#app').replaceChildren()")
        try await waitFor("stale entries after leaving the dashboard") { state.menu == nil }
        print("PASS", role, width, menu.groups.count, "groups", count, "links", destination)
    }
}
