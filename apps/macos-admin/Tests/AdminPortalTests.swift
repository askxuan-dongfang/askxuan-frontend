import Testing
import Foundation
#if TEMPLE_ADMIN
@testable import AskXuanTemple
#else
@testable import AskXuanAdmin
#endif

struct AdminPortalTests {
    let platform = PortalRoute(role: .platform, base: "https://admin.example.test:8443")!
    let temple = PortalRoute(role: .temple, base: "https://admin.example.test:8443")!
    private var origin: URL { platform.origin }

    @Test func appIdentityAndProductionConfiguration() throws {
        let bundle = Bundle.main
        let value = try #require(bundle.object(forInfoDictionaryKey: "ASKXUAN_WEB_BASE_URL") as? String)
        #expect(PortalRoute(role: .platform, base: value) != nil)
        let customer = try #require(bundle.object(forInfoDictionaryKey: "ASKXUAN_CUSTOMER_BASE_URL") as? String)
        #expect(PortalRoute(role: .customer, base: customer) != nil)
        let types = try #require(bundle.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
        #expect(types.count == 1)
        #expect(types.first?["CFBundleURLSchemes"] as? [String] == [PortalRoute.configured.role.scheme])
        #if TEMPLE_ADMIN
        #expect(PortalRoute.configured.role == .temple)
        #expect(bundle.bundleIdentifier == "com.askxuan.temple.mac")
        #expect(bundle.object(forInfoDictionaryKey: "CFBundleIconName") as? String == "TempleIcon")
        #else
        #expect(PortalRoute.configured.role == .platform)
        #expect(bundle.bundleIdentifier == "com.askxuan.admin.mac")
        #expect(bundle.object(forInfoDictionaryKey: "CFBundleIconName") as? String == "AppIcon")
        #endif
    }

    @Test(arguments: [
        "http://admin.example.test:8443", "https://user@admin.example.test", "https://admin.example.test/path",
        "https://admin.example.test?q=1", "https://admin.example.test#section", "file:///local"
    ])
    func rejectsInvalidConfiguration(_ value: String) {
        #expect(PortalRoute(role: .platform, base: value) == nil)
    }

    @Test func originDefaultsAndLocalTestPort() throws {
        let local = try #require(PortalRoute(role: .platform, base: "http://127.0.0.1:18764/", allowLocalTesting: true))
        #expect(local.owns(local.home))
        #expect(!local.sameOrigin(URL(string: "http://127.0.0.1")!))
        #expect(!PortalRoute(role: .platform, base: "http://localhost", allowLocalTesting: true)!.sameOrigin(URL(string: "http://localhost:443")!))
        #expect(PortalRoute(role: .temple, base: "https://example.test")!.sameOrigin(URL(string: "https://example.test:443")!))
    }

    @Test(arguments: [
        "https://admin.example.test.other.test:8443/admin/", "http://admin.example.test:8443/admin/",
        "https://admin.example.test/admin", "https://user@admin.example.test:8443/admin/",
        "https://admin.example.test:8443/administrator", "https://admin.example.test:8443/admin/%2e%2e/temple/",
        "https://admin.example.test:8443/admin/%252e%252e%252ftemple/", "https://admin.example.test:8443/admin/%5c../temple",
        "https://admin.example.test:8443/temple/masters", "https://admin.example.test:8443//admin/"
    ])
    func rejectsRoleAndOriginConfusion(_ value: String) {
        #expect(!platform.owns(URL(string: value)!))
    }

    @Test(arguments: ["/admin", "/admin/marketing/garden", "/admin/commerce/orders/17", "/shop/orders/17", "/temple/bookings/42", "/temple/onboarding"])
    func deepLinksStayInTheCorrectRole(_ path: String) throws {
        let portal = path.hasPrefix("/temple") ? temple : platform
        let other = portal.role == .temple ? platform : temple
        #expect(other.storeID != portal.storeID)
        let link = try #require(URL(string: "\(portal.role.scheme)://open\(path)?tab=refund#detail"))
        let expected = try #require(URL(string: origin.absoluteString + path + "?tab=refund#detail"))
        let url = try #require(portal.destination(link))
        #expect(url == expected)
        #expect(other.destination(link) == nil)
        #expect(!other.owns(url))
        #expect(portal.browserURL(url)?.absoluteString == origin.absoluteString + path)
        #expect(other.browserURL(url) == nil)
    }

    @Test(arguments: [
        "askxuan-admin://open/temple/", "askxuan-admin://not-local/admin/", "askxuan-admin://user@open/admin/",
        "askxuan-admin://open:9443/admin/", "askxuan-admin://open/admin/%2e%2e/temple",
        "askxuan-temple://open/admin/", "https://open/admin"
    ])
    func rejectsForeignLinks(_ value: String) {
        #expect(platform.destination(URL(string: value)!) == nil)
    }

    @Test(arguments: ["/c/shop/317", "/c/diy/54"])
    func publicPreviewOnlyTransfersPublicID(_ path: String) throws {
        let customer = try #require(Bundle.main.object(forInfoDictionaryKey: "ASKXUAN_CUSTOMER_BASE_URL") as? String)
        let source = try #require(URL(string: origin.absoluteString + path + "?tab=info#summary"))
        #expect(platform.customerPreview(source)?.absoluteString == customer + path)
        #expect(temple.customerPreview(source) == nil)
        #expect(platform.customerPreview(origin.appending(path: "/c/profile")) == nil)
        #expect(platform.customerPreview(URL(string: "https://outside.example.test" + path)!) == nil)
    }
}
