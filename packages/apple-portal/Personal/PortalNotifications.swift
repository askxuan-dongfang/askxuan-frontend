import Foundation

enum PortalNotificationBridge {
    /// Only server-supported destinations are interpreted. A payload cannot
    /// select another app, origin, or arbitrary in-app link.
    struct Delivery: Sendable {
        let conversation: String?
        let kind: String?
        let audience: String?

        init(_ info: [AnyHashable: Any]) {
            conversation = info["conversationId"] as? String
            kind = info["kind"] as? String
            audience = info["audience"] as? String
        }

        func destination(home: URL) -> URL? {
            let master = home.lastPathComponent == "m"
            if let audience, audience != (master ? "master" : "customer") { return nil }
            if let conversation {
                let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
                guard (1...64).contains(conversation.utf8.count),
                      conversation.rangeOfCharacter(from: allowed.inverted) == nil else { return nil }
                return home.appendingPathComponent("chats").appendingPathComponent(conversation)
            }
            switch kind {
            case "announcement": return home.appendingPathComponent("announcements")
            case "message":
                if master { return home.appendingPathComponent("chats").appending(queryItems: [.init(name: "tab", value: "notice")]) }
                return home.appendingPathComponent("messages")
            default: return nil
            }
        }
    }

    static let script = #"""
    (() => {
      const portal = window.webkit?.messageHandlers?.portal;
      const role = location.pathname.startsWith('/m/') || location.pathname === '/m' ? 'master' : 'customer';
      const preference = 'askxuan-ios-notification-owner';
      const send = info => portal.postMessage({ type:'notifications', epoch, ...info });
      let owner, epoch = Date.now(), cleanup, boundDevice;
      function account() {
        let state;
        try { state = JSON.parse(localStorage.getItem('h5-auth'))?.state; }
        catch { return ''; }
        if (state?.role !== role || !state.userId || state.masterApplicant ||
            (role === 'master' && !state.masterId) || !localStorage.getItem('h5_token')) return '';
        return role + ':' + state.userId;
      }

      // Authentication stays in the web process. A scoped, one-shot DELETE
      // can still run after React has already removed the outgoing session.
      function request(method, body) {
        return new Request('/api/v1/messages/device-token', {
          method, mode: 'same-origin', redirect: 'error', keepalive: method === 'DELETE',
          headers: { 'Content-Type':'application/json', Authorization:'Bearer ' + localStorage.getItem('h5_token') },
          body: JSON.stringify(body)
        });
      }

      function sync() {
        const next = account();
        if (next !== owner) {
          if (cleanup) void fetch(cleanup).catch(() => {});
          cleanup = boundDevice = undefined;
          owner = next;
          epoch++;
          const previous = localStorage.getItem(preference);
          const enabled = !!owner && previous === owner;
          if (previous && !enabled) localStorage.removeItem(preference);
          send({ signedIn:!!owner, enabled, detached:!!previous && !enabled });
        }
        const tools = document.querySelector('.notice-tools');
        if (!tools) return;
        const native = tools.querySelector('[data-ios-alerts]');
        const hint = tools.querySelector('.notice-tools-status');
        if (!owner) {
          native?.remove();
          if (hint) hint.hidden = false;
          return;
        }
        if (!native && tools.querySelector('button')) return;
        const label = document.documentElement.lang === 'en' ? 'Message alerts' : '消息提醒';
        const button = native || document.createElement('button');
        if (button.textContent !== label) button.textContent = label;
        if (hint) hint.hidden = true;
        if (!native) {
          button.dataset.iosAlerts = '';
          button.className = 'btn-outline';
          button.type = 'button';
          button.onclick = event => { if (event.isTrusted) send({ tools:true }); };
          tools.append(button);
        }
      }

      window.askXuanNotifications = {
        sync,
        async update(id, details) {
          sync();
          if (!owner || id !== epoch) return false;
          const userId = owner.split(':')[1];
          const remove = request('DELETE', {userId, deviceToken:details.deviceToken});
          const operation = details.enable
            ? request('POST', { userId, clientType:role, platform:'ios', bundleId:details.bundleId,
                appVersion:details.appVersion, environment:details.environment, deviceToken:details.deviceToken })
            : remove;
          const response = await fetch(operation, { signal: AbortSignal.timeout(15000) });
          if (!response.ok || (await response.json()).code !== 0) return false;
          sync();
          if (id !== epoch) {
            if (details.enable) void fetch(remove).catch(() => {});
            return false;
          }
          if (details.enable) {
            boundDevice = { userId, deviceToken:details.deviceToken };
            cleanup = remove;
            localStorage.setItem(preference, owner);
          } else {
            cleanup = boundDevice = undefined;
            localStorage.removeItem(preference);
          }
          return true;
        }
      };
      new MutationObserver(sync).observe(document.body, { subtree:true, childList:true });
      window.addEventListener('h5-session-refreshed', () => {
        sync();
        if (boundDevice) cleanup = request('DELETE', boundDevice);
      });
      window.addEventListener('storage', sync);
      window.addEventListener('pageshow', sync);
      sync();
    })();
    """#
}

#if os(iOS)
import SwiftUI
import UserNotifications
import WebKit

@MainActor
final class PortalNotifications: NSObject, UIApplicationDelegate, ObservableObject, UNUserNotificationCenterDelegate {
    static let script = PortalNotificationBridge.script
    enum Status {
        case guest, off, working, on, denied, retryOn, retryOff
    }
    @Published private(set) var status: Status = .guest
    private weak var session: PortalSession?
    private var epoch = 0
    private var pendingDelivery: PortalNotificationBridge.Delivery?
    private var deviceToken: String?
    private let center = UNUserNotificationCenter.current()

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        center.delegate = self
        return true
    }

    func attach(to session: PortalSession) {
        guard session.role.isPersonal else { return }
        self.session = session
    }

    func receive(_ payload: [String: Any]) {
        guard let id = payload["epoch"] as? Int else { return }
        if payload["tools"] as? Bool == true {
            if id == epoch && status != .guest { session?.presentTools() }
            return
        }
        guard let signedIn = payload["signedIn"] as? Bool else { return }
        epoch = id
        if payload["detached"] as? Bool == true || (!signedIn && deviceToken != nil) { disconnect() }
        guard signedIn else {
            pendingDelivery = nil
            status = .guest
            return
        }
        status = .off
        if let pendingDelivery { open(pendingDelivery) }
        let enabled = payload["enabled"] as? Bool == true
        Task { await refresh(id, enabled: enabled, prompt: false) }
    }

    private func refresh(_ id: Int, enabled: Bool, prompt: Bool) async {
        let permission = await center.notificationSettings().authorizationStatus
        guard epoch == id, status != .guest else { return }
        if permission == .denied { status = .denied; return }
        guard enabled else { return }
        if permission == .notDetermined {
            guard prompt else { return }
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                guard epoch == id else { return }
                if !granted { status = .denied; return }
            } catch {
                if epoch == id { status = .retryOn }
                return
            }
        }
        status = .working
        UIApplication.shared.registerForRemoteNotifications()
    }

    func checkSettings() async {
        guard status == .denied else { return }
        let permission = await center.notificationSettings().authorizationStatus
        guard status == .denied, permission != .denied else { return }
        status = .off
    }

    func toggle() async {
        switch status {
        case .off, .retryOn:
            status = .working
            await refresh(epoch, enabled: true, prompt: true)
        case .on, .retryOff:
            status = .working
            await update(enable: false)
        case .denied:
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                await UIApplication.shared.open(url)
            }
        case .guest, .working: break
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        guard status == .working || status == .on else { return }
        deviceToken = token.map { String(format: "%02x", $0) }.joined()
        Task { await update(enable: true) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        if status == .working { status = .retryOn }
    }

    private func update(enable: Bool) async {
        guard let session, let url = session.webView.url, session.route.owns(url),
              let deviceToken, let bundle = Bundle.main.bundleIdentifier else {
            if status != .guest { status = enable ? .retryOn : .retryOff }
            return
        }
        #if DEBUG
        let environment = "sandbox"
        #else
        let environment = "production"
        #endif
        let id = epoch
        let details: [String: Any] = [
            "enable": enable, "deviceToken": deviceToken, "bundleId": bundle, "environment": environment,
            "appVersion": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        ]
        let success = try? await session.webView.callAsyncJavaScript(
            "return await window.askXuanNotifications?.update(id, details)",
            arguments: ["id": id, "details": details], in: nil, contentWorld: .page
        ) as? Bool
        guard epoch == id else { return }
        guard success == true else { status = enable ? .retryOn : .retryOff; return }
        if !enable { disconnect() }
        status = enable ? .on : .off
    }

    private func disconnect() {
        UIApplication.shared.unregisterForRemoteNotifications()
        center.removeAllDeliveredNotifications()
        deviceToken = nil
    }

    private func open(_ delivery: PortalNotificationBridge.Delivery) {
        if epoch == 0 { pendingDelivery = delivery; return }
        guard let session, status != .guest else { return }
        pendingDelivery = nil
        guard let target = delivery.destination(home: session.route.home),
              session.route.owns(target), session.webView.url != target else { return }
        session.showingTools = false
        session.open(target)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        let delivery = PortalNotificationBridge.Delivery(notification.request.content.userInfo)
        Task { @MainActor in
            guard let session, status == .on || status == .retryOff,
                  let target = delivery.destination(home: session.route.home) else { done([]); return }
            if delivery.conversation == nil {
                // NotificationPopup already presents the announcement/inbox entry in the foreground.
                session.run("navigator.serviceWorker?.dispatchEvent(new MessageEvent('message',{data:'askxuan:notifications'}))")
                done([])
            } else {
                done(session.webView.url?.path == target.path ? [] : [.banner, .sound])
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler done: @escaping () -> Void) {
        let delivery = PortalNotificationBridge.Delivery(response.notification.request.content.userInfo)
        Task { @MainActor in
            open(delivery)
            done()
        }
    }

    var title: String {
        guard let session else { return "" }
        switch status {
        case .guest: return ""
        case .off: return session.text("开启消息提醒", "開啟消息提醒", "Enable message alerts")
        case .on: return session.text("关闭消息提醒", "關閉消息提醒", "Disable message alerts")
        case .denied: return session.text("在系统设置中允许通知", "在系統設定中允許通知", "Allow notifications in Settings")
        case .working: return session.text("正在连接…", "正在連線…", "Connecting…")
        case .retryOn: return session.text("提醒未开启，点此重试", "提醒未開啟，點此重試", "Retry enabling alerts")
        case .retryOff: return session.text("提醒未关闭，点此重试", "提醒未關閉，點此重試", "Retry disabling alerts")
        }
    }
}

struct PortalNotificationButton: View {
    @ObservedObject var notifications: PortalNotifications
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if notifications.status != .guest {
            Button {
                Task { await notifications.toggle() }
            } label: {
                Label(notifications.title, systemImage: notifications.status == .on ? "bell.slash" : "bell.badge")
            }
            .disabled(notifications.status == .working)
            .task(id: scenePhase) {
                if scenePhase == .active { await notifications.checkSettings() }
            }
        }
    }
}
#endif
