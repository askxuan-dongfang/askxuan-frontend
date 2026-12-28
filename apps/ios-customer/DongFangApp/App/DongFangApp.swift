//
//  DongFangApp.swift
//  DongFangApp
//
//  问玄东方 C端 App 入口。SwiftUI App，根视图为 MainTabView。
//  Token 从 AuthStore（Keychain）读取并注入到 APIClient。
//

import SwiftUI

@main
struct DongFangApp: App {
    @UIApplicationDelegateAdaptor(ChatAppDelegate.self) private var chatDelegate
    @StateObject private var chatNotifications = NativeChatNotifications.shared
    @StateObject private var authStore = AuthStore.shared
    @AppStorage(AppTheme.storageKey) private var themeValue = AppTheme.system.rawValue

    init() {
        NativeChatNotifications.shared.configure {
            let a=AuthStore.shared
            guard a.isLoggedIn,let token=a.accessToken else{return nil}
            return ChatNotificationIdentity(role:"customer",accountID:a.userId,userID:a.userId,token:token,nickname:a.nickname)
        }
        APIClient.shared.configureBaseURL(AppConfig.baseURL)
        APIClient.shared.tokenProvider = {
            KeychainHelper.readString(service: AppConfig.keychainService, key: AppConfig.tokenKey)
        }
        AppTheme.configureAppearance()
        configureSmokeCredentials()
        // 初始化 OpenIM SDK（App 启动一次）
        if !AppConfig.usingLocalFixture { OpenIMManager.shared.initialize() }
        // 如果已登录且有持久化的 imToken，自动恢复 OpenIM SDK 登录
        // 避免 app 重启后 WS 连接断开导致消息发送失败
        if !AppConfig.usingLocalFixture { restoreOpenIMLoginIfNeeded() }
    }

    private struct PaymentReturn: Identifiable { let id: String }
    @State private var payment: PaymentReturn?
    @State private var garden: ShifangLink?
    @State private var linkedPage: CustomerNativeLink?

