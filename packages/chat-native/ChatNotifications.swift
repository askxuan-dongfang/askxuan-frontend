import SwiftUI
import UserNotifications
import UIKit

struct ChatNotificationIdentity { let role: String; let accountID: String; let userID: String; let token: String; let nickname: String }
struct ChatNotificationDestination: Identifiable, Sendable {
    enum Kind: String, Sendable { case chat, announcement, message }
    let id: String
    let kind: Kind
    init(id: String) { self.id = id; kind = .chat }

    init?(payload: [AnyHashable: Any], role: String) {
        if let audience = payload["audience"] as? String, audience != role { return nil }
        if let conversation = payload["conversationId"] as? String {
            guard (1...64).contains(conversation.utf8.count),
                  conversation.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
            else { return nil }
            kind = .chat
            id = conversation
        } else {
            guard let raw = payload["kind"] as? String, let event = Kind(rawValue: raw), event != .chat else { return nil }
            kind = event
            id = raw
        }
    }
}

@MainActor final class NativeChatNotifications: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NativeChatNotifications()
    @Published var destination: ChatNotificationDestination?
    @Published private(set) var enabled = false
    @Published private(set) var chatUnread = 0
    @Published private(set) var denied = false
    @Published private(set) var error: String?
    var identity: () -> ChatNotificationIdentity? = { nil }
    private var deviceToken: String?
    var openConversation: String?
    private var seenCall: String?
    private var pending: ChatNotificationDestination?
    private var preference: String { "askxuan.notifications." + (identity()?.accountID ?? "guest") }
    private var registeredIdentity = ""
    var registered: Bool { enabled && !registeredIdentity.isEmpty }
    static var environment: String {
        #if DEBUG
        return "sandbox"
        #else
        return "production"
        #endif
    }
    func configure(_ identity: @escaping () -> ChatNotificationIdentity?) { self.identity = identity; UNUserNotificationCenter.current().delegate = self }
    func requestPermission() async {
        do {
            let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert,.badge,.sound])
            if allowed, identity() != nil { UserDefaults.standard.set(true, forKey: preference) }
            await refresh()
        } catch { self.error = "暂时无法开启消息提醒，请稍后重试。" }
    }
    func refresh() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        enabled = (settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional) && UserDefaults.standard.bool(forKey: preference)
        denied = settings.authorizationStatus == .denied
        if enabled, identity() != nil { UIApplication.shared.registerForRemoteNotifications(); await register() }
        if let pending, identity() != nil { self.pending = nil; destination = pending }
    }
    func received(token: Data) { deviceToken = token.map { String(format: "%02x", $0) }.joined(); Task { await register() } }
    func registrationFailed() { error = "系统消息提醒暂未连接，请稍后重试。" }
    private func register() async {
        guard enabled, let who = identity(), let deviceToken else { return }
        let key = "\(who.role):\(who.accountID):\(deviceToken)"
        guard registeredIdentity != key else { return }
        do {
            let payload: [String: String] = ["userId":who.userID,"clientType":who.role,"platform":"ios","deviceToken":deviceToken,
                "bundleId":Bundle.main.bundleIdentifier ?? "","appVersion":Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1.0","environment":Self.environment]
            try await deviceRequest(method:"POST",who:who,payload:payload)
            if identity()?.accountID == who.accountID { registeredIdentity = key; error = nil }
        } catch {
            if AuthStore.shared.isLoggedIn, !(error is CancellationError), (error as? APIError)?.isCancellation != true {
                self.error = "消息提醒连接失败，点击重试。"
            }
        }
    }
    func monitor() async {
        while !Task.isCancelled {
            if identity() != nil,UIApplication.shared.applicationState == .active {
                struct Count:Decodable{let count:Int}
                if let result:Count=try? await ChatNativeAPI.get("chats/unread"){chatUnread=result.count}
                struct Incoming:Decodable{struct Call:Decodable{let id:String;let conversationId:String};let call:Call?}
                if let result:Incoming=try? await ChatNativeAPI.get("chats/incoming-call"),let call=result.call,seenCall != call.id {
                    seenCall=call.id
                    if openConversation != call.conversationId {destination = .init(id:call.conversationId)}
                }
            }else if identity()==nil{chatUnread=0}
            try? await Task.sleep(for:.seconds(4))
        }
    }
    func unbind() {
        registeredIdentity = ""; destination = nil; openConversation = nil
        pending = nil; seenCall = nil; chatUnread = 0; error = nil; enabled = false
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        guard let who = identity(), let deviceToken else { return }
        Task { try? await deviceRequest(method:"DELETE",who:who,payload:["userId":who.userID,"deviceToken":deviceToken]) }
    }
    private func deviceRequest(method:String,who:ChatNotificationIdentity,payload:[String:String]) async throws {
        var request = URLRequest(url:AppConfig.baseURL.appendingPathComponent("messages/device-token"))
        request.httpMethod = method; request.setValue("Bearer \(who.token)",forHTTPHeaderField:"Authorization")
        request.setValue("application/json",forHTTPHeaderField:"Content-Type");request.httpBody = try JSONSerialization.data(withJSONObject:payload)
        let data: Data
        let response: URLResponse
        if method == "DELETE" {
            // Best-effort cleanup with the departing account's captured token. Never refresh or log out a newer login.
            (data,response) = try await URLSession.shared.data(for:request)
        } else {
            let context = AuthStore.shared.requestSession
            guard context.accessToken == who.token else { throw CancellationError() }
            (data,response) = try await APIClient.shared.sessionData(for:request, context:context)
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let body = try JSONSerialization.jsonObject(with:data) as? [String:Any],
              (body["code"] as? Int ?? 0) == 0 else { throw URLError(.badServerResponse) }
    }
    func disable() async {
        guard let who = identity() else { return }
        do {
            if let deviceToken {
                try await deviceRequest(method: "DELETE", who: who, payload: ["userId": who.userID, "deviceToken": deviceToken])
            }
            guard self.identity()?.accountID == who.accountID else { return }
            UserDefaults.standard.removeObject(forKey: preference)
            UIApplication.shared.unregisterForRemoteNotifications()
            registeredIdentity = ""
            enabled = false
            error = nil
        } catch { self.error = "消息提醒未关闭，请重试" }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                             withCompletionHandler complete: @escaping (UNNotificationPresentationOptions) -> Void) {
        let event = ChatNotificationDestination(payload: notification.request.content.userInfo, role: AppConfig.clientType)
        Task { @MainActor in
            guard let event, identity() != nil else { complete([]); return }
            complete(event.kind == .chat && event.id == openConversation ? [] : [.banner, .sound])
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                             withCompletionHandler complete: @escaping () -> Void) {
        let event = ChatNotificationDestination(payload: response.notification.request.content.userInfo, role: AppConfig.clientType)
        Task { @MainActor in
            if let event {
                if self.identity() != nil { destination = event } else { pending = event }
            }
            complete()
        }
    }
}
final class ChatAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application:UIApplication,didRegisterForRemoteNotificationsWithDeviceToken deviceToken:Data) { Task { @MainActor in NativeChatNotifications.shared.received(token:deviceToken) } }
    func application(_ application:UIApplication,didFailToRegisterForRemoteNotificationsWithError error:Error) { Task { @MainActor in NativeChatNotifications.shared.registrationFailed() } }
}
struct ChatNotificationPrompt: View {
    @ObservedObject private var notifications = NativeChatNotifications.shared
    @Environment(\.scenePhase) private var phase
    @State private var busy = false

    var body: some View {
        Button {
            if notifications.denied, let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                UIApplication.shared.open(url)
            } else {
                busy = true
                Task {
                    defer { busy = false }
                    if notifications.registered { await notifications.disable() }
                    else { await notifications.requestPermission() }
                }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: notifications.enabled ? "bell.slash" : "bell.badge")
                Text(L10n.lookup(notifications.error ?? (notifications.denied ? "前往设置，开启新消息提醒" : notifications.enabled ? "关闭消息提醒" : "开启新消息提醒")))
                Spacer()
                if busy { ProgressView() } else { Image(systemName: "chevron.right").font(.caption2) }
            }
            .font(.footnote).foregroundStyle(Color.brandDefault)
            .padding(.horizontal, 14).frame(minHeight: 48)
            .background(Color.bgSecondary, in: RoundedRectangle(cornerRadius: 13))
        }.buttonStyle(.plain).padding(.horizontal, 18).padding(.vertical, 8).disabled(busy)
        .task(id: phase) { if phase == .active { await notifications.refresh() } }
    }
}
