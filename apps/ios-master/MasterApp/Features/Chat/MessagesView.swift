//
//  MessagesView.swift
//  MasterApp
//
//  消息列表（页面 9）。
//  GET admin/messages/master（master-scoped from JWT）
//  PUT  admin/messages/master/:id/read
//
//  通知列表来源于 message-service，咨询列表来源于 booking-service 的付费咨询与预约（真实 API）。
//  OpenIM 负责咨询消息实时到达，站内通知通过 WebSocketManager 的 HTTP 轮询刷新。
//

import SwiftUI
import Combine

@MainActor
final class MessagesViewModel: ObservableObject {
    @Published var messages: [MasterMessage] = []
    @Published var chats: [MasterBookingChatConversation] = []
    @Published var chatHasMore=false
    @Published var chatLoading=false
    private var chatPage=1
    private var chatQuery=""
    private var unreadOnly = false
    private var chatEpoch=0
    @Published var filter = -1 {
        didSet {
            guard filter != oldValue else { return }
            noticeEpoch += 1
            messages = []
            page = 0
            errorMessage = nil
            hasMore = false
        }
    }
    @Published var chatError: String?
    private var noticeEpoch = 0
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil
    @Published var unreadCount: Int = 0
    @Published var connectionState: WebSocketManager.ConnectionState = .disconnected

    let socketManager: WebSocketManager
    private let apiClient: APIClient
    private var page = 0
    private let size: Int = 20
    @Published private(set) var hasMore: Bool = true

    init(apiClient: APIClient = .shared) {
        self.apiClient = apiClient
        self.socketManager = WebSocketManager(apiClient: apiClient)

        // 同步轮询管理器的状态 / 未读数到本 VM
        socketManager.$connectionState.assign(to: &$connectionState)
        socketManager.$unreadCount.assign(to: &$unreadCount)

        // 轮询到新数据时刷新消息列表
        socketManager.onDataRefresh = { [weak self] in
            guard let self else { return }
            if !self.isLoading && self.page <= 1 { await self.load() }
            if !self.chatLoading { await self.loadChats() }
        }
    }

    func load(reset: Bool = true) async {
        guard reset || (hasMore && !isLoading) else { return }
        let requested = reset ? 1 : page + 1
        noticeEpoch += 1
        let epoch = noticeEpoch
        isLoading = true
        errorMessage = nil
        defer { if noticeEpoch == epoch { isLoading = false } }
        do {
            let result: MessageListResponse = try await apiClient.request(
                .masterMessages(isRead: filter, page: requested, size: size))
            guard epoch == noticeEpoch, !Task.isCancelled else { return }
            var merged = reset ? [] : messages
            var seen = Set(merged.map(\.id))
            merged.append(contentsOf: result.list.filter { seen.insert($0.id).inserted })
            messages = merged
            page = requested
            hasMore = !result.list.isEmpty && requested * size < result.total
        } catch {
            if epoch == noticeEpoch && !Task.isCancelled { errorMessage = error.localizedDescription }
        }
    }

    func loadChats(more: Bool = false) async {
        guard !more || (chatHasMore && !chatLoading) else { return }
        chatEpoch += 1
        let epoch = chatEpoch
        chatLoading = true
        defer { if epoch == chatEpoch { chatLoading = false } }
        do {
            var list: [MasterBookingChatConversation] = []
            var total: Int64 = 0
            var lastPage = 1
            for page in 1...(chatPage + (more ? 1 : 0)) {
                let response: MasterBookingChatListResponse = try await ChatNativeAPI.conversations(
                    page: page, query: chatQuery, unreadOnly: unreadOnly)
                guard epoch == chatEpoch, !Task.isCancelled else { return }
                lastPage = page
                list += response.list
                total = response.total
                if list.count >= total || response.list.isEmpty { break }
            }
            var seen = Set<String>()
            chats = list.filter { seen.insert($0.id).inserted }
            chatPage = lastPage
            chatHasMore = lastPage * 30 < total
            chatError = nil
        } catch {
            if epoch == chatEpoch && !Task.isCancelled { chatError = error.localizedDescription }
        }
    }

    func searchChats(_ query: String, unread: Bool) async {
        if chatQuery != query || unreadOnly != unread {
            chatPage = 1
            chats = []
            chatHasMore = false
            chatError = nil
        }
        unreadOnly = unread
        chatQuery = query
        await loadChats()
    }

