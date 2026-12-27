// Explicit opt-in smoke check against the HTTPS sites in the built app plists.
// Uses anonymous, in-memory stores. No captcha, account or transaction is submitted.
import AppKit
import WebKit

@MainActor
private final class Probe: NSObject, WKScriptMessageHandler {
    let tabs = PersonalNavigation()
    let management = ManagementNavigation()
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let payload = message.body as? [String: Any] else { return }
        switch payload["type"] as? String {
        case "personal": tabs.receive(payload)
        case "management": management.receive(payload)
        default: break
        }
    }
}

@main @MainActor
private struct GuestCheck {
    static func main() async throws {
        _ = NSApplication.shared
        var successful = 0
        for filename in CommandLine.arguments.dropFirst() {
            let data = try Data(contentsOf: URL(fileURLWithPath: filename))
            guard let info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  let role = (info["ASKXUAN_ROLE"] as? String).flatMap(PortalRole.init),
                  let base = info["ASKXUAN_WEB_BASE_URL"] as? String,
                  let route = PortalRoute(role: role, base: base) else { exit(2) }
            let config = WKWebViewConfiguration()
            config.preferences.inactiveSchedulingPolicy = .none
            config.websiteDataStore = .nonPersistent()
            config.applicationNameForUserAgent = "AskXuan/\(role.rawValue)"
            let probe = Probe()
            config.userContentController.add(probe, name: "portal")
            let bridge = role.isPersonal ? PersonalBridge.script : ManagementBridge.script
            config.userContentController.addUserScript(.init(source: bridge, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
            let page = WKWebView(frame: NSRect(x: 0,y: 0,width: 390,height: 844),configuration: config)
            page.load(URLRequest(url: route.home))
            var passed = false
            for _ in 0..<160 {
                try await Task.sleep(for: .milliseconds(150))
                guard !page.isLoading, let url = page.url, route.owns(url),
                      let visible = try? await page.evaluateJavaScript("""
                        document.documentElement.scrollWidth <= innerWidth+1 &&
                        document.body.innerText.trim().length > 12 &&
                        !document.body.innerText.includes('页面暂时无法显示')
                        """) as? Bool, visible else { continue }
                if role == .customer {
                    guard probe.tabs.tabs?.items.map(\.path) == ["/c","/c/chats","/c/ai","/c/shop","/c/profile"] else { continue }
                    passed = true
                } else {
                    guard url.path == role.root + "/login", probe.management.menu == nil, probe.tabs.tabs == nil else { continue }
                    passed = (try? await page.evaluateJavaScript("document.querySelectorAll('input').length >= 2") as? Bool) == true
                }
                if passed { break }
            }
            print(role.rawValue, passed ? "PASS" : "FAIL", "guest", role == .customer ? "5 tabs" : "sign-in")
            if passed { successful += 1 }
            page.stopLoading()
        }
        if successful != 4 { exit(1) }
    }
}
