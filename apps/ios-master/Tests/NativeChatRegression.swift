import Foundation

// macOS test doubles for iOS-only state. The request builder, decoder and
// conversation store are the same source files compiled by both apps.
struct UIApplication {
    enum State { case active }
    static let shared = UIApplication()
    let applicationState = State.active
}
enum AppConfig { static let baseURL = URL(string: "https://fixture.invalid/api/v1")! }

struct NativeChatNotifications {
    static let shared = NativeChatNotifications()
    func identity() -> String? { "fixture" }
}
struct ChatUpload {
    static let limit = 20 << 20
    let name: String, mime: String, bytes: Data
    let duration: TimeInterval = 0
    enum Failure: Error { case invalidSize }
}

@MainActor final class APIClient {
    static let shared = APIClient()
    var sent: [ThreadDraft] = []
    var read: [Int64] = []
    var uploaded = false
    func sessionData(for req: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let url = req.url, url.host == "fixture.invalid" else { throw URLError(.badURL) }
        var result: Any
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func row(_ id: Int) -> [String: Any] {
            ["id":id, "clientMessageId":"fixture-\(id)", "senderType":"master", "content":"示例", "createTime":"2026-12-27 10:00:00"]
        }
        switch (url.lastPathComponent, req.httpMethod) {
        case ("room", "GET"):
            result = ["peerName":"咨询会话", "serviceName":"预约", "canChat":true]
        case ("messages", "GET"):
            let before = query.first { $0.name == "beforeId" }?.value
            let after = query.first { $0.name == "afterId" }?.value
            let ids = before == "2" ? [1, 2] : after == "3" ? [3, 4] : [2, 3]
            result = ["list": ids.map(row), "hasMore":before == nil, "readThrough":1, "peerReadThrough":3]
        case ("messages", "POST"):
            let payload = try JSONDecoder().decode(ThreadDraft.self, from: req.httpBody ?? Data())
            sent.append(payload)
            if sent.count == 1 { throw URLError(.timedOut) }
            var res = row(5)
            res["clientMessageId"] = payload.clientMessageId
            res["senderType"] = "customer"
            res["content"] = payload.content
            result = res
        case ("read", "POST"):
            let receipt = try JSONDecoder().decode([String:Int64].self, from: req.httpBody ?? Data())
            read.append(receipt["throughId"]!)
            result = ["readThrough":read.last!]
        case ("attachments", "POST"):
            let raw = String(decoding: req.httpBody ?? Data(), as: UTF8.self)
            uploaded = raw.contains("filename=\"demo.txt\"") && raw.contains("example bytes")
            result = ["id":"file", "name":"demo.txt", "contentType":"text/plain", "size":13, "duration":0]
        default: throw URLError(.unsupportedURL)
        }
        let body = try JSONSerialization.data(withJSONObject: ["code":0,"data":result])
        return (body, HTTPURLResponse(url:url,statusCode:200,httpVersion:nil,headerFields:nil)!)
    }
}

@main struct NativeChatRegression {
    @MainActor static func main() async {
        let key = UUID().uuidString
        let thread = ChatThread(id: "room", role: "customer", account: key)
        let api = APIClient.shared
        await thread.refresh()
        precondition(thread.hasEarlier && thread.messages.map(\.id) == [2,3])
        await thread.refresh(earlier: true)
        precondition(!thread.hasEarlier && thread.messages.map(\.id) == [1,2,3])
        await thread.refresh(silent: true)
        precondition(thread.messages.map(\.id) == [1,2,3,4] && thread.peerRead == 3)
        await thread.markRead(4)
        await thread.markRead(3)
        precondition(api.read == [4])
        thread.draft = "  "
        precondition(!thread.canSend)
        thread.draft = String(repeating: "字", count: 2001)
        precondition(!thread.canSend)
        thread.draft = "咨询"
        await thread.prepare(ChatUpload(name:"demo.txt", mime:"text/plain", bytes:Data("example bytes".utf8)))
        precondition(api.uploaded && thread.canSend)
        await thread.send()
        precondition(thread.draft == "咨询" && thread.attachment?.id == "file" && thread.error != nil)
        let other = ChatThread(id:"room", role:"master", account:key)
        precondition(other.draft.isEmpty && other.attachment == nil)
        let restored = ChatThread(id:"room", role:"customer", account:key)
        await restored.refresh()
        await restored.retryLast()
        precondition(api.sent.count == 2 && api.sent.first?.clientMessageId == api.sent.last?.clientMessageId)
        precondition(api.sent.last?.attachmentId == "file" && api.sent.last?.kind == "file")
        precondition(restored.sentID == 5 && restored.attachment == nil && restored.draft.isEmpty)
        print("12 native chat checks passed")
    }
}
