import Combine
import Foundation
import Security

struct AdminIssue: LocalizedError {
    let message: String
    let expired: Bool
    init(_ message: String, expired: Bool = false) {
        self.message = message
        self.expired = expired
    }
    var errorDescription: String? { message }
}

private struct AdminCredentials: Codable {
    var access: String
    var refresh: String
    let userID: Int
    let account: String
    let name: String
    let avatar: String

    init(login: [String: Any]) throws {
        guard let access = login["accessToken"] as? String, !access.isEmpty,
              let user = login["userInfo"] as? [String: Any],
              let id = user["userId"] as? Int else { throw AdminIssue("登录信息不完整，请重新登录") }
        self.access = access
        self.refresh = login["refreshToken"] as? String ?? ""
        self.userID = id
        self.account = user["mobile"] as? String ?? ""
        self.name = user["nickname"] as? String ?? account
        self.avatar = user["avatar"] as? String ?? ""
    }

    func renewed(_ result: [String: Any]) throws -> Self {
        guard let token = result["accessToken"] as? String, !token.isEmpty else {
            throw AdminIssue("登录已失效，请重新登录", expired: true)
        }
        var updated = self
        updated.access = token
        if let next = result["refreshToken"] as? String, !next.isEmpty { updated.refresh = next }
        return updated
    }
}

// A saved credential never carries roles or permissions. Restore always asks the server.
private struct AdminKeychain {
    let key: [String: Any]
    init(role: AdminRole, origin: URL) {
        key = [kSecClass as String: kSecClassGenericPassword,
               kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "com.askxuan") + ".admin.session",
               kSecAttrAccount as String: role.rawValue + "@" + origin.absoluteString]
    }
    func read() -> AdminCredentials? {
        var query = key
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(AdminCredentials.self, from: data)
    }
    func store(_ credentials: AdminCredentials) -> Bool {
        guard let data = try? JSONEncoder().encode(credentials) else { return false }
        let value = [kSecValueData as String: data]
        let status = SecItemUpdate(key as CFDictionary, value as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        var entry = key
        entry[kSecValueData as String] = data
        #if os(iOS)
        entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        #endif
        return SecItemAdd(entry as CFDictionary, nil) == errSecSuccess
    }
    func clear() { SecItemDelete(key as CFDictionary) }
}

@MainActor
final class AdminSession: ObservableObject {
    let role: AdminRole
    let origin: URL
    private let vault: AdminKeychain?
    private let transport: URLSession
    private var credentials: AdminCredentials?
    private var renewal: Task<Void, Error>?
    @Published private(set) var access: AdminAccess?
    @Published private(set) var notice = ""
    @Published private(set) var saved = true

    var isApplicant: Bool { access?.job == "temple_applicant" }
    var signedIn: Bool { access != nil && !isApplicant }
    var name: String { credentials?.name ?? "" }
    var avatar: String { credentials?.avatar ?? "" }
    var accountName: String { credentials?.account ?? "" }
    var organization: String { access?.organization ?? "" }
    var templeID: String { access?.templeCode ?? "" }
    var userID: String { credentials.map { String($0.userID) } ?? "" }
    var roles: [String] { access.map { [$0.job] } ?? [] }
    var homePath: String { access?.homePath ?? "/dashboard" }
    var canManageGarden: Bool { canOpen("/marketing/garden") }
    var groups: [AdminMenuGroup] {
        guard let access else { return [] }
        let groups = access.groups
        guard L10n.store.resolved == "zh-Hant" else { return groups }
        func title(_ value: String) -> String { AdminDirectory.additionalTraditional[value] ?? L10n.lookup(value) }
        func localized(_ item: AdminMenuItem) -> AdminMenuItem {
            let translated = title(item.title)
            return AdminMenuItem(title: translated, path: item.path,
                                 aliases: translated == item.title ? item.aliases : item.aliases + [item.title],
                                 pages: item.pages.map(localized), shortcuts: item.shortcuts.map(localized))
        }
        return groups.map { AdminMenuGroup(id: $0.id, title: title($0.title), items: $0.items.map(localized)) }
    }

