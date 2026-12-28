//
//  Configuration.swift
//  DongFangApp
//
//  环境与全局配置：构建设置指向站点 HTTPS 服务。
//

import Foundation

/// App 运行环境
enum AppEnvironment {
    case debug
    case release

    static var current: AppEnvironment {
        #if DEBUG
        return .debug
        #else
        return .release
        #endif
    }

    var displayName: String {
        switch self {
        case .debug:   return "Debug（站点联调）"
        case .release: return "Release（站点）"
        }
    }
}

/// 全局配置
enum AppConfig {
    /// API BaseURL（已包含版本前缀 /api/v1）
    /// - Debug/Release：构建设置中的站点 HTTPS 地址
    static let baseURL: URL = {
        #if DEBUG
        if let value=ProcessInfo.processInfo.environment["ASKXUAN_JOURNEY_API_URL"], let url=URL(string:value), ["localhost","127.0.0.1"].contains(url.host ?? "") { return url }
        #endif
        if let value = Bundle.main.object(forInfoDictionaryKey: "ASKXUAN_API_BASE_URL") as? String,
           let url = URL(string: value), !value.isEmpty {
            return url
        }
        #if DEBUG
        return URL(string: "http://localhost:8080/api/v1")!
        #else
        return URL(string: "https://wenxuan.eliaukcloud.cn:8443/api/v1")!
        #endif
    }()

    static var usingLocalFixture: Bool {
        #if DEBUG
        ["localhost", "127.0.0.1"].contains(baseURL.host ?? "")
        #else
        false
        #endif
    }

    static var fixtureScreen: String? {
        guard usingLocalFixture else { return nil }
        return ProcessInfo.processInfo.environment["ASKXUAN_NATIVE_SCREEN"]
    }

    static let openIMAPIURL: String = {
        if let value = Bundle.main.object(forInfoDictionaryKey: "OPENIM_API_URL") as? String, !value.isEmpty {
            return value
        }
        #if DEBUG
        return "http://localhost:10002"
        #else
        return "https://wenxuan.eliaukcloud.cn:8443/openim-api"
        #endif
    }()

    static let openIMWebSocketURL: String = {
        if let value = Bundle.main.object(forInfoDictionaryKey: "OPENIM_WS_URL") as? String, !value.isEmpty {
            return value
        }
        #if DEBUG
        return "ws://localhost:10001"
        #else
        return "wss://wenxuan.eliaukcloud.cn:8443/openim-ws"
        #endif
    }()

    /// WebSocket BaseURL（预留）
    /// 注意：后端 message-service 暂未提供 WebSocket 接口，
    /// 当前实时消息通过 HTTP 轮询实现（见 WebSocketManager）。
    /// 此配置待后端支持 WS 后启用。
    static let wsBaseURL: String = {
        #if DEBUG
        return "ws://localhost:8080/ws"
        #else
        return "wss://wenxuan.eliaukcloud.cn:8443/ws"
        #endif
    }()

    /// 是否为 Debug 环境
    static var isDebug: Bool { AppEnvironment.current == .debug }

    /// 是否启用本地 Mock 数据回退（网络失败时使用内置占位数据）
    /// 默认关闭：API 失败时直接展示错误/空状态，避免假数据掩盖后端不可用问题
    static let enableMockFallback: Bool = {
        #if DEBUG
        return false
        #else
        return false
        #endif
    }()

    /// Keychain 中存储 JWT Token 的 Service 名
    static let keychainService = usingLocalFixture ? "com.dongfang.customer.fixture" : "com.dongfang.customer"

    /// Keychain 中存储 JWT Token 的 Key
    static let tokenKey = "df_jwt_token"

    /// Keychain 中存储 RefreshToken 的 Key
    static let refreshTokenKey = "df_refresh_token"

    /// 默认用户 ID（未登录态下使用的占位）
    static let defaultUserId = "U001"

    /// 请求超时时间（秒）
    static let requestTimeout: TimeInterval = 30

    /// API 客户端识别头
    static let clientType = "customer"
    static let clientVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.1"
}

struct ShifangLink: Identifiable {
    let id = UUID()
    let reading: Bool
    let site: Int?
    let hall: Int?
    let panel: String?
    let slip: Int?
    let order: String?
    let tablet: String?
    let shared: String?

