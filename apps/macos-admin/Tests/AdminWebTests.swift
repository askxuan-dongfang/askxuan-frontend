import Testing
import SwiftUI
import WebKit
#if TEMPLE_ADMIN
@testable import AskXuanTemple
#else
@testable import AskXuanAdmin
#endif

private let fixture = "http://127.0.0.1:18764"
private let isLocalFixture = ProcessInfo.processInfo.environment["ASKXUAN_MAC_TEST_ORIGIN"] == fixture

@MainActor
@Suite(.serialized)
struct AdminWebTests {
    @Test func zoomUsesReadableLimits() {
        let session = AdminSession(store: .nonPersistent())
        session.zoom(by: 2)
        #expect(session.webView.pageZoom == 2)
        session.zoom(by: -2)
        #expect(session.webView.pageZoom == 0.5)
    }

    @Test(.enabled(if: isLocalFixture))
    func liveLocalLoginPageAndPreferences() async throws {
        let session = AdminSession(store: .nonPersistent())
        try #require(session.route.origin.absoluteString == fixture)
        let language = L10n.store.preference
        defer { L10n.store.preference = language }
        session.webView.frame = CGRect(x: 0, y: 0, width: 1360, height: 880)
        session.home()
        try await waitFor(session, script: "Boolean(document.querySelector('.work-console input[autocomplete=username]'))")
        let path = try #require(session.webView.url?.path)
        #expect(path == session.route.role.root + "/login")
        #expect(session.navigation.menu == nil)
        let role = try await session.webView.evaluateJavaScript("document.querySelector('.work-title p').innerText") as? String
        #expect(role == (session.route.role == .platform ? "统一运营管理台 · 平台与商城" : "寺院管理台"))
        session.updateLanguage(.traditional)
        try await waitFor(session, script: "document.documentElement.lang === 'zh-Hant'")
        _ = try await session.webView.evaluateJavaScript("""
            const select = document.querySelector('.ax-preferences select');
            select.value = 'dark';
            select.dispatchEvent(new Event('change'));
            """)
        try await waitFor(session, script: "document.documentElement.dataset.theme === 'dark'")
        #expect(session.appearance == .dark)
        let target = session.route.role == .platform ? "marketing/garden" : "masters/accounts"
        session.load(session.route.origin.appending(path: session.route.role.root + "/" + target))
        try await waitFor(session, script: "new URLSearchParams(location.search).get('redirect') === '/\(target)'")
        #expect(session.webView.url?.path == path)
    }

    @Test(.enabled(if: isLocalFixture))
    func localWorkspaceNavigation() async throws {
        if PortalRoute.configured.role == .temple {
            try await visitMenus(role: "temple_admin", entries: 16)
        } else {
            try await visitMenus(role: "platform_super", entries: 44)
            try await visitMenus(role: "shop_admin", entries: 11)
            try await visitMenus(role: "platform_service", entries: 14)
        }
    }

    private func visitMenus(role: String, entries: Int) async throws {
        let session = AdminSession(store: .nonPersistent())
        try #require(session.route.origin.absoluteString == fixture)
        let page = session.webView
        page.frame = CGRect(x: 0, y: 0, width: 1360, height: 880)
        let key = session.route.role.rawValue
        let client = role == "shop_admin" ? "shop" : key
        // Same isolated UI fixture as e2e/tests/unified-admin.spec.ts. Never used by the app.
        let seed = """
            if (location.origin === '\(fixture)') {
              const data = {userId: 9901, roles: ['\(role)'], clientId: '\(client)-admin', exp: 4000000000}
              localStorage.setItem('df_\(key)_admin_token', 'e30.' + btoa(JSON.stringify(data)) + '.fixture')
              localStorage.setItem('askxuan-language', 'zh-Hans')
            }
            """
        page.configuration.userContentController.addUserScript(.init(source: seed, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        session.home()
        try await waitFor(session, script: "Boolean(document.querySelector('#admin-navigation .menu-navigation'))")
        let menu = try #require(session.navigation.menu)
        let ids = menu.groups.flatMap { $0.direct ? [$0.id] : $0.items.map(\.id) }
        try #require(ids.count == entries)
        session.searchMenu()
        try await waitFor(session, script: "document.activeElement.matches('.menu-search input')")
        _ = try await page.evaluateJavaScript("document.activeElement.blur()")
        let allLinks = "[...document.querySelectorAll('#admin-navigation .menu-body a[href]')]"
        let paths = try await page.evaluateJavaScript(allLinks + ".map(a => a.pathname)") as? [String]
        let links = try #require(paths)
        try #require(Set(links).count == entries)
        if role == "shop_admin" || role == "platform_service" { #expect(!links.contains("/admin/settings/backup")) }
        for (id, path) in zip(ids, links) {
            session.choose(id)
            try await waitFor(session, script: "location.pathname === '\(path)' && Boolean(document.querySelector('.ax-admin-main')?.childElementCount)")
        }
        #expect(session.canGoBack)
        session.back()
        try await waitFor(session, script: "location.pathname === '\(links[links.count - 2])'")
        #expect(session.canGoForward)
        session.forward()
        try await waitFor(session, script: "location.pathname === '\(links[links.count - 1])'")
        print("Local WebKit \(role) verified \(links.count) menu routes and traversal")
    }

    private func waitFor(_ session: AdminSession, script: String) async throws {
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            if let failure = session.failure {
                throw WebFailure(message: "本地管理台无法打开 \(failure)")
            }
            guard !session.webView.isLoading, session.webView.url != nil else { continue }
            if try await session.webView.evaluateJavaScript(script) as? Bool == true { return }
        }
        let path = session.webView.url?.path ?? ""
        throw WebFailure(message: "页面等待超时 \(path) \(script)")
    }
}

private struct WebFailure: Error { let message: String }
