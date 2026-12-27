// swiftc Personal/PortalNotifications.swift Tests/PersonalNotificationTests.swift -o /tmp/notification-check
// Local WebKit tests only. All requests stay in a nonpersistent test document.
import AppKit
import WebKit

@main @MainActor
private final class PersonalNotificationTests: NSObject, WKScriptMessageHandler {
    private var state: [String: Any] = [:]
    private var checks = 0
    private var epoch: Int { state["epoch"] as? Int ?? 0 }
    private var signedIn: Bool { state["signedIn"] as? Bool == true }
    private let page = WKWebView(frame: .init(x: 0, y: 0, width: 390, height: 780), configuration: {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.inactiveSchedulingPolicy = .none
        return config
    }())

    static func main() async {
        _ = NSApplication.shared
        do {
            for path in ["/c", "/m"] {
                let suite = PersonalNotificationTests()
                try await suite.run(path)
                print("Personal notification bridge \(path): \(suite.checks) checks passed")
            }
        } catch {
            print("Personal notification test failed: \(error)")
            exit(1)
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        // Only booleans, event name and generation may cross the WebKit boundary.
        precondition(Set(body.keys).isSubset(of: ["epoch","type","enabled","signedIn","detached","tools"]))
        precondition(body["type"] as? String == "notifications")
        state = body
    }

    private struct Failure: Error, CustomStringConvertible { let description: String }

    private func check(_ name: String, _ predicate: () async throws -> Bool) async throws {
        for _ in 0..<80 {
            if try await predicate() { checks += 1; return }
            try await Task.sleep(for: .milliseconds(40))
        }
        throw Failure(description: name)
    }

    private func js(_ body: String) async throws -> Bool {
        try await page.callAsyncJavaScript(body, arguments: ["id": epoch], in: nil, contentWorld: .page) as? Bool == true
    }

    private func run(_ path: String) async throws {
        let home = URL(string: "http://127.0.0.1:18764" + path)!
        let master = path == "/m"
        let role = master ? "master" : "customer"
        let controller = page.configuration.userContentController
        controller.add(self, name: "portal")
        defer { controller.removeScriptMessageHandler(forName: "portal") }
        controller.addUserScript(WKUserScript(source: PortalNotificationBridge.script,
                                              injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        let setup = """
          window.calls = [];
          window.fail = false;
          window.fixture = (userId, masterApplicant=false) => {
            localStorage.setItem('h5-auth', JSON.stringify({ state:{
              userId, masterId: 7, role:'\(role)', masterApplicant
            } }));
            localStorage.setItem('h5_token', 'sample');
            askXuanNotifications.sync();
          };
          window.details = { enable:true, deviceToken:'ab'.repeat(32), environment:'sandbox',
               bundleId:'\(master ? "com.askxuan.master" : "com.dongfang.customer")', appVersion:'0.0.1' };
          window.fetch = async request => {
            const data = await request.json();
            if (new URL(request.url).pathname !== '/api/v1/messages/device-token' ||
                request.mode !== 'same-origin' || !request.headers.has('Authorization') ||
                data.deviceToken !== details.deviceToken || data.userId !== '1' ||
                (request.method === 'POST' && (data.bundleId !== details.bundleId ||
                  data.clientType !== '\(role)' || data.platform !== 'ios' ||
                  data.environment !== 'sandbox' || data.appVersion !== details.appVersion))) {
              throw Error('Invalid device request');
            }
            calls.push(request.method);
            return {ok:true, json:async () => ({code:fail ? 1 : 0})};
          };
          """
        page.loadHTMLString("""
            <html><body><div class="notice-tools"><a>公告</a><span class="notice-tools-status">Web</span></div>
            <script>\(setup)</script></body></html>
            """, baseURL: home)
        try await check("guest") { epoch > 0 && !signedIn }
        try await check("guest cannot register") {
            try await js("return !await askXuanNotifications.update(id,details) && !calls.length")
        }
        if master {
            _ = try await js("fixture(1, true)")
            try await check("applicant") { !signedIn }
        }
        _ = try await js("fixture(1)")
        try await check("signed-in") { signedIn }
        try await check("message page control") {
            try await js("return !!document.querySelector('[data-ios-alerts]') && document.querySelector('.notice-tools-status').hidden")
        }
        try await check("registration") {
            try await js("return await askXuanNotifications.update(id,details) && calls.join() === 'POST'")
        }
        try await check("failed opt-out") {
            try await js("fail=true;return !await askXuanNotifications.update(id,{...details,enable:false}) && !!localStorage.getItem('askxuan-ios-notification-owner')")
        }
        try await check("opt-out retry") {
            try await js("fail=false;return await askXuanNotifications.update(id,{...details,enable:false}) && !localStorage.getItem('askxuan-ios-notification-owner')")
        }
        try await check("opt-in again") { try await js("return await askXuanNotifications.update(id,details)") }
        let previous = epoch
        _ = try await js("fixture(2)")
        try await check("other account") { epoch != previous && state["detached"] as? Bool == true }
        try await check("old registration removed") {
            try await js("return calls.join() === 'POST,DELETE,DELETE,POST,DELETE'")
        }
        try await check("stale account") {
            try await js("return !await askXuanNotifications.update(\(previous), details) && calls.length === 5")
        }
        _ = try await js("localStorage.clear(); askXuanNotifications.sync()")
        try await check("logout") { !signedIn }
        try await check("valid route") {
            PortalNotificationBridge.Delivery(["conversationId":"C1-2_A"]).destination(home: home)?.path == path + "/chats/C1-2_A"
        }
        try await check("announcement") {
            PortalNotificationBridge.Delivery(["kind":"announcement", "audience":role])
                .destination(home: home)?.path == path + "/announcements"
        }
        try await check("message") {
            let target = PortalNotificationBridge.Delivery(["kind":"message", "audience":role]).destination(home: home)
            return target?.path == path + (master ? "/chats" : "/messages") && target?.query == (master ? "tab=notice" : nil)
        }
        try await check("wrong audience") {
            PortalNotificationBridge.Delivery(["kind":"message", "audience":master ? "customer" : "master"])
                .destination(home: home) == nil
        }
        try await check("arbitrary URL") {
            PortalNotificationBridge.Delivery(["url":"https://example.invalid/unrelated"]).destination(home: home) == nil
        }
        for invalid in ["", "../m", "a/b", "a?key", "a%2fb", String(repeating: "a", count: 65)] {
            try await check("reject invalid chat link") { PortalNotificationBridge.Delivery(["conversationId":invalid]).destination(home: home) == nil }
        }
    }
}