    init(role: AdminRole, origin: URL, transport: URLSession = URLSession(configuration: .ephemeral), persistSession: Bool = true) {
        self.role = role
        self.origin = origin
        self.transport = transport
        self.vault = persistSession ? AdminKeychain(role: role, origin: origin) : nil
    }

    func canOpen(_ path: String) -> Bool { access?.canOpen(path) == true }
    func can(_ permission: String) -> Bool { access?.can(permission) == true }

    func restore() async {
        guard credentials == nil, let stored = vault?.read() else { return }
        credentials = stored
        do {
            try await refreshAccess()
        } catch {
            credentials = nil
            notice = error.localizedDescription
        }
    }

    func login(account: String, password: String, proof: [String: String]) async throws {
        notice = ""
        var body = proof
        body["account"] = account
        body["password"] = password
        let login = try await object("POST", "/auth/admin/login", body: body)
        credentials = try AdminCredentials(login: login)
        do {
            try await refreshAccess()
            if let credentials { saved = vault?.store(credentials) ?? false }
        } catch {
            await logout()
            throw error
        }
    }

    func refreshAccess() async throws {
        let profile = try await object("GET", "/auth/access")
        guard let credentials, profile["userId"] as? Int == credentials.userID else {
            throw AdminIssue("登录信息已变更，请重新登录", expired: true)
        }
        let jobs = profile["roles"] as? [String] ?? []
        let permissions = profile["permissions"] as? [String] ?? []
        var garden = false
        if role == .platform, profile["authzScope"] as? String == "platform",
           !jobs.contains("platform_super"), jobs.contains("platform_service") || permissions.contains("platform.marketing.read") {
            let result = try? await object("POST", "/yunxiu/api", body: ["action": "opsAccess"])
            garden = result?["granted"] as? Bool == true
        }
        guard self.credentials?.userID == credentials.userID else { throw CancellationError() }
        access = try AdminAccess(role: role, response: profile, garden: garden)
    }

    func logout() async {
        let previous = credentials
        clearAccount()
        if let previous { await revoke(previous.access) }
    }

