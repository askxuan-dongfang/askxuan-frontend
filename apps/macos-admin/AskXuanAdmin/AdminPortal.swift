import Foundation

extension PortalRoute {
    var adminTitle: String { L10n.lookup(role == .platform ? "平台管理台" : "寺院管理台") }

    var storeID: UUID {
        // Preserve the existing platform data store when upgrading the former combined Mac app.
        switch role {
        case .platform: UUID(uuidString: "54A8361B-1547-43DA-A3AD-73D4117FDC21")!
        case .temple: UUID(uuidString: "8CC7387F-0D4C-48AA-9652-FCC9581A91CD")!
        default: preconditionFailure("The Mac workspace requires a management role")
        }
    }

    // Only the public catalog and DIY links opened by the current commerce workspace.
    func customerPreview(_ url: URL) -> URL? {
        guard role == .platform, sameOrigin(url) else { return nil }
        let parts = url.path.split(separator: "/")
        guard parts.count == 3, parts[0] == "c", parts[1] == "shop" || parts[1] == "diy",
              parts[2].allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        let page = origin.appending(path: "c/\(parts[1])/\(parts[2])")
        #if DEBUG
        if ["localhost", "127.0.0.1"].contains(origin.host) { return page }
        #endif
        return publicPreview(page)
    }

    // Never hand reset codes, filters or signed query parameters to a separate browser.
    func browserURL(_ url: URL) -> URL? {
        guard owns(url), var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        components.query = nil
        components.fragment = nil
        return components.url
    }
}
