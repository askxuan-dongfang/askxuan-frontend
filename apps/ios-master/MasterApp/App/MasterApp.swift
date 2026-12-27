//
//  MasterApp.swift
//  MasterApp
//
//  问玄东方 P03 法师工作台 App 入口。
//  SwiftUI App，根视图根据登录态切换 LoginView / MainTabView。
//

import SwiftUI

@main
struct MasterApp: App {
    @UIApplicationDelegateAdaptor(ChatAppDelegate.self) private var chatDelegate
    @StateObject private var chatNotifications = NativeChatNotifications.shared
    /// 全局鉴权状态（登录态、JWT、法师身份），通过 environmentObject 注入
    @StateObject private var authStore = AuthStore.shared
    @AppStorage(AppTheme.storageKey) private var themeValue = AppTheme.system.rawValue

    init() {
        NativeChatNotifications.shared.configure { AuthStore.shared.chatIdentity }
        // 配置 APIClient 的 BaseURL
        APIClient.shared.configureBaseURL(AppConfig.baseURL)
        // 配置随主题变化的系统外观
        AppTheme.configureAppearance()
        configureSmokeCredentials()
        // 初始化 OpenIM SDK（App 启动一次）
        if !AppConfig.usingLocalFixture { OpenIMManager.shared.initialize() }
        // 如果已登录且有持久化的 imToken，自动恢复 OpenIM SDK 登录
        // 避免 app 重启后 WS 连接断开导致消息收发失败
        if !AppConfig.usingLocalFixture { restoreOpenIMLoginIfNeeded() }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .id(authStore.sessionID)
                .environmentObject(authStore)
                .appLanguage()
                .preferredColorScheme(AppTheme(rawValue: themeValue)?.colorScheme)
                .appVisualDefaults()
                .tint(Color.brandDefault)
                .task { await chatNotifications.refresh(); await chatNotifications.monitor() }
                .onChange(of: authStore.isLoggedIn) { _,_ in Task { await chatNotifications.refresh() } }
                .fullScreenCover(item: $chatNotifications.destination) { destination in
                    if let who=chatNotifications.identity() {
                        NavigationStack {
                            Group {
                                switch destination.kind {
                                case .chat: ChatView(conversationID: destination.id)
                                case .announcement: NativeAnnouncementList(role: who.role)
                                case .message: MessagesView(initialTab: 0)
                                }
                            }
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button(L10n.text("关闭"), systemImage: "xmark") { chatNotifications.destination = nil }
                                }
                            }
                        }
                        .appVisualDefaults()
                    }
                }
        }
    }

    /// 根视图：根据登录态切换
    @ViewBuilder
    private func RootView() -> some View {
        if let screen = AppConfig.fixtureScreen, authStore.isLoggedIn {
            NavigationStack {
                switch screen {
                case "chat": ChatExperienceView(conversationID: "LOCAL-CHAT", role: "master", accountID: authStore.masterId ?? "")
                case "announcements": NativeAnnouncementList(role: "master")
                case "earnings": EarningsView()
                case "pricing": PricingView()
                case "content": MediaStudioView()
                case "booking": BookingDetailView(bookingId: "1")
                case "history": EarningsHistoryView()
                case "messages": MessagesView()
                case "settings": SettingsView()
                case "calendar": CalendarView()
                case "bookings": BookingsView()
                case "reviews": ReviewsView()
                case "blessings": BlessingTasksView()
                case "blessing": BlessingTaskDetailView(taskId: 1)
                case "services": ServiceTagsView()
                default: MainTabView()
                }
            }
        } else if let id=JourneyHost.smokeBooking {
            NavigationStack { JourneyDetailView(bookingId:id) }
        } else if authStore.isLoggedIn && authStore.isApplicant {
            MasterOnboardingView().environmentObject(authStore)
        } else if authStore.isLoggedIn {
            MainTabView()
        } else {
            NavigationStack {
                LoginView()
            }
        }
    }

    private func configureSmokeCredentials() {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let accessToken = value(after: "--smoke-token", in: args), !accessToken.isEmpty else {
            return
        }
        AuthStore.shared.didLogin(
            token: accessToken,
            refreshToken: value(after: "--smoke-refresh-token", in: args),
            imToken: value(after: "--smoke-im-token", in: args) ?? AuthStore.shared.imToken
        )
        #endif
    }

    private func value(after key: String, in args: [String]) -> String? {
        guard let index = args.firstIndex(of: key), index + 1 < args.count else {
            return nil
        }
        return args[index + 1]
    }

    /// app 重启后自动恢复 OpenIM SDK 登录（如有持久化的 imToken）
    /// 大师端 OpenIM userID 约定为 "m_" + masterId
    private func restoreOpenIMLoginIfNeeded() {
        guard AuthStore.shared.isLoggedIn,
              let imToken = AuthStore.shared.imToken, !imToken.isEmpty,
              let masterID = AuthStore.shared.masterId, !masterID.isEmpty else {
            return
        }
        let openimUserID = "m_" + masterID
        OpenIMManager.shared.login(userID: openimUserID, token: imToken) { success, error in
            if success {
                print("✅ OpenIM 登录恢复成功")
            } else {
                print("⚠️ OpenIM 登录恢复失败: \(error?.localizedDescription ?? "")，需重新登录")
            }
        }
    }
}

extension AuthStore {
    var chatIdentity: ChatNotificationIdentity? {
        guard isLoggedIn, !isApplicant, let token, let masterId, let userId else { return nil }
        return ChatNotificationIdentity(role: "master", accountID: masterId, userID: userId, token: token, nickname: nickname ?? "")
    }
}
