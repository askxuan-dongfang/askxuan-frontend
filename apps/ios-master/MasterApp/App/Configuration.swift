//
//  Configuration.swift
//  MasterApp
//
//  环境与全局配置：构建设置指向站点 HTTPS 服务。
//

import Foundation

/// App 运行环境
enum AppEnvironment {
    case debug
    case release

    /// 当前环境（由编译条件决定）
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
        return URL(string: "https://master.eliaukcloud.cn:8443/api/v1")!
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
        return "https://master.eliaukcloud.cn:8443/openim-api"
        #endif
    }()

    static let openIMWebSocketURL: String = {
        if let value = Bundle.main.object(forInfoDictionaryKey: "OPENIM_WS_URL") as? String, !value.isEmpty {
            return value
        }
        #if DEBUG
        return "ws://localhost:10001"
        #else
        return "wss://master.eliaukcloud.cn:8443/openim-ws"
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
        return "wss://master.eliaukcloud.cn:8443/ws"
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

    /// 请求超时时间（秒）
    static let requestTimeout: TimeInterval = 30

    /// API 客户端识别头
    static let clientType = "master"
    static let clientVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.1"
}

/// A link chooses the screen only. Identity, permissions and record visibility
/// always come from the current session and its API responses.
struct MasterLink: Identifiable {
    let id = UUID()
    let page: String
    let record: String?
    let query: [URLQueryItem]
    let route: String
    let focusReceipts: Bool

    init?(_ url: URL) {
        guard url.scheme == "askxuan-master", url.host == "open", url.user == nil, url.password == nil,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let components = parts.path.split(separator: "/").map(String.init)
        guard (1...3).contains(components.count), components.first == "m" else { return nil }
        let page = components.count == 1 ? "" : components[1]
        let record = components.count == 3 ? components[2] : nil
        if let record {
            guard record.count <= 128, record.allSatisfy({ $0.isLetter || $0.isNumber || "-_".contains($0) }) else { return nil }
            switch page {
            case "earnings": guard record == "history" else { return nil }
            case "blessings": guard let number = Int64(record), number > 0 else { return nil }
            case "bookings", "chats", "fulfillment": break
            default: return nil
            }
        } else {
            guard ["", "announcements", "blessings", "bookings", "calendar", "chats", "content", "earnings",
                   "fulfillment", "growth", "pricing", "profile", "reviews", "service-tags", "settings"].contains(page) else { return nil }
        }
        self.page = page
        self.record = record
        self.query = parts.queryItems ?? []
        self.route = parts.path + (parts.percentEncodedQuery.map { "?" + $0 } ?? "")
        self.focusReceipts = parts.fragment == "receipts"
    }
}