    init?(_ url: URL) {
        guard url.scheme == "askxuan-customer", url.host == "open", url.user == nil, url.password == nil,
              ["/yunxiu", "/yunxiu/reading", "/c/quiet"].contains(url.path) else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        reading = url.path == "/yunxiu/reading" || items.contains { $0.name == "light" }
        site = items.first { $0.name == "site" }?.value.flatMap(Int.init)
        hall = items.first { $0.name == "hall" }?.value.flatMap(Int.init)
        func parameter(_ key: String) -> String? {
            guard let value = items.first(where: { $0.name == key })?.value, !value.isEmpty, value.count <= 128 else { return nil }
            return value
        }
        let view = parameter("view")
        slip = parameter("slip").flatMap(Int.init)
        order = view == "receipts" ? parameter("order") : nil
        tablet = parameter("tablet").flatMap { UUID(uuidString: $0) == nil ? nil : $0 }
        shared = parameter("shared")
        if view == "wish" { panel = "许愿与还愿" }
        else if slip != nil || view == "oracle" { panel = "抽签与掷筊" }
        else if view == "listen" { panel = "诵读" }
        else if view == "self" { panel = "许愿与还愿" }
        else if view == "voices" { panel = "祈愿回应" }
        else if view == "history" || view == "bronzes" { panel = "造像史册" }
        else if tablet != nil { panel = "供奉陈列" }
        else if view == "receipts" { panel = "供奉记录" }
        else if view == "offerings" { panel = "随喜供养" }
        else if shared != nil { panel = "朋友的寄语" }
        else { panel = nil }
    }
}

/// Media transfers can use the gateway origin or an absolute, signed provider URL.
func remoteMediaAddress(_ address: String, baseURL: URL) -> URL? {
    guard !address.hasPrefix("//"), !address.contains("\\"),
          let url = URL(string: address, relativeTo: address.hasPrefix("/") ? baseURL : nil)?.absoluteURL,
          ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil,
          url.user == nil, url.password == nil else { return nil }
    return url
}

/// Route only to known native pages. Do not forward incoming strings to a browser or a network URL.
struct CustomerNativeLink: Identifiable {
    let id = UUID()
    let route: String

    init?(_ url: URL) {
        guard url.scheme == "askxuan-customer", url.host == "open", url.user == nil, url.password == nil,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let parts = components.path.split(separator: "/").map(String.init)
        guard (2...4).contains(parts.count), parts[0] == "c",
              parts.allSatisfy({ !$0.isEmpty && $0.count <= 128 && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" } }) else { return nil }
        if parts[1] == "live" {
            guard parts.count == 3, let room = Int64(parts[2]), room > 0 else { return nil }
        }
        let roots = ["live","login","search","courtyard","temples","masters","services","diy","shop","rewards","activities",
                     "bookings","service-progress","addresses","favorites","coupons","profile","reviews","review",
                     "chats","community","messages","announcements","records","wallet","points","growth","ai","intentions"]
        guard roots.contains(parts[1]) else { return nil }
        route = components.percentEncodedPath + (components.percentEncodedQuery.map { "?" + $0 } ?? "") +
            (components.percentEncodedFragment.map { "#" + $0 } ?? "")
    }
}

struct CustomerMarketingActivity: Decodable {
    let name, startTime, endTime: String
    let description, imageUrl, location: String?
    private enum CodingKeys: String, CodingKey { case name, startTime, endTime, config }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = (try? values.decode(String.self, forKey: .name)) ?? ""
        startTime = (try? values.decode(String.self, forKey: .startTime)) ?? ""
        endTime = (try? values.decode(String.self, forKey: .endTime)) ?? ""
        let raw = (try? values.decode(String.self, forKey: .config)) ?? ""
        let fields = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any]
        func text(_ key: String) -> String? {
            guard let value = fields?[key] as? String, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return value
        }
        description = text("description")
        location = text("location")
        if let source = text("imageUrl"), !source.contains("\n"), !source.contains("\r"),
           let image = remoteMediaAddress(source, baseURL: AppConfig.baseURL),
           source.hasPrefix("/") || image.scheme == "https" {
            imageUrl = source
        } else { imageUrl = nil }
    }
}
