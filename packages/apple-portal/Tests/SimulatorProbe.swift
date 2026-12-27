#if PORTAL_CHECK && DEBUG && targetEnvironment(simulator)
import SwiftUI
import WebKit

/// In-process integration checks for hosts without the XCTest UI automation service.
/// Compiled out of normal builds. Always use the isolated, synthetic loopback fixture.
@MainActor
enum SimulatorProbe {
    struct Failure: Error {
        let step: String
        init(_ step: String) { self.step = step }
    }

    static func run(_ session: PortalSession) async {
        guard session.route.origin.absoluteString == "http://127.0.0.1:18766" else { return }
        let web = session.webView
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var checks = [String]()

        func waitFor(_ name: String, _ predicate: () -> Bool) async throws {
            for _ in 0..<120 {
                if predicate() { checks.append(name); return }
                try await Task.sleep(for: .milliseconds(80))
            }
            throw Failure(name)
        }

        func capture(_ name: String) async throws {
            try await Task.sleep(for: .milliseconds(700))
            guard let window = web.window else { throw Failure("window") }
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try image.pngData()?.write(to: folder.appendingPathComponent(name + ".png"))
        }

        func tabBar(_ root: UIView?) -> UITabBar? {
            guard let root else { return nil }
            if let bar = root as? UITabBar, bar.accessibilityIdentifier == "personal.tabs" { return bar }
            for child in root.subviews {
                if let bar = tabBar(child) { return bar }
            }
            return nil
        }

        do {
            try await waitFor("first document") { session.ready && web.window != nil && web.bounds.width > 0 }
            if session.role.isPersonal {
                let paths = session.role == .customer ? ["/c","/c/chats","/c/ai","/c/shop","/c/profile"] :
                                                        ["/m","/m/bookings","/m/chats","/m/profile"]
                if web.bounds.width < 900 {
                    try await waitFor("native tab count") { tabBar(web.window)?.items?.count == paths.count }
                    try await capture("home")
                    for index in Array(1..<paths.count) + [0] {
                        guard let bar = tabBar(web.window), let item = bar.items?[index] else { throw Failure("tab disappeared") }
                        bar.delegate?.tabBar?(bar, didSelect: item)
                        try await waitFor(paths[index]) {
                            web.url?.path == paths[index] && session.personal.tabs?.selected == index &&
                                tabBar(web.window)?.selectedItem?.tag == index
                        }
                    }
                } else {
                    try await waitFor("desktop navigation") { session.personal.tabs == nil && web.url != nil }
                    try await capture("home")
                }
                if session.role == .customer {
                    session.run("document.querySelector('a.online-prayer-link')?.click()")
                    try await waitFor("prayer window") { session.popup?.view.url?.path.hasPrefix("/yunxiu") == true }
                    session.popup = nil
                    try await Task.sleep(for: .milliseconds(650))
                }
            } else {
                let platform = session.role == .platform
                try await waitFor("authorized menu") { session.management.menu?.groups.count == (platform ? 9 : 7) }
                try await capture("home")
                let previous = web.url?.path
                let query = platform ? "发货" : "排班"
                session.run(ManagementBridge.search(query))
                try await waitFor("search") {
                    session.management.menu?.query == query && session.management.menu?.matches.isEmpty == false
                }
                guard let match = session.management.menu?.matches.first else { throw Failure("search result") }
                session.run(ManagementBridge.choose(match.id))
                session.run(ManagementBridge.finish)
                let path = platform ? "/admin/commerce/orders" : "/temple/schedules"
                try await waitFor("open " + path) { web.url?.path == path && session.canGoBack }
                try await capture("detail")
                session.back()
                try await waitFor("back") { web.url?.path == previous && session.canGoForward }
                session.forward()
                try await waitFor("forward") { web.url?.path == path }
            }
            session.presentTools()
            try await waitFor("tools sheet") { web.window?.rootViewController?.presentedViewController != nil }
            try await capture("tools")
            session.showingTools = false
            try await waitFor("dismiss sheet") { web.window?.rootViewController?.presentedViewController == nil }
            session.pageZoom = 1.1
            try await waitFor("page zoom") { abs(web.pageZoom - 1.1) < 0.001 }
            session.pageZoom = 1
            try await waitFor("native find") { web.findInteraction != nil }
            checks.append("PASS")
        } catch {
            checks.append("FAIL " + ((error as? Failure)?.step ?? "fixture"))
            try? await capture("failure")
        }
        try? checks.joined(separator: "\n").write(to: folder.appendingPathComponent("checks.txt"), atomically: true, encoding: .utf8)
    }
}
#endif
