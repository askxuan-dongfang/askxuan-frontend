import Foundation

/// All private media and chat requests use the same account-bound renewal policy.
@MainActor enum ChatNativeAPI {
    private struct Envelope<T: Decodable>: Decodable {
        let code: Int
        let message: String?
        let data: T?
    }

    private static func request<T: Decodable>(_ request: URLRequest) async throws -> T {
        guard NativeChatNotifications.shared.identity() != nil else { throw CancellationError() }
        let (data, _) = try await APIClient.shared.sessionData(for: request)
        let envelope = try JSONDecoder().decode(Envelope<T>.self, from: data)
        guard envelope.code == 0, let result = envelope.data else {
            throw NSError(domain: "Chat", code: envelope.code,
                          userInfo: [NSLocalizedDescriptionKey: envelope.message ?? "会话暂时无法加载"])
        }
        return result
    }

    static func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let base = AppConfig.baseURL.appendingPathComponent(path)
        return try await request(URLRequest(url: query.isEmpty ? base : base.appending(queryItems: query)))
    }

    static func post<Body: Encodable, T: Decodable>(_ path: String, _ body: Body) async throws -> T {
        var req = URLRequest(url: AppConfig.baseURL.appendingPathComponent(path))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(body)
        return try await request(req)
    }

    static func conversations<T: Decodable>(page: Int, query: String = "", unreadOnly: Bool = false) async throws -> T {
        try await get("chats", query: [
            URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "size", value: "30"),
            URLQueryItem(name: "query", value: query), URLQueryItem(name: "unreadOnly", value: String(unreadOnly))
        ])
    }

    static func upload(_ file: ChatUpload, to thread: String) async throws -> ThreadAttachment {
        guard !file.bytes.isEmpty && file.bytes.count <= ChatUpload.limit else { throw ChatUpload.Failure.invalidSize }
        let boundary = UUID().uuidString
        var req = URLRequest(url: AppConfig.baseURL.appendingPathComponent("chats/\(thread)/attachments"), timeoutInterval: 120)
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let name = file.name.components(separatedBy: CharacterSet(charactersIn: "\"\r\n\\/")).joined(separator: "_")
        var data = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"duration\"\r\n\r\n\(file.duration)\r\n".utf8)
        data.append(contentsOf: "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(name)\"\r\nContent-Type: \(file.mime)\r\n\r\n".utf8)
        data.append(file.bytes)
        data.append(contentsOf: "\r\n--\(boundary)--\r\n".utf8)
        req.httpBody = data
        return try await request(req)
    }

    static func download(_ attachment: ThreadAttachment, from thread: String) async throws -> Data {
        let url = AppConfig.baseURL.appendingPathComponent("chats/\(thread)/attachments/\(attachment.id)")
        let (data, response) = try await APIClient.shared.sessionData(for: URLRequest(url: url, timeoutInterval: 120))
        guard response.mimeType != "application/json", !data.isEmpty else { throw URLError(.cannotDecodeContentData) }
        return data
    }
}