    func revoke(_ token: String) async {
        var request = authorizedRequest("/auth/logout")
        request.httpMethod = "POST"
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["accessToken": token])
        request.timeoutInterval = 8
        _ = try? await transport.data(for: request)
    }

    private func clearAccount() {
        renewal?.cancel()
        renewal = nil
        vault?.clear()
        credentials = nil
        access = nil
        notice = ""
    }

    func authorizedRequest(_ path: String) -> URLRequest {
        // Assemble the request relative to the configured origin even for attachment paths.
        let suffix = path.hasPrefix("/") ? path : "/" + path
        let endpoint = suffix.hasPrefix("/api/v1/") || suffix.hasPrefix("/yunxiu/") ? suffix : "/api/v1" + suffix
        var request = URLRequest(url: URL(string: endpoint, relativeTo: origin)!.absoluteURL,
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 65)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if endpoint.hasPrefix("/yunxiu/") {
            // Hosted garden permissions distinguish the admin origin from the public client.
            var source = URLComponents(url:origin,resolvingAgainstBaseURL:false)
            source?.path="";source?.query=nil;source?.fragment=nil
            request.setValue(source?.string,forHTTPHeaderField:"Origin")
        }
        request.setValue(role.rawValue + "-admin", forHTTPHeaderField: "X-Client-Type")
        request.setValue(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.1",
                         forHTTPHeaderField: "X-Client-Version")
        if let credentials { request.setValue("Bearer " + credentials.access, forHTTPHeaderField: "Authorization") }
        return request
    }

    func request(_ method: String, _ path: String, query: [String: String] = [:], body: Any? = nil) async throws -> Any {
        var message = authorizedRequest(path)
        message.httpMethod = method
        if path.hasPrefix("/admin/files/backups"), method == "POST" { message.timeoutInterval = 660 }
        if !query.isEmpty, var parts = message.url.flatMap({ URLComponents(url: $0, resolvingAgainstBaseURL: true) }) {
            parts.queryItems = (parts.queryItems ?? []) + query.map { URLQueryItem(name: $0.key, value: $0.value) }
            message.url = parts.url
        }
        if let body { message.httpBody = try JSONSerialization.data(withJSONObject: body, options: .fragmentsAllowed) }
        let result = try await perform(message, asJSON: true)
        if result.data.isEmpty { return NSNull() }
        guard let json = result.json else { throw AdminIssue("服务返回的数据无法读取") }
        if let object = json as? [String: Any], object["code"] is NSNumber { return object["data"] ?? NSNull() }
        return json
    }

    func object(_ method: String, _ path: String, query: [String: String] = [:], body: Any? = nil) async throws -> [String: Any] {
        let result = try await request(method, path, query: query, body: body)
        guard let object = result as? [String: Any] else { throw AdminIssue("服务返回的数据不完整") }
        return object
    }

    func send(_ request: URLRequest, asJSON: Bool = false) async throws -> (Data, HTTPURLResponse) {
        let result = try await perform(request, asJSON: asJSON)
        return (result.data, result.response)
    }

    private func perform(_ request: URLRequest, asJSON: Bool) async throws -> (data: Data, response: HTTPURLResponse, json: Any?) {
        var message = request
        let current = credentials
        for attempt in 0...1 {
            let (data, response) = try await transport.data(for: message)
            guard let http = response as? HTTPURLResponse else { throw AdminIssue("暂时无法连接服务") }
            let isJSON = asJSON || http.mimeType == "application/json"
            let json = isJSON ? try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) : nil
            let root = json as? [String: Any]
            let code = root?["code"] as? Int ?? 0
            let status = http.statusCode
            #if DEBUG && NATIVE_ADMIN_CHECK
            AdminProbe.record(message.httpMethod ?? "GET",message.url,status,code)
            #endif
            let expired = status != 403 && !(40300..<40400).contains(code) && code != 40104 &&
                (status == 401 || [40101, 40102, 40103, 40105].contains(code))
            if let current, self.credentials?.userID != current.userID { throw CancellationError() }
            if expired, let current {
                if code == 40105 {
                    clearAccount()
                    notice = "会话已失效，请重新登录"
                    throw AdminIssue(notice,expired:true)
                }
                if attempt == 0 {
                    try await renew(current)
                    message.setValue(credentials.map { "Bearer " + $0.access }, forHTTPHeaderField: "Authorization")
                    continue
                }
                clearAccount()
                notice = "登录已失效，请重新登录"
            }
            guard (200..<300).contains(status), code == 0 else {
                throw AdminIssue(root?["message"] as? String ?? "请求失败，请稍后重试", expired: expired)
            }
            return (data, http, json)
        }
        throw AdminIssue("登录已失效，请重新登录", expired: true)
    }

    private func renew(_ previous: AdminCredentials) async throws {
        if let renewal { return try await renewal.value }
        guard credentials?.access == previous.access else { return }
        let work = Task {
            var message = authorizedRequest("/auth/refresh")
            message.setValue(nil, forHTTPHeaderField: "Authorization")
            message.httpMethod = "POST"
            message.httpBody = try JSONSerialization.data(withJSONObject: ["refreshToken": previous.refresh])
            let (data, response) = try await transport.data(for: message)
            guard credentials?.access == previous.access else { throw CancellationError() }
            guard let http = response as? HTTPURLResponse else { throw AdminIssue("暂时无法连接服务") }
            let root = (try? JSONSerialization.jsonObject(with:data)) as? [String:Any]
            let code = root?["code"] as? Int
            if http.statusCode == 401 || [40101,40102,40103,40105].contains(code ?? 0) {
                throw AdminIssue("登录已失效，请重新登录", expired:true)
            }
            guard (200..<300).contains(http.statusCode), code == 0,
                  let value = root?["data"] as? [String:Any] else {
                throw AdminIssue("暂时无法刷新登录，请稍后重试")
            }
            let updated = try previous.renewed(value)
            credentials = updated
            saved = vault?.store(updated) ?? false
        }
        renewal = work
        defer { renewal = nil }
        do {
            try await work.value
        } catch let error as AdminIssue where error.expired {
            clearAccount()
            notice = error.message
            throw error
        }
    }
}
