//
//  AiDivinationView.swift
//  DongFangApp
//
//  AI 问事直接对话页：历史抽屉、新建会话、异步状态轮询和失败重试。
//

import SwiftUI
import PhotosUI
import UIKit

struct AiSkillOption: Decodable, Identifiable {
    let value: String
    let label: String
    var description: String? = nil
    var id: String { value }
}

struct AiFieldCondition: Decodable { let key: String; let value: String }

struct AiSkillField: Decodable, Identifiable {
    let key: String
    let label: String
    let type: String
    let required: Bool
    let placeholder: String?
    let options: [AiSkillOption]?
    var helpText: String? = nil
    var defaultValue: String? = nil
    var visibleWhen: AiFieldCondition? = nil
    var requiredWhen: AiFieldCondition? = nil
    var validation: String? = nil
    var min: Double? = nil
    var max: Double? = nil
    var id: String { key }
    func visible(in inputs: [String: String]) -> Bool { visibleWhen.map { inputs[$0.key] == $0.value } ?? true }
    func needed(in inputs: [String: String]) -> Bool { required || (requiredWhen.map { inputs[$0.key] == $0.value } ?? false) }
    func lunar(in inputs: [String: String]) -> Bool { (key == "birthDate" || key == "partnerBirthDate") && inputs[key == "partnerBirthDate" ? "partnerCalendarType" : "calendarType"] == "lunar" }
    func valid(in inputs: [String: String]) -> Bool {
        guard visible(in: inputs) else { return true }
        let value = (inputs[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return !needed(in: inputs) }
        if type == "floorplan" { return AiFloorPlan.read(value)?.valid == true }
        if ["divination-numbers", "pair-numbers", "triple-numbers"].contains(validation ?? "") {
            guard value.range(of: #"^[0-9]{1,6}([ ,，、\t]+[0-9]{1,6}){1,2}$"#, options: .regularExpression) != nil else { return false }
            let count = value.split(whereSeparator: { " ,，、\t".contains($0) }).count
            return validation == "pair-numbers" ? count == 2 : validation == "triple-numbers" ? count == 3 : true
        }
        if lunar(in: inputs) { return value.range(of: #"^(19[0-9]{2}|20[0-9]{2}|2100)-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|30)$"#, options: .regularExpression) != nil }
        if ["date", "time", "datetime"].contains(type) {
            let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = TimeZone(secondsFromGMT: 8 * 3600); formatter.isLenient = false
            formatter.dateFormat = type == "date" ? "yyyy-MM-dd" : type == "time" ? "HH:mm" : "yyyy-MM-dd'T'HH:mm"
            guard let date = formatter.date(from: value), formatter.string(from: date) == value else { return false }
            if key == "birthDate" || key == "partnerBirthDate" { let year = Int(value.prefix(4)) ?? 0; return (1900...2100).contains(year) }
        }
        if value.count > 500 { return false }
        if type == "number" {
            guard let number = Double(value), number.isFinite else { return false }
            if let min, number < min { return false }; if let max, number > max { return false }
            if validation == "integer", number.rounded() != number { return false }
        }
        if validation == "pillar" {
            let chars = Array(value); guard chars.count == 2, let a = Array("甲乙丙丁戊己庚辛壬癸").firstIndex(of: chars[0]), let b = Array("子丑寅卯辰巳午未申酉戌亥").firstIndex(of: chars[1]) else { return false }
            return a % 2 == b % 2
        }
        if type == "select" { return options?.contains { $0.value == value } == true }
        return true
    }
}

struct AiSkillInputSchema: Decodable { let fields: [AiSkillField] }

struct AiSkill: Decodable, Identifiable {
    let id: Int64
    let code: String
    let category: String
    let name: String
    let version: String
    let description: String
    let icon: String
    let sourceType: String
    let sourceRef: String
    let inputSchema: AiSkillInputSchema
    let capabilities: [String]
    let riskLevel: String
    let sortOrder: Int
    let status: String
}

struct AiSkillListResponse: Decodable { let list: [AiSkill] }

private struct AiModelOption: Decodable {
    let supportsVision: Bool
}
private struct AiModelListResponse: Decodable { let list: [AiModelOption] }


struct AiConversation: Decodable, Identifiable {
    let id: Int64
    let sessionNo: String
    let userId: String
    let skillCode: String
	let selectionMode: String
	let skillVersion: String
    let title: String
    let status: String
    let createdAt: String
    let updatedAt: String
}

struct AiChatMessage: Decodable, Identifiable {
    let id: Int64
    let sessionId: Int64
    let role: String
    var content: String
	let attachments: [AiImageAttachment]?
	let runId: Int64
    let tokens: Int
    var status: String
	var stage: String
    let errorMessage: String
    let retryable: Bool
    let createdAt: String
    let model: String?
    var agent: AiAgentState? = nil
}

struct AiSessionCreateResult: Decodable {
    let id: Int64
    let sessionNo: String
    let skillCode: String
    let status: String
    let messageId: Int64?
}

struct AiMessageSendResult: Decodable {
    let sessionId: Int64
    let messageId: Int64
    let status: String
}

@MainActor
final class AiDivinationViewModel: ObservableObject {
    @Published private(set) var supportsImageQuestions = true
    @Published var skills: [AiSkill] = []
    @Published var sessions: [AiConversation] = []
    @Published var messages: [AiChatMessage] = []
    @Published var input = ""
    @Published var selectedSessionId: Int64?
    @Published var selectedSkillCode = "general"
    @Published var chartIDs: [Int64] = []
    @Published var usage: AiChatUsage?
    @Published var comparison: AiReport?
    @Published var linkedReportID: Int64?
    @Published var webSearch = false
    @Published var webSearchAvailable = false
    @Published var structuredInputs: [String: String] = [:]
    @Published var isLoading = false
    @Published var isSending = false
    @Published var errorMessage: String?
	@Published var selectedImages: [Data] = []

    @Published var deletingSession = false
    @Published var deletionError: String?
    private var deletedIDs = Set<Int64>()
    private var selectionEpoch = 0

    private let deleteSessionRequest: (Int64) async throws -> Void
    private let apiClient: APIClient
    private let authStore: AuthStore

    init(apiClient: APIClient = .shared, deleteSessionRequest: ((Int64) async throws -> Void)? = nil) {
        self.apiClient = apiClient
        self.deleteSessionRequest = deleteSessionRequest ?? { id in
            struct Result: Decodable { let id: Int64 }
            let _: Result = try await apiClient.request(.aiSessionDelete(id))
        }
        self.authStore = AuthStore.shared
    }

    var currentTitle: String {
        sessions.first(where: { $0.id == selectedSessionId })?.title ?? "新对话"
    }

    var selectedSkill: AiSkill? {
        skills.first(where: { $0.code == selectedSkillCode })
    }

    func bootstrap() async {
        guard authStore.isLoggedIn else { return }
        let userId = authStore.userId
        struct Capabilities: Decodable { let webSearchAvailable: Bool }
        let capabilities: Capabilities? = try? await CashAPI.request("ai/capabilities")
        webSearchAvailable = capabilities?.webSearchAvailable == true
        await loadSkills()
        if sessions.isEmpty { await loadSessions(selectMostRecent: false) }
        let catalog: AiModelListResponse? = try? await apiClient.request(.aiModels)
        guard !Task.isCancelled, authStore.userId == userId else { return }
        supportsImageQuestions = catalog?.list.contains(where: \.supportsVision) ?? true
    }

    var hasConversationImages: Bool { !selectedImages.isEmpty || messages.contains { !($0.attachments ?? []).isEmpty } }
    var attachmentsReady: Bool { supportsImageQuestions || !hasConversationImages }

    func loadSkills() async {
        do {
            let response: AiSkillListResponse = try await apiClient.request(.aiSkills)
            skills = response.list

        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadSessions(selectMostRecent: Bool = false) async {
        let epoch = selectionEpoch
        do {
            let response: PageResponse<AiConversation> = try await apiClient.request(
                .aiSessions(userId: authStore.userId, page: 1, size: 50)
            )
            sessions = response.list.filter { $0.status != "closed" && !deletedIDs.contains($0.id) }
            if selectMostRecent, epoch == selectionEpoch, selectedSessionId == nil, let first = sessions.first {
                await selectSession(first.id)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    var pendingAnswer: Bool { messages.contains { $0.status == "pending" } }
    var readyForQuestion: Bool { !isSending && !pendingAnswer && usage?.blocked != true }
    var clarificationReady: Bool {
        readyForQuestion && (supportsImageQuestions || !messages.contains { !($0.attachments ?? []).isEmpty })
    }

    func refreshUsage() async {
        let epoch = selectionEpoch
        let owner = authStore.userId
        let session = selectedSessionId
        guard authStore.isLoggedIn else { usage = nil; return }
        let query = "ai/usage?userId=" + owner + (session.map { "&sessionId=\($0)" } ?? "")
        let latest: AiChatUsage? = try? await CashAPI.request(query)
        guard !Task.isCancelled, epoch == selectionEpoch, owner == authStore.userId, selectedSessionId == session else { return }
        usage = latest
    }

    func selectSession(_ id: Int64, reportID: Int64? = nil) async {
        usage = nil
        comparison = nil
        linkedReportID = reportID
        selectionEpoch += 1; isSending = false; messages = []; input = ""
        selectedSessionId = id
        chartIDs = []
        errorMessage = nil
		selectedImages = []
        await loadMessages()
        if messages.contains(where: { $0.status == "pending" }) { await pollUntilSettled(sessionId: id) }
    }

    func newConversation() {
        usage = nil
        comparison = nil
        linkedReportID = nil
        selectionEpoch += 1; isSending = false; isLoading = false; selectedImages = []
        selectedSessionId = nil
        chartIDs = []
        selectedSkillCode = "general"
        structuredInputs = [:]
        messages = []
        input = ""
        errorMessage = nil
    }

    func deleteSession(_ session: AiConversation) async -> Bool {
        guard !deletingSession else { return false }
        deletingSession = true; deletionError = nil
        defer { deletingSession = false }
        do {
            try await deleteSessionRequest(session.id)
            deletedIDs.insert(session.id)
            sessions.removeAll { $0.id == session.id }
            if selectedSessionId == session.id { newConversation() }
            return true
        } catch { deletionError = error.localizedDescription; return false }
    }

    func send(confirmedInputs: [String: String] = [:], clarificationID: Int64? = nil, onAccepted: () -> Void = {}) async {
        let epoch = selectionEpoch
        let continuation = clarificationID != nil
        if let clarificationID {
            guard clarificationReady, messages.last?.id == clarificationID, messages.last?.agent?.clarification != nil else { return }
        } else {
            guard readyForQuestion, attachmentsReady else { return }
        }
        let content = continuation ? "我已确认补充资料，请继续刚才的问题。" : input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty || !selectedImages.isEmpty else { return }
        if !continuation { input = "" }
        isSending = true
        errorMessage = nil
        defer { if epoch == selectionEpoch { isSending = false } }

        do {
			let attachments = continuation ? [] : try await uploadSelectedImages()
            guard epoch == selectionEpoch else { return }
			let question = content.isEmpty ? "请分析我上传的图片" : content
            let sessionId: Int64
            let pendingMessageId: Int64?
            if let selectedSessionId {
                sessionId = selectedSessionId
                let result: AiMessageSendResult = try await apiClient.request(
                    .aiSendMessage(AiMessageSendRequest(
                        sessionId: String(selectedSessionId),
                        userId: authStore.userId,
						content: question,
						inputs: confirmedInputs,
						attachments: attachments,
                        chartIds: chartIDs, webSearch: webSearchAvailable && webSearch,
                        compareReportId: continuation ? nil : comparison?.id
                    ))
                )
                if !continuation && epoch == selectionEpoch { comparison = nil }
                pendingMessageId = result.messageId
            } else {
                let result: AiSessionCreateResult = try await apiClient.request(
                    .aiSessionCreate(AiSessionCreateRequest(
                        userId: authStore.userId,
                        skillCode: chartIDs.isEmpty ? selectedSkillCode : "general",
						question: question,
						inputs: confirmedInputs,
						attachments: attachments,
                        chartIds: chartIDs, webSearch: webSearchAvailable && webSearch
                    ))
                )
                sessionId = result.id
                pendingMessageId = result.messageId
                guard epoch == selectionEpoch else { await loadSessions(); return }
                selectedSessionId = result.id
            }
            guard epoch == selectionEpoch else { return }
            onAccepted()
            await loadMessages()
            guard epoch == selectionEpoch else { return }
            if let pendingMessageId, pendingMessageId > 0 {
                await streamUntilSettled(sessionId: sessionId, messageId: pendingMessageId)
            } else {
                await pollUntilSettled(sessionId: sessionId)
            }
            await loadSessions()
            if !continuation && epoch == selectionEpoch { selectedImages = [] }
        } catch {
            guard epoch == selectionEpoch else { return }
            if !continuation && input.isEmpty { input = content }
            errorMessage = error.localizedDescription
        }
    }

    func retry(_ message: AiChatMessage) async {
        guard message.retryable, readyForQuestion else { return }
        let epoch = selectionEpoch
        isSending = true
        errorMessage = nil
        defer { if epoch == selectionEpoch { isSending = false } }
        do {
            let result: AiMessageSendResult = try await apiClient.request(
                .aiRetryMessage(
                    sessionId: String(message.sessionId),
                    messageId: message.id,
                    userId: authStore.userId
                )
            )
            guard epoch == selectionEpoch else { return }
            await loadMessages()
            await streamUntilSettled(sessionId: message.sessionId, messageId: result.messageId)
        } catch {
            guard epoch == selectionEpoch else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func loadMessages() async {
        guard let selectedSessionId else {
            messages = []
            return
        }
        let epoch = selectionEpoch
        isLoading = true
        defer { if epoch == selectionEpoch { isLoading = false } }
        do {
            let response: PageResponse<AiChatMessage> = try await apiClient.request(
                .aiMessages(
                    sessionId: String(selectedSessionId),
                    userId: authStore.userId,
                    page: 1,
                    size: 100
                )
            )
            guard epoch == selectionEpoch, self.selectedSessionId == selectedSessionId else { return }
            messages = response.list
        } catch {
            guard epoch == selectionEpoch else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func pollUntilSettled(sessionId: Int64) async {
        for _ in 0..<120 {
            guard selectedSessionId == sessionId else { return }
            if !messages.contains(where: { $0.status == "pending" }) { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, selectedSessionId == sessionId else { return }
            await loadMessages()
        }
        if selectedSessionId == sessionId, messages.contains(where: { $0.status == "pending" }) {
            errorMessage = "回答仍在生成，可稍后从历史会话继续查看"
        }
    }

    private func streamUntilSettled(sessionId: Int64, messageId: Int64) async {
        let epoch = selectionEpoch
        guard selectedSessionId == sessionId else { return }
        do {
            try await apiClient.streamAIMessage(sessionId: sessionId, messageId: messageId) { [weak self] event in
                await MainActor.run {
                    guard let self, self.selectionEpoch == epoch, self.selectedSessionId == sessionId else { return }
                    if event.event == "delta", let snapshot = event.snapshot,
                       let index = self.messages.firstIndex(where: { $0.id == messageId }) {
                        self.messages[index].content = snapshot
					} else if event.event == "stage", let stage = event.stage,
					          let index = self.messages.firstIndex(where: { $0.id == messageId }) {
						self.messages[index].stage = stage
                    } else if event.event == "error" {
                        self.errorMessage = event.message ?? "回答生成失败"
                    }
                }
            }
            guard epoch == selectionEpoch else { return }
            await loadMessages()
            if messages.contains(where: { $0.id == messageId && $0.status == "pending" }) { await pollUntilSettled(sessionId: sessionId) }
        } catch {
            guard epoch == selectionEpoch else { return }
            await pollUntilSettled(sessionId: sessionId)
        }
    }

    func stop(_ message: AiChatMessage) async {
        do {
            struct Result: Decodable { let accepted: Bool }
            let _: Result = try await apiClient.request(.aiCancelMessage(message.sessionId, message.id))
            if selectedSessionId == message.sessionId { await loadMessages() }
        } catch { errorMessage = error.localizedDescription }
    }
    private func uploadSelectedImages() async throws -> [AiImageAttachment] {
        var images: [AiImageAttachment] = []
        for data in selectedImages.prefix(3) { images.append(try await AiReportUpload.image(data)) }
        return images
    }

}

struct AiChatFollow {
    struct Layout: Equatable {
        let contentHeight: CGFloat
        let viewportHeight: CGFloat
        let offset: CGFloat
    }

    private var previous: Layout?
    private var following = true

    mutating func shouldScroll(_ layout: Layout) -> Bool {
        defer { previous = layout }
        guard layout.viewportHeight > 0 else { return false }
        if layout.contentHeight - layout.offset <= layout.viewportHeight + 4 {
            following = true
            return false
        }
        // A longer answer moves its bottom edge. Reading earlier messages moves the scroll offset.
        if let previous, layout.offset < previous.offset, layout.viewportHeight == previous.viewportHeight {
            following = false
        }
        return following && (previous?.contentHeight != layout.contentHeight || previous?.viewportHeight != layout.viewportHeight)
    }
}

struct AiDivinationView: View {
    @StateObject private var viewModel = AiDivinationViewModel()
    @ObservedObject private var auth = AuthStore.shared
    @State private var section: String

    @State private var pendingQuestion: String

    @State private var pendingSessionID: Int64?

    init(initialSection: String = "探索", initialQuestion: String = "", initialSessionID: Int64? = nil) {
        _pendingSessionID = State(initialValue: initialSessionID)
        _pendingQuestion = State(initialValue: initialQuestion)
        _section = State(initialValue: initialSection)
    }
    @State private var memoryOpen = false
    @State private var clarification: AiClarification?
    @State private var clarificationID: Int64?
    @State private var isDrawerOpen = false
    @State private var pickingCharts = false
    @State private var deletionTarget: AiConversation?
    @State private var confirmDeletion = false
    @State private var chatFollow = AiChatFollow()
	@State private var selectedPhotoItems: [PhotosPickerItem] = []
    @FocusState private var focusedInput: String?

    var body: some View {
        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                Picker(L10n.text("AI 问事栏目"), selection: $section) {
                    ForEach(["探索", "问 AI", "命盘", "我的报告"], id: \.self) { Text(L10n.lookup($0)).tag($0) }
                }.pickerStyle(.segmented).padding(.horizontal, 16).padding(.vertical, 10)
                if section == "探索" {
                    AiDiscoveryView(viewModel: viewModel) { section = "问 AI" }
                } else if section == "命盘" {
                    AiChartLibrary(model: viewModel) { ids, question in
                        viewModel.newConversation()
                        viewModel.chartIDs = ids
                        viewModel.input = question
                        section = "问 AI"
                        Task { await viewModel.send() }
                    }
                } else if !auth.isLoggedIn {
                    LoginRequiredView(icon: "sparkles", title: L10n.text("登录后使用 ") + section, subtitle: L10n.text("专题示例可直接阅读，个人报告和会话仅自己可见"), isPresented: .constant(false))
                } else if section == "我的报告" {
                    AiReportLibrary(showsDismissButton: false)
                } else {
                    navigationBar
                    if let linkedReportID = viewModel.linkedReportID {
                        HStack {
                            NavigationLink(L10n.text("返回这份专题报告"), value: AiNativeRoute.report(linkedReportID))
                            Spacer()
                            ReportComparisonButton(model: viewModel, primary: linkedReportID)
                        }.font(.footnote).padding(.horizontal, 16).padding(.bottom, 8)
                    }
                    Divider().overlay(Color.borderDivider)
                    conversation
                    composer
                }
            }
            .background(Color.bgPrimary)
        }
        .sheet(isPresented: $pickingCharts) {
            NavigationStack {
                AiChartLibrary(model: viewModel, selectOnly: true)
                    .workspaceTitle(L10n.text("我的命盘"))
                    .toolbar { Button(L10n.text("完成")) { pickingCharts = false } }
            }
        }
        .sheet(isPresented: $isDrawerOpen) {
            historyDrawer
                .appSheetSurface()
                .confirmationDialog(L10n.text("删除这段会话？"), isPresented: $confirmDeletion, titleVisibility: .visible) {
                    Button(L10n.text("确认删除"), role: .destructive) {
                        if let session = deletionTarget { Task { if await viewModel.deleteSession(session) { deletionTarget = nil } } }
                    }
                    Button(L10n.text("保留会话"), role: .cancel) { deletionTarget = nil }
                } message: { Text(L10n.text("会话将从历史问事移除。已购买的专题报告仍可在「我的报告」阅读。")) }
        }
        .navigationBarHidden(true)
        .task(id: auth.userId) {
            if !pendingQuestion.isEmpty { viewModel.input = pendingQuestion; pendingQuestion = "" }
            await viewModel.bootstrap()
            if let id = pendingSessionID, auth.isLoggedIn, !Task.isCancelled {
                pendingSessionID = nil
                await viewModel.selectSession(id)
            }
        }
        .boardVisit(.ai)
        .sheet(item: $clarification) { value in
            if let clarificationID {
                AiClarificationView(clarification: value, messageID: clarificationID, model: viewModel)
            }
        }
        .sheet(isPresented: $memoryOpen) { AiMemoryList() }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("AskXuanReportConversation"))) { event in
            if let id = event.object as? Int64 {
                let report = event.userInfo?["reportId"] as? Int64
                section = "问 AI"
                Task { await viewModel.selectSession(id, reportID: report); await viewModel.loadSessions() }
            }
        }
		.onChange(of: selectedPhotoItems) {
			Task {
				var images: [Data] = []
				for item in selectedPhotoItems.prefix(3) {
					if let source = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: source), let jpeg = image.jpegData(compressionQuality: 0.82) { images.append(jpeg) }
				}
				await MainActor.run { viewModel.selectedImages = images }
			}
		}
    }

    private var navigationBar: some View {
        HStack(spacing: 12) {
            iconButton("sidebar.left", label: L10n.text("历史问事")) {
                focusedInput = nil
                isDrawerOpen = true
            }

            Text(L10n.lookup(viewModel.messages.isEmpty ? "" : viewModel.currentTitle))
                .font(AppTypography.body.weight(.medium))
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity)

            iconButton("book.closed", label: L10n.text("我的记忆")) {
                focusedInput = nil
                memoryOpen = true
            }
            iconButton("square.and.pencil", label: L10n.text("新建问事")) {
                focusedInput = nil
                viewModel.newConversation()
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    if viewModel.messages.isEmpty, !viewModel.isLoading {
                        emptyConversation
                    } else {
                        ForEach(viewModel.messages) { message in
                            messageRow(message)
                                .id(message.id)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .onGeometryChange(for: AiChatFollow.Layout.self) { geometry in
                    AiChatFollow.Layout(
                        contentHeight: geometry.size.height,
                        viewportHeight: geometry.bounds(of: .scrollView)?.height ?? 0,
                        offset: -geometry.frame(in: .scrollView).minY
                    )
                } action: { layout in
                    if chatFollow.shouldScroll(layout), let last = viewModel.messages.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
                .padding(.vertical, 18)
            }
            .scrollDismissesKeyboard(.interactively)
            .onTapGesture { focusedInput = nil }
            .onChange(of: viewModel.selectedSessionId) { chatFollow = AiChatFollow() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyConversation: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.text("今天想问什么？")).font(AppTypography.title(24)).foregroundStyle(Color.textPrimary)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button(L10n.text("也可以先探索一个主题 →")) { section = "探索" }.padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 22)
    }

    private func messageRow(_ message: AiChatMessage) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            if message.role == "user" { Spacer(minLength: 52) }

            if message.role == "assistant" {
                Image(systemName: "sparkles")
                    .font(AppTypography.body)
                    .foregroundStyle(Color.accentDefault)
                    .frame(width: 28, height: 28)
                    .background(Color.accentDefault.opacity(0.12))
                    .clipShape(Circle())
            }

            VStack(alignment: .leading, spacing: 8) {
				if let attachments = message.attachments, !attachments.isEmpty {
					ForEach(attachments) { attachment in
						AsyncImage(url: URL(string: attachment.url, relativeTo: AppConfig.baseURL)?.absoluteURL) { image in image.resizable().scaledToFill() } placeholder: { ProgressView() }
							.frame(width: 180, height: 140).clipped().clipShape(RoundedRectangle(cornerRadius: 6))
					}
				}
                if message.status == "pending", message.content.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
						Text(L10n.lookup(stageLabel(message.stage)))
                    }
                } else if message.status == "failed" {
                    Text(L10n.lookup(message.errorMessage.isEmpty ? L10n.text("回答生成失败") : message.errorMessage))
                    if message.retryable {
                        Button {
                            Task { await viewModel.retry(message) }
                        } label: {
                            Label(L10n.text("重试"), systemImage: "arrow.clockwise")
                                .font(AppTypography.supporting.weight(.semibold))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.brandDefault)
                    }
                } else {
                    if message.role == "user" { Text(message.content).lineSpacing(4) }
                    else { AiMarkdownText(text: message.content) }
                }
                if message.role == "assistant" {
                    if message.id == viewModel.messages.last?.id, let value = message.agent?.clarification {
                        Button(L10n.text("补充资料并继续")) { clarificationID = message.id; clarification = value }
                            .buttonStyle(SecondaryActionButtonStyle()).disabled(!viewModel.clarificationReady)
                    }
                    if message.status == "pending" { Button(L10n.text("停止生成")) { Task { await viewModel.stop(message) } }.font(.caption) }
                    if let charts = message.agent?.charts, !charts.isEmpty {
                        DisclosureGroup(L10n.text("查看原盘")) { ChartBlocks(blocks: charts) }
                        SaveAiChart(source: "messageId", id: message.id)
                    }
                    if let count = message.agent?.memoryCount, count > 0 {
                        Text(L10n.text("已参考本人授权的记忆 · \(count)")).font(.caption)
                    }
                    if let references = message.agent?.references, !references.isEmpty {
                        DisclosureGroup(L10n.text("参考资料")) {
                            ForEach(references, id: \.citation) { citation in
                                Text(citation.title).font(.headline)
                                Text(citation.text).font(.footnote).textSelection(.enabled)
                                Text(citation.locator).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if message.status == "completed", message.agent?.clarification == nil {
                        let recommendations = message.agent?.recommendations ?? []
                        ForEach(recommendations.indices, id: \.self) { index in
                            AiRecommendationCard(card: recommendations[index])
                        }
                        AiAnswerFeedback(message: message)
                    }
                    if message.agent != nil { AiTraceView(message: message) }
                }
                if message.role == "assistant", let model = message.model, !model.isEmpty {
                    Text(L10n.lookup(model)).font(.system(size: 10)).foregroundStyle(Color.textTertiary)
                }
            }
            .font(AppTypography.body)
            .foregroundStyle(message.role == "user" ? Color.white : Color.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(message.role == "user" ? Color.brandDefault : Color.bgSecondary)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            if message.role == "assistant" { Spacer(minLength: 36) }
        }
        .frame(maxWidth: .infinity)
    }

    private var composer: some View {
        VStack(spacing: 8) {
            AiQuestionAllowance(model: viewModel)
            HStack {
                Button { pickingCharts = true } label: {
                    Label(viewModel.chartIDs.isEmpty ? L10n.text("选择命盘") : L10n.text("已选命盘 · \(viewModel.chartIDs.count)"), systemImage: "circle.hexagongrid")
                }
                if !viewModel.chartIDs.isEmpty {
                    Button(L10n.text("清除")) { viewModel.chartIDs = [] }
                }
                Spacer()
                if viewModel.webSearchAvailable {
                    Toggle(L10n.text("联网搜索"), isOn: $viewModel.webSearch).fixedSize().controlSize(.small)
                }
            }.font(.footnote).disabled(viewModel.isSending)
            if let errorMessage = viewModel.errorMessage {
                Text(L10n.lookup(errorMessage))
                    .font(AppTypography.caption)
                    .foregroundStyle(Color.stateError)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !viewModel.selectedImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(viewModel.selectedImages.enumerated()), id: \.offset) { index, data in
                            if let image = UIImage(data: data) {
                                ZStack(alignment: .topTrailing) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 56, height: 56)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                    Button {
                                        viewModel.selectedImages.remove(at: index)
                                        if selectedPhotoItems.indices.contains(index) {
                                            selectedPhotoItems.remove(at: index)
                                        }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, .black.opacity(0.72))
                                    }
                                    .offset(x: 5, y: -5)
                                    .accessibilityLabel(L10n.text("移除图片"))
                                }
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            }

            HStack(alignment: .bottom, spacing: 10) {
                PhotosPicker(selection: $selectedPhotoItems, maxSelectionCount: 3, matching: .images) {
                    Image(systemName: "photo").frame(width: 36, height: 40)
                }
                .accessibilityLabel(L10n.text("添加图片"))
                .disabled(viewModel.isSending || !viewModel.supportsImageQuestions)
                TextField(L10n.text("输入你的问题"), text: $viewModel.input, axis: .vertical)
                    .lineLimit(1...4)
                    .font(AppTypography.body)
                    .focused($focusedInput, equals: "question")
                    .submitLabel(.send)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.bgSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .onSubmit { sendMessage() }

                Button {
                    sendMessage()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(AppTypography.reading.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(canSend ? Color.brandDefault : Color.textTertiary)
                        .clipShape(Circle())
                }
                .disabled(!canSend)
                .accessibilityLabel(L10n.text("发送"))
            }

            if !viewModel.attachmentsReady {
                Text(L10n.text("当前暂不支持图片问事"))
                    .font(AppTypography.caption)
                    .foregroundStyle(Color.textSecondary)
            }

            Text(L10n.text("AI 内容仅供参考，不替代医疗、法律或财务专业意见"))
                .font(AppTypography.micro)
                .foregroundStyle(Color.textTertiary)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Color.bgPrimary)
        .overlay(alignment: .top) { Divider().overlay(Color.borderDivider) }
    }

    private func stageLabel(_ stage: String) -> String {
        switch stage {
        case "preparing": return "正在准备"
        case "loading_images": return "正在读取图片"
        case "tool_running": return "正在调用专业排盘"
        case "reasoning": return "正在分析"
        case "planning": return "正在判断下一步"
        case "reading_report": return "正在读取报告"
        case "awaiting_input": return "等待补充资料"
        default: return "正在生成回答"
        }
    }

    private var historyDrawer: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L10n.text("历史问事"))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.textPrimary)
                Spacer()
                iconButton("xmark", label: L10n.text("关闭历史")) { closeDrawer() }
            }
            .padding(.horizontal, 16)
            .frame(height: 54)

            Button {
                viewModel.newConversation()
                closeDrawer()
            } label: {
                Label(L10n.text("新建问事"), systemImage: "square.and.pencil")
                    .font(AppTypography.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.brandDefault)
            .background(Color.brandDefault.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            ScrollView {
                LazyVStack(spacing: 4) {
                    if let error = viewModel.deletionError { Text(L10n.lookup(L10n.text("删除失败：") + error)).font(.footnote).foregroundStyle(.red).padding(12) }
                    if viewModel.sessions.isEmpty { Text(L10n.text("暂无历史问事")).font(.subheadline).foregroundStyle(Color.textTertiary).padding(30) }
                    ForEach(viewModel.sessions) { session in
                        HStack(spacing: 0) {
                        Button {
                            Task {
                                await viewModel.selectSession(session.id)
                                closeDrawer()
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "bubble.left")
                                    .foregroundStyle(Color.textTertiary)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(L10n.lookup(session.title))
                                        .font(AppTypography.body.weight(.medium))
                                        .foregroundStyle(Color.textPrimary)
                                        .lineLimit(1)
                                    Text(L10n.lookup(skillName(session.skillCode)))
                                        .font(AppTypography.micro)
                                        .foregroundStyle(Color.textTertiary)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 52)
                            .background(
                                session.id == viewModel.selectedSessionId
                                    ? Color.brandDefault.opacity(0.1)
                                    : Color.clear
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        Button { deletionTarget = session; confirmDeletion = true } label: {
                            Image(systemName: "trash").font(AppTypography.reading).frame(width: 44, height: 48)
                        }.buttonStyle(.plain).foregroundStyle(Color.textTertiary)
                            .accessibilityLabel(L10n.lookup(L10n.text("删除会话：") + session.title)).disabled(viewModel.deletingSession)
                        }
                    }
                }
                .padding(.horizontal, 8)
            }
        }
        .frame(maxHeight: .infinity)
        .background(Color.bgSecondary)

    }

    private var canSend: Bool {
        (!viewModel.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !viewModel.selectedImages.isEmpty) && viewModel.readyForQuestion && viewModel.attachmentsReady
    }

    private func skillName(_ code: String) -> String {
        viewModel.skills.first(where: { $0.code == code })?.name ?? code
    }

    private func iconButton(_ systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(AppTypography.reading.weight(.medium))
                .foregroundStyle(Color.textPrimary)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.lookup(label))
    }

    private func closeDrawer() {
        focusedInput = nil
        isDrawerOpen = false
    }

    private func sendMessage() {
        guard canSend else { return }
        focusedInput = nil
        Task { await viewModel.send() }
    }
}

#Preview {
    AiDivinationView()
        .preferredColorScheme(.dark)
}
