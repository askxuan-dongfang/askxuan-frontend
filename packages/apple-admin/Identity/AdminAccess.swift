import Foundation

enum AdminRole: String, CaseIterable {
    case platform, temple
}

struct AdminMenuGroup: Identifiable, Hashable {
    var id: String
    var title: String
    var items: [AdminMenuItem]
}

struct AdminMenuItem: Identifiable, Hashable {
    var id: String { path }
    var title: String
    var path: String
    var aliases: [String] = []
    var pages: [AdminMenuItem] = []
    var shortcuts: [AdminMenuItem] = []
}

/// Only a fresh server response from /auth/access may create a workspace.
struct AdminAccess {
    let role: AdminRole
    let job: String
    let grants: Set<String>
    let organization: String
    let templeCode: String
    let paths: Set<String>
    let homePath: String

    init(role: AdminRole, response: [String: Any], garden: Bool) throws {
        let denied = AdminIssue("该账号没有本管理台权限，请使用对应角色账号登录")
        guard let roles = response["roles"] as? [String], roles.count == 1, let job = roles.first,
              !job.isEmpty, let client = response["clientId"] as? String else { throw denied }
        let scope = response["authzScope"] as? String
        let grants = Set(response["permissions"] as? [String] ?? [])
        let code = response["templeCode"] as? String ?? ""
        self.role = role
        self.job = job
        self.grants = grants
        self.templeCode = code
        self.organization = response["templeName"] as? String ?? code
        var permitted: Set<String>
        switch (role, job, client) {
        case (.temple, "temple_applicant", "temple-admin"):
            permitted = ["/onboarding"]
            homePath = "/onboarding"
        case (.temple, "temple_admin", "temple-admin"), (.temple, "platform_super", "platform-admin"):
            guard !code.isEmpty else { throw AdminIssue("账号未绑定寺院，请联系平台管理员") }
            permitted = AdminDirectory.templePaths
            if job == "platform_super" { permitted.subtract(["/growth", "/onboarding"]) }
            homePath = "/dashboard"
        case (.platform, "platform_super", "platform-admin"):
            permitted = AdminDirectory.platform_super
            permitted.insert("/ai/connections")
            homePath = "/dashboard"
        case (.platform, "shop_admin", "shop-admin"):
            permitted = AdminDirectory.shop_admin
            homePath = "/commerce/dashboard"
        case (.platform, "platform_service", "platform-admin"):
            permitted = AdminDirectory.platform_service
            if garden && scope == "platform" { permitted.insert("/marketing/garden") }
            homePath = "/dashboard"
        case (.platform, _, "platform-admin"):
            let fixed = ["platform_super", "shop_admin", "master", "customer", "master_applicant", "temple_admin",
                         "temple_applicant", "temple_reception", "temple_operations", "temple_finance"]
            guard scope == "platform", !fixed.contains(job) else { throw denied }
            permitted = Set(AdminDirectory.delegated.compactMap { path, required in
                grants.isSuperset(of: required) ? path : nil
            })
            if garden && grants.contains("platform.marketing.read") { permitted.insert("/marketing/garden") }
            homePath = AdminDirectory.landing.first { grants.contains($0.0) }?.1 ?? "/access-denied"
        default:
            throw denied
        }
        self.paths = permitted
    }

    func canOpen(_ raw: String) -> Bool {
        let path = String(raw.prefix { $0 != "?" && $0 != "#" })
        guard path.hasPrefix("/"), !path.contains("//"), !path.contains("\\") else { return false }
        if path == "/" { return true }
        if paths.contains(path) { return true }
        let parts = path.split(separator: "/")
        guard let last = parts.last, last != ".", last != ".." else { return false }
        let root = "/" + parts.dropLast().joined(separator: "/")
        return paths.contains(path + "/:id?") || paths.contains(root + "/:id") || paths.contains(root + "/:id?")
    }

    func can(_ permission: String) -> Bool {
        if role == .temple { return job != "temple_applicant" && permission.hasPrefix("temple.") }
        switch job {
        case "platform_super":
            return permission.hasPrefix("platform.") || permission.hasPrefix("super.")
        case "shop_admin":
            return ["products", "orders", "diy", "points", "logistics"].contains {
                permission == "platform.\($0).read" || permission == "platform.\($0).write"
            }
        case "platform_service":
            return ["platform.moderation.write", "platform.marketing.write"].contains(permission) ||
                AdminDirectory.delegated.contains { paths.contains($0.key) && $0.value.contains(permission) }
        default:
            return grants.contains(permission)
        }
    }

    var groups: [AdminMenuGroup] {
        let source: [AdminMenuGroup]
        switch role {
        case .temple: source = AdminDirectory.temple
        case .platform:
            switch job {
            case "platform_super": source = AdminDirectory.platform
            case "shop_admin": source = AdminDirectory.shop
            default: source = AdminDirectory.staff
            }
        }
        return source.compactMap { group in
            let visible = group.items.compactMap { item -> AdminMenuItem? in
                guard canOpen(item.path) else { return nil }
                var item = item
                item.pages.removeAll { !canOpen($0.path) }
                item.shortcuts.removeAll { !canOpen($0.path) }
                return item
            }
            return visible.isEmpty ? nil : AdminMenuGroup(id: group.id, title: group.title, items: visible)
        }
    }
}
