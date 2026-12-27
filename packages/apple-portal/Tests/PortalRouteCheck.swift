import Foundation

@main
struct PortalRouteCheck {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else { fatalError("Expected routes.json") }
        let file = URL(fileURLWithPath: CommandLine.arguments[1])
        let routes = try JSONDecoder().decode([String:[String]].self, from: Data(contentsOf: file))
        let base = "https://example.test:8443"
        var count = 0
        func check(_ condition: Bool, _ clue: String) {
            precondition(condition, clue)
            count += 1
        }
        for role in PortalRole.allCases {
            let site = PortalRoute(role: role, base: base)!
            check(site.owns(site.home), role.rawValue)
            check(routes[role.rawValue]?.isEmpty == false, role.rawValue)
            for (owner, patterns) in routes {
                for pattern in patterns {
                    let path = pattern.replacingOccurrences(of: #":[a-zA-Z]+\??"#, with: "1", options: .regularExpression)
                    let full = URL(string: base + path + "?q=abc%2Fxyz#detail")!
                    let deep = URL(string: role.scheme + "://open" + path + "?q=abc%2Fxyz#detail")!
                    let allowed = role.rawValue == owner
                    check(site.owns(full) == allowed, pattern)
                    check(site.destination(deep) == (allowed ? full : nil), pattern)
                }
            }
            for other in PortalRole.allCases where other != role {
                check(site.destination(URL(string: other.scheme + "://open" + role.root)!) == nil, other.rawValue)
            }
            for invalid in ["https://example.test", "http://example.test:8443", "https://example.test.example:8443",
                            "https://test@example.test:8443", "https://example.test:8442"] {
                check(!site.owns(URL(string: invalid + role.root)!), invalid)
            }
            for suffix in ["-wrong", "/%2E%2E/out", "/%5C..%5Cout", "/%252e%252e/out"] {
                check(!site.owns(URL(string: base + role.root + suffix)!), suffix)
            }
            check(!site.owns(URL(string: base + "/api/v1/")!), "API")
            check(site.owns(URL(string: base + "/shop/orders")!) == (role == .platform), "Legacy shop")
            check(PortalRoute(role: role, base: "http://127.0.0.1:18764") == nil, "Release loopback")
            check(PortalRoute(role: role, base: "https://example.test/path") == nil, "Base path")
            check(site.shareablePage(URL(string: base + role.root + "/chats/1")!) == nil, "private")
        }
        let site = PortalRoute(role: .customer, base: base)!
        check(site.shareablePage(URL(string: base + "/c/shop/1?filter=x#part")!)?.absoluteString == base + "/c/shop/1", "public")
        check(site.shareablePage(URL(string: base + "/c/shop/orders/1")!) == nil, "orders")
        print("Portal routing: \(count) checks across \(routes.values.reduce(0) { $0 + $1.count }) templates passed.")
    }
}
