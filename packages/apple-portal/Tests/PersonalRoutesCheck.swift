// Local, read-only WebKit audit. Compile alongside PersonalBridge.swift and PortalRoute.swift.
import AppKit
import WebKit

@MainActor private final class Tabs: NSObject, WKScriptMessageHandler {
    let navigation = PersonalNavigation()
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if let body = message.body as? [String: Any], body["type"] as? String == "personal" {
            navigation.receive(body)
        }
    }
}

@main @MainActor
struct PersonalRoutesCheck {
    private static let setup = #"""
    (() => {
      if (location.origin !== 'http://127.0.0.1:18764') return;
      const path = location.pathname;
      const master = /^\/m(\/|$)/.test(path);
      const role = master ? 'master' : 'customer';
      const guest = path.endsWith('/login') || path.startsWith('/yunxiu') || path === '/c/quiet';
      localStorage.clear();
      if (!guest) {
        const state = {role,displayName:'本地示例',userId:1,masterId:master?1:undefined,masterApplicant:path==='/m/onboarding',token:'fixture'};
        localStorage.setItem('h5-auth',JSON.stringify({state,version:0}));
        localStorage.setItem('h5_token','fixture');
      }
      const errors = [];
      window.addEventListener('error', e => errors.push(e.error?.name || 'Error'));
      window.addEventListener('unhandledrejection', e => errors.push(e.reason?.name || 'Rejected'));
      window.auditMount = () => {
        const root = document.querySelector('#root');
        const content = root?.innerText.trim() || '';
        const garden = root?.querySelector('iframe')?.contentDocument;
        return {
          path, landed:location.pathname, role:guest?'guest':role,
          mounted: !!(content.length || garden?.body?.childElementCount) && !content.includes('页面暂时无法显示') && !content.includes('页面加载中…'),
          alerts:Array.from(document.querySelectorAll('[role="alert"]')).filter(el=>el.getClientRects().length).length,
          boundary: content.includes('页面暂时无法显示'), errors:[...new Set(errors)],
          overflow: Math.max(0,document.documentElement.scrollWidth-innerWidth),
          garden: !!garden?.body?.childElementCount
        };
      };
    })();
    """#

    static func main() async throws {
        _ = NSApplication.shared
        let args = CommandLine.arguments
        guard args.count == 3 else { print("expected routes.json and results.json"); exit(2) }
        let input = try Data(contentsOf: URL(fileURLWithPath: args[1]))
        let routes = try JSONDecoder().decode([String:[String]].self, from: input)
        let templates = (routes["customer"] ?? []) + (routes["master"] ?? [])
        precondition(!templates.isEmpty)
        async let compact = audit(templates, width: 390)
        async let regular = audit(templates, width: 1024)
        let rows = try await compact + regular
        let output = try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
        try output.write(to: URL(fileURLWithPath: args[2]), options: .atomic)
        let failures = rows.filter { $0["passed"] as? Bool != true }
        print("Personal routes: \(templates.count) templates, \(rows.count) visits, \(failures.count) issues")
        if !failures.isEmpty { exit(1) }
    }

    static func audit(_ templates: [String], width: Int) async throws -> [[String:Any]] {
        let config = WKWebViewConfiguration()
        config.preferences.inactiveSchedulingPolicy = .none
        config.websiteDataStore = .nonPersistent()
        let probe = Tabs()
        config.userContentController.add(probe, name: "portal")
        config.userContentController.addUserScript(.init(source: setup, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.userContentController.addUserScript(.init(source: PersonalBridge.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        let page = WKWebView(frame: NSRect(x: 0, y: 0, width: width, height: 844), configuration: config)
        var rows = [[String:Any]]()
        for template in templates {
            var path = template
            let samples = [":id":"1",":reportId":"1",":templeId":"1",":noteId":"1",":method":"liuyao",
                           ":type":"blessing",":kind":template.contains("/review/") ? "shop" : "naming",
                           ":code":template.contains("/intentions/") ? "peace" : "bazi"]
            for (key,value) in samples { path = path.replacingOccurrences(of: key, with: value) }
            let role: PortalRole = path == "/m" || path.hasPrefix("/m/") ? .master : .customer
            let base = "http://127.0.0.1:18764"
            guard let route = PortalRoute(role: role, base: base, allowLocalTesting: true),
                  let url = URL(string: base+path), route.owns(url) else { fatalError("Invalid route \(template)") }
            probe.navigation.reset()
            page.load(URLRequest(url: url))
            var row: [String:Any] = ["path":path, "mounted":false, "errors":["Timeout"]]
            for _ in 0..<50 {
                try await Task.sleep(for: .milliseconds(50))
                if page.isLoading { continue }
                guard let sample = try? await page.evaluateJavaScript("window.auditMount?.()") as? [String:Any],
                      sample["path"] as? String == path else { continue }
                row = sample
                if sample["mounted"] as? Bool == true || sample["boundary"] as? Bool == true {
                    try await Task.sleep(for: .milliseconds(180))
                    if let final = try? await page.evaluateJavaScript("window.auditMount?.()") as? [String:Any] { row = final }
                    break
                }
            }
            row["template"] = template
            row["width"] = width
            let redirects = ["/c/coupons":"/c/profile", "/c/intentions/diy":"/c/diy", "/c/wallet":"/c/records",
                             "/c/quiet":"/yunxiu/", "/c/rewards":"/c/points", "/yunxiu":"/yunxiu/", "/yunxiu/reading":"/yunxiu/"]
            let expected = redirects[path] ?? path
            let roots = ["/c", "/c/ai", "/c/ai/charts", "/c/ai/reports", "/c/chats", "/c/profile", "/c/shop",
                         "/m", "/m/bookings", "/m/chats", "/m/profile"]
            let expectedTabs = width < 900 && roots.contains(expected) ? (role == .customer ? 5 : 4) : 0
            let tabs = probe.navigation.tabs?.items.count ?? 0
            row["tabs"] = tabs
            if expected != path { row["expectedRedirect"] = expected }
            row["passed"] = row["mounted"] as? Bool == true && row["landed"] as? String == expected &&
                row["overflow"] as? Int == 0 && row["alerts"] as? Int == 0 &&
                (row["errors"] as? [String])?.isEmpty == true && tabs == expectedTabs &&
                (expected != "/yunxiu/" || row["garden"] as? Bool == true)
            rows.append(row)
        }
        return rows
    }
}
