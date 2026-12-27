// swiftc ../../localization/native/AppLanguage.swift Identity/Admin{Directory.generated,Access,Session}.swift Tests/AdminIdentityChecks.swift -o /tmp/admin-identity
import Foundation

@main
private struct AdminIdentityChecks {
    static func access(_ job: String, _ client: String = "platform-admin", grants: [String] = [],
                       garden: Bool = false, temple: String = "", role: AdminRole = .platform) throws -> AdminAccess {
        try AdminAccess(role: role, response: ["roles":[job], "clientId":client, "authzScope":"platform",
                                             "permissions":grants, "templeCode":temple], garden:garden)
    }

    @MainActor static func main() throws {
        let platform = try access("platform_super")
        let store = try access("shop_admin","shop-admin")
        let staff = try access("platform_service")
        let temple = try access("temple_admin","temple-admin",temple:"demo",role:.temple)
        for (workspace, groups, links) in [(platform,9,44),(staff,6,14),(store,5,11),(temple,7,16)] {
            let items = workspace.groups.flatMap(\.items)
            precondition(workspace.groups.count == groups && items.count == links)
            precondition(workspace.canOpen(workspace.homePath))
            for item in items {
                precondition(workspace.canOpen(item.path))
                precondition(item.pages.allSatisfy { workspace.canOpen($0.path) })
                precondition(item.shortcuts.allSatisfy { workspace.canOpen($0.path) })
            }
        }
        precondition(platform.canOpen("/settings/accounts/18"))
        precondition(platform.canOpen("/ai/tools?tool=search"))
        precondition(!staff.canOpen("/settings/accounts/18") && !staff.canOpen("/marketing/garden"))
        let granted = try access("platform_service",garden:true)
        precondition(granted.canOpen("/marketing/garden") && !granted.canOpen("/settings/backup"))
        precondition(store.homePath == "/commerce/dashboard" && !store.canOpen("/dashboard"))
        precondition(store.canOpen("/commerce/materials/edit") && store.canOpen("/commerce/products/edit/2"))
        precondition(!temple.canOpen("/settings/role") && temple.canOpen("/masters/edit/2"))
        let applicant = try access("temple_applicant","temple-admin",role:.temple)
        precondition(applicant.groups.isEmpty && applicant.canOpen("/onboarding") && !applicant.canOpen("/settings"))
        precondition((try? access("temple_admin","temple-admin",role:.temple)) == nil)
        precondition((try? access("shop_admin","shop-admin",role:.temple)) == nil)
        precondition((try? access("temple_admin","temple-admin")) == nil)
        precondition((try? access("master","master")) == nil)
        let empty = try access("local_custom")
        precondition(empty.groups.isEmpty && empty.homePath == "/access-denied")
        let reader = try access("local_custom",grants:["platform.products.read"])
        precondition(reader.canOpen("/commerce/products") && !reader.canOpen("/commerce/products/edit/23"))
        let editor = try access("local_custom",grants:["platform.products.read","platform.products.write"])
        precondition(editor.canOpen("/commerce/products/edit/23") && !editor.canOpen("/settings/account"))
        let origin = URL(string:"https://example.invalid:8443")!
        for role in AdminRole.allCases {
            let session = AdminSession(role:role,origin:origin)
            precondition(session.authorizedRequest("/auth/captcha").url?.path == "/api/v1/auth/captcha")
            precondition(session.authorizedRequest("/api/v1/auth/access").url?.path == "/api/v1/auth/access")
            precondition(session.authorizedRequest("/yunxiu/api").url?.path == "/yunxiu/api")
            precondition(session.authorizedRequest("//external.invalid").url?.host == origin.host)
            precondition(!session.signedIn && session.groups.isEmpty)
        }
        print("PASS: 4 workspaces, 85 links, nested pages, garden access, applicant and delegated scopes, API routing")
    }
}
