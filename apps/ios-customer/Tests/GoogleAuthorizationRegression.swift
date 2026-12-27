import Foundation
import CryptoKit

@main struct GoogleAuthorizationRegression {
    static func main() throws {
        let client = "ios-test.apps.googleusercontent.com"
        let scheme = "com.googleusercontent.apps.ios-test"
        let info: [String: Any] = ["GIDClientID":client,"CFBundleURLTypes":[["CFBundleURLSchemes":[scheme]]]]
        precondition(GoogleAccountClient(enabled:false,serverID:client,info:info) == nil)
        precondition(GoogleAccountClient(enabled:true,serverID:client,info:[:]) == nil)
        precondition(GoogleAccountClient(enabled:true,serverID:"other",info:info) == nil)
        precondition(GoogleAccountClient(enabled:true,serverID:client,info:["GIDClientID":client]) == nil)
        let config = GoogleAccountClient(enabled:true,serverID:client,info:info)!
        let server = GoogleAttempt(clientId:client,nonce:"fixture")
        let attempt = try GoogleAuthorization(client:config,attempt:server,link:true)
        let next = try GoogleAuthorization(client:config,attempt:server,link:false)
        precondition(next.action == "login" && attempt.action == "link" && attempt.state != next.state)
        let parts = URLComponents(url:attempt.url,resolvingAgainstBaseURL:false)!
        let items = Dictionary(uniqueKeysWithValues:parts.queryItems!.map { ($0.name,$0.value!) })
        precondition(parts.scheme == "https" && parts.host == "accounts.google.com")
        precondition(items["nonce"] == server.nonce && items["state"] == attempt.state)
        precondition(items["code_challenge_method"] == "S256" && items["scope"] == "openid email")
        precondition(items["response_type"] == "code" && items["redirect_uri"] == scheme + ":/oauth2redirect")
        func callback(_ extra: String) -> URL {
            URL(string:config.redirect+"?state="+attempt.state+"&"+extra)!
        }
        let request = try attempt.tokenRequest(for:callback("code=unit%2Bexample"))!
        let form = URLComponents(string:"?"+String(decoding:request.httpBody!,as:UTF8.self))!
        let tokenItems = Dictionary(uniqueKeysWithValues:form.queryItems!.map { ($0.name,$0.value!) })
        precondition(request.url?.absoluteString == "https://oauth2.googleapis.com/token" && request.httpMethod == "POST")
        precondition(tokenItems["code"] == "unit+example" && tokenItems["client_secret"] == nil)
        let verifier = tokenItems["code_verifier"]!
        let expected = Data(SHA256.hash(data:Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"=",with:"")
        precondition(verifier.count == 43 && items["code_challenge"] == expected)
        let others = ["other:/oauth2redirect?state="+attempt.state+"&code=fixture", config.redirect+"?state=stale&code=fixture",
                      scheme+"://external.invalid/oauth2redirect?state="+attempt.state+"&code=fixture",
                      scheme+":/other?state="+attempt.state+"&code=fixture"]
        for raw in others {
            let result = try attempt.tokenRequest(for: URL(string:raw)!)
            precondition(result == nil)
        }
        for raw in ["error=access_denied","code=", "code=a&code=b"] {
            do {
                _ = try attempt.tokenRequest(for:callback(raw))
                fatalError("expected callback failure")
            } catch is GoogleAccountError {}
        }
        do {
            _ = try attempt.tokenRequest(for:callback("code=late"),now:attempt.expires)
            fatalError("expected expiry")
        } catch GoogleAccountError.expired {}
        print("PASS 20 iOS Google authorization checks. Offline fixture only.")
    }
}