    func markRead(_ message: MasterMessage) async {
        guard message.isRead == 0 else { return }
        do {
            let result: MessageReadResponse = try await apiClient.request(.masterMessageRead(id: message.id))
            guard result.id == message.id && result.isRead == 1 else { return }
            if filter == 0 {
                unreadCount = max(0, unreadCount - 1)
                await load()
                return
            }
            if let idx = messages.firstIndex(where: { $0.id == message.id }) {
                let m = messages[idx]
                messages[idx] = MasterMessage(id: m.id, userId: m.userId, title: m.title,
                                              content: m.content, bizType: m.bizType, bizId: m.bizId,
                                              isRead: 1, createdAt: m.createdAt)
                unreadCount = max(0, unreadCount - 1)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct MessagesView: View {
    @State private var chatSearch=""
    @State private var unreadOnly = false
    private let isPresentation: Bool
    init(initialTab: Int? = nil) {
        self.isPresentation = initialTab != nil
        if let initialTab { _selectedTab = State(initialValue: initialTab) }
    }
    @ObservedObject private var chatNotifications=NativeChatNotifications.shared
    @StateObject private var viewModel = MessagesViewModel()
    @State private var selectedTab: Int = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "--smoke-message-tab"), index + 1 < args.count,
           let tab = Int(args[index + 1]), (0...1).contains(tab) {
            return tab
        }
        #endif
        return 1
    }() // 0=通知, 1=咨询

    var body: some View {
        VStack(spacing: 0) {
            subTabs
            if selectedTab == 0 {
                noticeList
            } else {
                chatList
            }
        }
        .background(Color.bgPrimary)
        .toolbar(isPresentation ? .visible : .hidden, for: .navigationBar)
        .onAppear { viewModel.socketManager.connect() }
        .onDisappear { viewModel.socketManager.disconnect() }
        .task(id: viewModel.filter) { await viewModel.load() }
        .refreshable {
            await viewModel.load()
            await viewModel.loadChats()
        }
    }

    // MARK: - 子 Tab

    private var subTabs: some View {
        HStack(spacing: 0) {
            subTabItem(title: L10n.text("通知"), index: 0, badge: viewModel.unreadCount)
            subTabItem(title: L10n.text("咨询"), index: 1, badge: chatNotifications.chatUnread)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.borderDefault)
                .frame(height: 1)
        }
    }

    private func subTabItem(title: String, index: Int, badge: Int) -> some View {
        let isSelected = selectedTab == index
        return Button {
            AppMotion.perform { selectedTab = index }
        } label: {
            VStack(spacing: 0) {
            HStack(spacing: 5) {
                Text(L10n.lookup(title))
                    .font(AppTypography.body.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .textPrimary : .textTertiary)
                if badge > 0 {
                    Text("\(badge)")
                        .font(AppTypography.micro.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(minWidth: 16, minHeight: 16)
                        .padding(.horizontal, 4)
                        .background(Color.brandDefault)
                        .clipShape(Capsule())
                }
            }
            .padding(.vertical, 14)
            Rectangle()
                .fill(isSelected ? Color.brandDefault : Color.clear)
                .frame(width: 24, height: 3)
                .cornerRadius(2)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        }
        .buttonStyle(CardPressButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - 通知列表（真实数据）

    private var noticeList: some View {
        ScrollView {
            VStack(spacing: 0) {
                ChatNotificationPrompt()
                HStack {
                    NavigationLink { NativeAnnouncementList(role: "master") } label: {
                        Label(L10n.text("系统公告"), systemImage: "megaphone")
                    }
                    Spacer()
                    Picker(L10n.text("筛选通知"), selection: $viewModel.filter) {
                        Text(L10n.text("全部")).tag(-1)
                        Text(L10n.text("未读")).tag(0)
                        Text(L10n.text("已读")).tag(1)
                    }.pickerStyle(.menu)
                }.padding(.horizontal, 20)
                if let error = viewModel.errorMessage {
                    Text(L10n.lookup(error)).font(.caption).foregroundStyle(Color.stateError)
                    Button(L10n.text("重试")) { Task { await viewModel.load(reset: viewModel.messages.isEmpty) } }
                        .frame(minHeight: 44)
                }
                if viewModel.isLoading { ProgressView(L10n.text("加载通知…")).padding() }
                if viewModel.messages.isEmpty && !viewModel.isLoading && viewModel.errorMessage == nil {
                    EmptyState(icon: "bell.slash",
                               title: L10n.text("暂无通知"),
                               message: L10n.text("暂无站内消息"))
                        .padding(.top, 60)
                } else {
                    ForEach(viewModel.messages) { message in
                        Button { Task { await viewModel.markRead(message) } } label: { noticeItem(message) }
                            .buttonStyle(.plain)
                    }
                    if viewModel.hasMore && !viewModel.isLoading && viewModel.errorMessage == nil {
                        Button(L10n.text("加载更多")) { Task { await viewModel.load(reset: false) } }
                            .frame(minHeight: 44)
                    }
                }
            }
            .padding(.bottom, 70)
        }
        .softScrollEdge(.bottom)
    }

    private func noticeItem(_ m: MasterMessage) -> some View {
        let meta = bizMeta(m.bizType)
        return HStack(alignment: .top, spacing: 12) {
            // 图标
            Image(systemName: meta.icon)
                .font(.system(size: 18))
                .foregroundStyle(meta.color)
                .frame(width: 40, height: 40)
                .background(Color.bgTertiary)
                .cornerRadius(AppRadius.md)

            // 内容
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(L10n.lookup(m.title))
                        .font(AppTypography.body.weight(.medium))
                        .foregroundStyle(.textPrimary)
                    Spacer()
                    if m.isRead == 0 {
                        Circle()
                            .fill(Color.brandDefault)
                            .frame(width: 8, height: 8)
                    }
                    Text(L10n.lookup(DFDateFormatter.friendly(m.createdAt)))
                        .font(.micro)
                        .foregroundStyle(.textTertiary)
                }
                Text(m.content)
                    .font(AppTypography.caption)
                    .foregroundStyle(.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.vertical, 14)
        .background(Color.bgSecondary)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.borderDefault)
                .frame(height: 1)
                .padding(.leading, 52)
        }
    }

    // MARK: - 已付费预约会话

    private var chatList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ChatNotificationPrompt()
                HStack {
                    Image(systemName: "magnifyingglass")
                    TextField(L10n.text("搜索姓名、服务或消息"), text: $chatSearch)
                    Button(L10n.text("未读")) { unreadOnly.toggle() }
                        .buttonStyle(.bordered).tint(unreadOnly ? Color.brandDefault : Color.textSecondary)
                        .accessibilityAddTraits(unreadOnly ? .isSelected : [])
                }
                .font(AppTypography.body)
                .padding(13)
                .background(Color.bgTertiary, in: RoundedRectangle(cornerRadius: AppRadius.md))
                .overlay { RoundedRectangle(cornerRadius: AppRadius.md).strokeBorder(Color.borderDefault).allowsHitTesting(false) }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                if viewModel.chatLoading && viewModel.chats.isEmpty { ProgressView().padding() }
                if viewModel.chats.isEmpty && !viewModel.chatLoading && viewModel.chatError == nil {
                    EmptyState(icon: "bubble.left.slash",
                               title: L10n.text("暂无咨询"),
                               message: chatSearch.isEmpty && !unreadOnly ? L10n.text("信众购买即时咨询或完成预约支付后，对话会显示在这里") : L10n.text("没有符合筛选条件的会话"))
                        .padding(.top, 60)
                } else {
                    ForEach(viewModel.chats) { conversation in
                        NavigationLink {
                            ChatView(conversation: conversation)
                        } label: {
                            chatItem(conversation)
                        }
                        .buttonStyle(CardPressButtonStyle())
                    }
                }
            }
            .padding(.bottom, 70)
            if viewModel.chatHasMore {Button(L10n.lookup(viewModel.chatLoading ? L10n.text("加载中…") : L10n.text("加载更多会话"))){Task{await viewModel.loadChats(more: true)}}.disabled(viewModel.chatLoading).padding()}
            if let error=viewModel.chatError {VStack{Text(L10n.lookup(error)).font(.caption);Button(L10n.text("重试")){Task{await viewModel.loadChats()}}}.padding()}
        }
        .softScrollEdge(.bottom)
        .task(id:chatSearch + String(unreadOnly)){try? await Task.sleep(for:.milliseconds(300));guard !Task.isCancelled else{return};await viewModel.searchChats(chatSearch,unread:unreadOnly)}
    }