    var body: some Scene {
        WindowGroup {
            Group {
                if let screen = AppConfig.fixtureScreen {
                    NavigationStack {
                        switch screen {
                        case "shifang": ShifangView()
                        case "reading": ShifangView(reading: true)
                        case "tour":
                            if let map = ShifangMaps.data?.tours.first, let archive = ShifangArchive.bundled {
                                ShifangTour(map: map, places: archive.directory.places.filter { $0.site == map.site }, room: ShifangRoom()) { _ in }
                            }
                        #if DEBUG
                        case "collection": ShifangCollection(region: "")
                        case "wardrobe":
                            if let map = ShifangMaps.data?.tours.first {
                                ShifangWardrobe(map: map, room: ShifangRoom())
                            }
                        case let code where AiChart.studios.contains(where: { $0.0 == code }):
                            AiChartStudio(code: code, title: AiChart.studios.first(where: { $0.0 == code })?.1 ?? code, skill: nil) { _ in }
                        #endif
                        case "chat": ChatExperienceView(conversationID: "LOCAL-CHAT", role: "customer", accountID: authStore.userId)
                        case "announcements": NativeAnnouncementList(role: "customer")
                        default: MainTabView()
                        }
                    }
                } else if nativeDiyPreview {
                    NavigationStack { DiyDesignView() }
                } else if nativeParityPreview {
                    NavigationStack { CreatorWalletView() }
                } else if let id=JourneyHost.smokeBooking {
                    NavigationStack { JourneyDetailView(bookingId:id) }
                } else if authStore.promptNickname {
                    NavigationStack { ProfileCompletionView { authStore.promptNickname = false } }
                } else if authStore.requiresLogin {
                    NavigationStack { LoginView() }
                } else {
                    MainTabView()
                }
            }
            .id(authStore.navigationID)
            .appLanguage()
                .preferredColorScheme(AppTheme(rawValue: themeValue)?.colorScheme)
                .appVisualDefaults()
                .task { await chatNotifications.refresh(); await chatNotifications.monitor() }
                .onChange(of: authStore.isLoggedIn) { _,_ in Task { await chatNotifications.refresh() } }
                .onOpenURL { url in
                    guard url.scheme == "askxuan-customer", url.host == "open" else { return }
                    if let link = ShifangLink(url) { garden = link; return }
                    if let link = CustomerNativeLink(url) { linkedPage = link; return }
                    guard ["/c/payments/return", "/c/payment-return"].contains(url.path),
                          let number = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "payment" })?.value,
                          !number.isEmpty, number.count <= 100,
                          number.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return }
                    NotificationCenter.default.post(name: Notification.Name("AskXuanPaymentReturn"), object: url)
                    payment = PaymentReturn(id: number)
                }
                .sheet(item: $linkedPage) { link in
                    NavigationStack {
                        NativeDiscoveryDestination(route: link.route)
                            .id(link.id)
                            .navigationDestination(for: AuthRoute.self) { _ in LoginView() }
                            .navigationDestination(for: AiNativeRoute.self) { page in
                                switch page {
                                case .topic(let code): AiReportTopicEntry(code: code)
                                case .example(let code):
                                    if let example = AiReportCatalog.examples.first(where: { $0.code == code }) {
                                        AiReportExampleView(example: example)
                                    }
                                case .report(let id): AiReportWorkspace(reportID: id).requireAuth(title: L10n.text("登录后查看报告"))
                                }
                            }
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button(L10n.text("完成")) { linkedPage = nil }
                                }
                            }
                    }.appVisualDefaults().presentationDragIndicator(.visible)
                }
                .sheet(item: $garden) { link in
                    NavigationStack {
                        ShifangView(reading: link.reading, link: link).id(link.id).toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(L10n.text("完成")) { garden = nil }
                            }
                        }
                    }
                }
                .sheet(item: $payment) { info in
                    NavigationStack {
                        NativePaymentResult(paymentNo: info.id).toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(L10n.text("完成")) { payment = nil }
                            }
                        }
                    }
                }
                .fullScreenCover(item: $chatNotifications.destination) { destination in
                    if let who=chatNotifications.identity() {
                        NavigationStack {
                            Group {
                                switch destination.kind {
                                case .chat: ChatExperienceView(conversationID: destination.id, role: who.role, accountID: who.accountID)
                                case .announcement: NativeAnnouncementList(role: who.role)
                                case .message: NativeMessageCenterView()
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
                .tint(Color.brandDefault)
                // Presentations created above share the same signed-in account as the tab hierarchy.
                .environmentObject(authStore)
        }
    }

    private var nativeDiyPreview: Bool {
        #if DEBUG
        return ["localhost", "127.0.0.1"].contains(AppConfig.baseURL.host ?? "") && ProcessInfo.processInfo.arguments.contains("--parity-diy-studio")
        #else
        return false
        #endif
    }

    private var nativeParityPreview: Bool {
        #if DEBUG
        return ["localhost", "127.0.0.1"].contains(AppConfig.baseURL.host ?? "") && ProcessInfo.processInfo.arguments.contains("--parity-creator-wallet")
        #else
        return false
        #endif
    }

    private func configureSmokeCredentials() {
        #if DEBUG
        #if targetEnvironment(simulator)
        if AppConfig.baseURL.absoluteString == "http://127.0.0.1:28080/api/v1",
           ProcessInfo.processInfo.environment["ASKXUAN_LOCAL_INTERACTIVE"] == "1" {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("flow-login.json")
            guard let data = try? Data(contentsOf: file) else { return }
            defer { try? FileManager.default.removeItem(at: file) }
            guard let login = try? JSONDecoder().decode(LoginResponse.self, from: data),
                  !login.accessToken.isEmpty, let id = login.userInfo?.userId, id > 0 else { return }
            AuthStore.shared.didLogin(accessToken: login.accessToken, refreshToken: login.refreshToken,
                                      userId: String(id), nickname: login.userInfo?.nickname, avatar: nil, mobile: nil)
            return
        }
        #endif
        let args = ProcessInfo.processInfo.arguments
        guard let accessToken = value(after: "--smoke-token", in: args), !accessToken.isEmpty else {
            return
        }
        AuthStore.shared.didLogin(
            accessToken: accessToken,
            refreshToken: value(after: "--smoke-refresh-token", in: args),
            userId: value(after: "--smoke-user-id", in: args) ?? AppConfig.defaultUserId,
            nickname: value(after: "--smoke-nickname", in: args) ?? "问玄用户",
            avatar: nil,
            mobile: value(after: "--smoke-mobile", in: args),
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

    /// Restore chat with a fresh server-issued token; an expired IM token must not sign out the app.
    private func restoreOpenIMLoginIfNeeded() {
        guard AuthStore.shared.isLoggedIn, AuthStore.shared.userId != AppConfig.defaultUserId else { return }
        Task { @MainActor in
            let auth = AuthStore.shared
            let sessionID = auth.sessionID
            let userID = auth.userId
            do {
                let response: IMTokenResponse = try await APIClient.shared.request(.authIMToken)
                guard auth.isLoggedIn, auth.sessionID == sessionID, auth.userId == userID, !response.imToken.isEmpty else { return }
                auth.updateIMToken(response.imToken)
                OpenIMManager.shared.login(userID: "u_" + userID, token: response.imToken) { _, _ in }
            } catch {
                // Keep the business session intact. Chat can retry on its own connection lifecycle.
            }
        }
    }
}
