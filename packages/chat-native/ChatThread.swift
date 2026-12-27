import SwiftUI

struct ThreadAttachment: Codable {
    let id: String
    let name: String
    let contentType: String
    let size: Int
    let duration: Double

    var kind: String {
        switch contentType.split(separator: "/").first {
        case "image": "image"
        case "video": "video"
        case "audio": "audio"
        default: "file"
        }
    }
}

struct ThreadMessage: Decodable, Identifiable {
    let id: Int64
    let clientMessageId: String
    let senderType: String
    let content: String
    let createTime: String
    let attachment: ThreadAttachment?
    let read: Bool?
}

struct ThreadDraft: Codable {
    let clientMessageId: String
    let content: String
    let kind: String
    let attachmentId: String?

    init(text: String, attachment: ThreadAttachment?) {
        clientMessageId = UUID().uuidString
        content = text
        kind = attachment?.kind ?? "text"
        attachmentId = attachment?.id
    }
}

@MainActor final class ChatThread: ObservableObject {
    struct Peer: Decodable {
        let peerName: String
        let serviceName: String
        let canChat: Bool
        let expiresAt: String?
    }
    struct Window: Decodable {
        let list: [ThreadMessage]
        let hasMore: Bool
        let readThrough: Int64
        let peerReadThrough: Int64
    }
    @Published private(set) var peer: Peer?
    @Published private(set) var messages: [ThreadMessage] = []
    @Published private(set) var peerRead: Int64 = 0
    @Published private(set) var hasEarlier = false
    @Published private(set) var fetchingEarlier = false
    @Published private(set) var sending = false
    @Published private(set) var initialLoad = true
    @Published var draft: String
    @Published var attachment: ThreadAttachment?
    @Published var error: String?
    @Published var sentID: Int64?
    private var retry: ThreadDraft?
    private let key: String
    private var readThrough: Int64 = 0
    let id: String
    let role: String

    init(id: String, role: String, account: String) {
        self.id = id
        self.role = role
        key = "askxuan.draft.\(role).\(account).\(id)"
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            draft = saved.text
            retry = saved.retry
            attachment = saved.attachment
        } else { draft = "" }
    }

    private struct Saved: Codable {
        let text: String
        let retry: ThreadDraft?
        let attachment: ThreadAttachment?
    }

    func save() {
        if draft.isEmpty && attachment == nil && retry == nil {
            UserDefaults.standard.removeObject(forKey: key)
        } else {
            UserDefaults.standard.set(try? JSONEncoder().encode(Saved(text: draft, retry: retry, attachment: attachment)), forKey: key)
        }
    }

    var canSend: Bool {
        peer?.canChat == true && !sending && draft.unicodeScalars.count <= 2000 &&
            (!draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || attachment != nil)
    }

    private func merge(_ batch: [ThreadMessage]) {
        guard !batch.isEmpty else { return }
        var byID = Dictionary(uniqueKeysWithValues: messages.map { ($0.id, $0) })
        for message in batch {
            byID[message.id] = message
            if let retry, retry.clientMessageId == message.clientMessageId && message.senderType == role {
                clearIfUnchanged(retry)
            }
        }
        messages = byID.values.sorted { $0.id < $1.id }
    }

    private func clearIfUnchanged(_ sent: ThreadDraft) {
        if draft.trimmingCharacters(in: .whitespacesAndNewlines) == sent.content { draft = "" }
        if attachment?.id == sent.attachmentId { attachment = nil }
        retry = nil
        save()
    }

    func refresh(earlier: Bool = false, silent: Bool = false) async {
        guard !earlier || !fetchingEarlier else { return }
        if earlier { fetchingEarlier = true }
        defer {
            initialLoad = false
            if earlier { fetchingEarlier = false }
        }
        do {
            if !silent || peer == nil { peer = try await ChatNativeAPI.get("chats/\(id)") }
            var query = [URLQueryItem(name: "size", value: "50")]
            if earlier, let first = messages.first {
                query.append(URLQueryItem(name: "beforeId", value: String(first.id)))
            } else if let last = messages.last {
                query.append(URLQueryItem(name: "afterId", value: String(last.id)))
            }
            let page: Window = try await ChatNativeAPI.get("chats/\(id)/messages", query: query)
            if earlier || messages.isEmpty { hasEarlier = page.hasMore }
            readThrough = max(readThrough, page.readThrough)
            peerRead = max(peerRead, page.peerReadThrough)
            merge(page.list)
            if !silent { error = nil }
        } catch {
            if !Task.isCancelled && (!silent || peer == nil) { self.error = error.localizedDescription }
        }
    }

    func markRead(_ id: Int64) async {
        guard id > readThrough, UIApplication.shared.applicationState == .active else { return }
        struct Receipt: Decodable { let readThrough: Int64 }
        if let value: Receipt = try? await ChatNativeAPI.post("chats/\(self.id)/read", ["throughId": id]) {
            readThrough = max(readThrough, value.readThrough)
        }
    }

    func prepare(_ upload: ChatUpload) async {
        guard !sending else { return }
        sending = true
        defer { sending = false }
        do {
            attachment = try await ChatNativeAPI.upload(upload, to: id)
            retry = nil
            error = nil
            save()
        } catch { self.error = error.localizedDescription }
    }

    func retryLast() async {
        if let retry, retry.content == draft.trimmingCharacters(in: .whitespacesAndNewlines),
           retry.attachmentId == attachment?.id, canSend {
            await send()
        } else {
            await refresh()
        }
    }

    func send() async {
        guard canSend else { return }
        sending = true
        defer { sending = false }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload: ThreadDraft
        if let retry, retry.content == text && retry.attachmentId == attachment?.id { payload = retry }
        else { payload = ThreadDraft(text: text, attachment: attachment) }
        retry = payload
        save()
        do {
            let result: ThreadMessage = try await ChatNativeAPI.post("chats/\(id)/messages", payload)
            merge([result])
            sentID = result.id
            error = nil
        } catch { self.error = error.localizedDescription }
    }
}
