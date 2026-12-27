import CryptoKit
import Foundation

/// Only public iOS application identifiers belong here. A web client ID is never a fallback.
struct GoogleAccountClient {
    let id: String
    let scheme: String
    var redirect: String { scheme + ":/oauth2redirect" }

    init?(enabled: Bool, serverID: String?, info: [String: Any] = Bundle.main.infoDictionary ?? [:]) {
        guard enabled, let id = info["GIDClientID"] as? String, !id.isEmpty, id == serverID,
              id.hasSuffix(".apps.googleusercontent.com"), !id.hasPrefix("."),
              let types = info["CFBundleURLTypes"] as? [[String: Any]] else { return nil }
        let scheme = id.split(separator: ".").reversed().joined(separator: ".")
        guard types.contains(where: { ($0["CFBundleURLSchemes"] as? [String])?.contains(scheme) == true }) else { return nil }
        self.id = id
        self.scheme = scheme
    }
}

struct GoogleAttempt: Decodable {
    let clientId: String
    let nonce: String
}

enum GoogleAccountError: LocalizedError {
    case unavailable, cancelled, invalid, expired

    var errorDescription: String? {
        switch self {
        case .unavailable: return "Google 登录暂不可用，请使用问玄账号"
        case .cancelled: return "已取消 Google 授权"
        case .invalid: return "Google 授权未完成，请重新开始"
        case .expired: return "登录已超时，请重新开始"
        }
    }
}

/// A user-initiated trip to the external browser. Keep a single attempt in memory.
/// The access token from Google is never used to access the application's backend.
struct GoogleAuthorization {
    let client: GoogleAccountClient
    let expires: Date
    let action: String
    let state: String
    let url: URL
    private let verifier: String

    init(client: GoogleAccountClient, attempt: GoogleAttempt, link: Bool, now: Date = .now) throws {
        guard attempt.clientId == client.id, !attempt.nonce.isEmpty else { throw GoogleAccountError.unavailable }
        self.client = client
        action = link ? "link" : "login"
        expires = now.addingTimeInterval(300)
        state = UUID().uuidString
        let key = SymmetricKey(size: .bits256)
        verifier = key.withUnsafeBytes { Data($0).urlSafeBase64 }
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).urlSafeBase64
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "accounts.google.com"
        parts.path = "/o/oauth2/v2/auth"
        parts.queryItems = [
            URLQueryItem(name: "client_id", value: client.id),
            URLQueryItem(name: "redirect_uri", value: client.redirect),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email"),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "nonce", value: attempt.nonce),
            URLQueryItem(name: "prompt", value: "select_account")
        ]
        guard let url = parts.url else { throw GoogleAccountError.unavailable }
        self.url = url
    }

    /// Ignore unrelated deep links and a late callback from a cancelled attempt.
    func tokenRequest(for callback: URL, now: Date = .now) throws -> URLRequest? {
        guard let parts = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              parts.scheme == client.scheme, parts.host == nil, parts.path == "/oauth2redirect",
              let query = parts.queryItems, query.filter({ $0.name == "state" }).map(\.value) == [state] else { return nil }
        guard now < expires else { throw GoogleAccountError.expired }
        if let failure = query.first(where: { $0.name == "error" })?.value {
            throw failure == "access_denied" ? GoogleAccountError.cancelled : GoogleAccountError.invalid
        }
        let codes = query.filter { $0.name == "code" }
        guard codes.count == 1, let code = codes.first?.value, !code.isEmpty else { throw GoogleAccountError.invalid }
        var parameters = URLComponents()
        parameters.queryItems = [
            URLQueryItem(name: "client_id", value: client.id),
            URLQueryItem(name: "redirect_uri", value: client.redirect),
            URLQueryItem(name: "grant_type", value: "authorization_code"),
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "code_verifier", value: verifier)
        ]
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = parameters.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        return request
    }

    func credential(_ request: URLRequest) async throws -> String {
        struct Response: Decodable { let id_token: String }
        let transport = URLSession(configuration: .ephemeral)
        defer { transport.finishTasksAndInvalidate() }
        let (data, response) = try await transport.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let result = try? JSONDecoder().decode(Response.self, from: data),
              !result.id_token.isEmpty else { throw GoogleAccountError.invalid }
        return result.id_token
    }
}

private extension Data {
    var urlSafeBase64: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
