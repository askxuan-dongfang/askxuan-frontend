import Foundation

enum PortalRole: String, CaseIterable {
    case customer, master, platform, temple

    var title: String {
        switch self {
        case .customer: "问玄东方"
        case .master: "问玄大师"
        case .platform: "问玄管理台"
        case .temple: "问玄寺院"
        }
    }

    var root: String {
        switch self {
        case .customer: "/c"
        case .master: "/m"
        case .platform: "/admin"
        case .temple: "/temple"
        }
    }

    var scheme: String { "askxuan-" + (self == .platform ? "admin" : rawValue) }
    var isPersonal: Bool { self == .customer || self == .master }

    func contains(_ path: String) -> Bool {
        func includes(_ prefix: String) -> Bool { path == prefix || path.hasPrefix(prefix + "/") }
        return includes(root) || (self == .customer && includes("/yunxiu"))
            || (self == .platform && includes("/shop"))
    }
}

struct PortalRoute {
    let role: PortalRole
    let origin: URL
    var home: URL { origin.appendingPathComponent(role.root, isDirectory: true) }

    init?(role: PortalRole, base: String, allowLocalTesting: Bool = false) {
        guard let url = URL(string: base), let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              url.path.isEmpty || url.path == "/" else { return nil }
        let local = ["localhost", "127.0.0.1"].contains(host)
        guard (url.scheme == "https" && !local) ||
                (allowLocalTesting && local && ["http", "https"].contains(url.scheme)) else { return nil }
        self.role = role
        origin = url
    }

    static var configured: Self {
        let info = Bundle.main.infoDictionary
        guard let name = info?["ASKXUAN_ROLE"] as? String, let role = PortalRole(rawValue: name) else {
            preconditionFailure("Missing application role")
        }
        #if DEBUG
        #if os(macOS)
        let testKey = "ASKXUAN_MAC_TEST_ORIGIN"
        #else
        let testKey = "ASKXUAN_IOS_TEST_ORIGIN"
        #endif
        if let base = ProcessInfo.processInfo.environment[testKey],
           let test = Self(role: role, base: base, allowLocalTesting: true),
           ["localhost", "127.0.0.1"].contains(test.origin.host) { return test }
        #endif
        guard let base = info?["ASKXUAN_WEB_BASE_URL"] as? String,
              let configured = Self(role: role, base: base) else {
            preconditionFailure("Missing HTTPS origin")
        }
        return configured
    }

    func sameOrigin(_ url: URL) -> Bool {
        let port = origin.scheme == "https" ? 443 : 80
        return origin.scheme == url.scheme && origin.host?.lowercased() == url.host?.lowercased()
            && (origin.port ?? port) == (url.port ?? port) && url.user == nil && url.password == nil
    }

    func owns(_ url: URL) -> Bool {
        let path = url.path(percentEncoded: false)
        return sameOrigin(url) && role.contains(path) && !path.contains("\\") && !path.contains("%")
            && !path.split(separator: "/").contains(where: { $0 == ".." || $0 == "." })
    }

    /// A deep link selects a path inside this app. It never supplies the web host.
    func destination(_ link: URL) -> URL? {
        if owns(link) { return link }
        guard link.scheme == role.scheme, link.host == "open", link.port == nil,
              link.user == nil, link.password == nil,
              let source = URLComponents(url: link, resolvingAgainstBaseURL: false),
              var parts = URLComponents(url: origin, resolvingAgainstBaseURL: false) else { return nil }
        parts.percentEncodedPath = source.percentEncodedPath.isEmpty ? role.root + "/" : source.percentEncodedPath
        parts.percentEncodedQuery = source.percentEncodedQuery
        parts.percentEncodedFragment = source.percentEncodedFragment
        guard let url = parts.url, owns(url) else { return nil }
        return url
    }

    // Management links to public previews use the public domain, with no administrative session.
    func publicPreview(_ url: URL) -> URL? {
        guard !role.isPersonal, sameOrigin(url) else { return nil }
        let path = url.path
        let key: String
        if PortalRole.customer.contains(path) { key = "ASKXUAN_CUSTOMER_BASE_URL" }
        else if PortalRole.master.contains(path) { key = "ASKXUAN_MASTER_BASE_URL" }
        else { return nil }
        guard let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              let publicSite = URL(string: raw), publicSite.scheme == "https",
              var target = URLComponents(url: publicSite, resolvingAgainstBaseURL: false) else { return nil }
        target.path = path
        target.queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.filter {
            ["id", "design", "productId", "designId", "tab", "view"].contains($0.name)
        }
        return target.url
    }

    func shareablePage(_ page: URL) -> URL? {
        guard role == .customer, owns(page), let path = page.path.removingPercentEncoding,
              ["/c", "/c/masters", "/c/temples", "/c/services", "/c/shop", "/c/community", "/c/diy",
               "/c/ai", "/yunxiu"].contains(path) ||
              path.range(of: #"^/c/(masters|temples|shop|community|diy|activities|live)/[0-9]+/?$"#,
                         options: .regularExpression) != nil else { return nil }
        return origin.appendingPathComponent(path)
    }
}