    private func chatItem(_ conversation: MasterBookingChatConversation) -> some View {
        HStack(spacing: 12) {
            // 头像
            AsyncImage(url: MasterMedia.url(conversation.peerAvatar, base: AppConfig.baseURL)) { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
                else { Image(systemName: "person.fill").font(.system(size: 18)).foregroundStyle(.textTertiary) }
            }
                .accessibilityHidden(true)
                .frame(width: 40, height: 40)
                .background(Color.bgTertiary)
                .clipShape(Circle())

            // 内容
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(L10n.lookup(conversation.peerName))
                        .font(AppTypography.body.weight(.medium))
                        .foregroundStyle(.textPrimary)
                    Spacer()
                    Text(L10n.lookup(DFDateFormatter.friendly(conversation.lastMessageAt)))
                        .font(.micro)
                        .foregroundStyle(.textTertiary)
                }
                if !conversation.serviceName.isEmpty || !conversation.canChat {
                    Text([conversation.serviceName, conversation.canChat ? "" : L10n.text("已结束")].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(AppTypography.caption).foregroundStyle(.textSecondary)
                }
                Text(verbatim: conversation.lastMessage)
                    .font(AppTypography.caption)
                    .foregroundStyle(.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if conversation.unreadCount>0 {Text(L10n.lookup(conversation.unreadCount>99 ? "99+" : String(conversation.unreadCount))).font(AppTypography.micro).foregroundStyle(.white).padding(5).background(Color.brandDefault,in:Capsule())}
            Image(systemName: "chevron.right")
                .font(AppTypography.caption)
                .foregroundStyle(.textTertiary)
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.vertical, 14)
        .background(Color.bgSecondary)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.borderDefault)
                .frame(height: 1)
                .padding(.leading, 52)
        }
    }

    // MARK: - 业务类型 → 图标 / 颜色

    private func bizMeta(_ bizType: String) -> (icon: String, color: Color) {
        switch bizType {
        case "booking":  return ("calendar", .brandDefault)
        case "system":   return ("info.circle", .accentDefault)
        case "consult":  return ("message", .stateSuccess)
        case "income":   return ("yensign", .stateWarning)
        case "audit":    return ("checkmark.shield", .accentLight)
        default:         return ("bell", .textTertiary)
        }
    }
}

#Preview {
    NavigationStack {
        MessagesView()
    }
    .preferredColorScheme(.dark)
}
