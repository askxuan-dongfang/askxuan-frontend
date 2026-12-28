//
//  ReviewsView.swift
//  MasterApp
//
//  评价管理（页面 14）。
//  GET admin/masters/reviews
//

import SwiftUI

@MainActor
final class ReviewsViewModel: ObservableObject {
    @Published private(set) var reviews: [Review] = []
    @Published var ratingFilter = 0 {
        didSet {
            guard ratingFilter != oldValue else { return }
            generation += 1
            reviews = []
            nextPage = nil
            errorMessage = nil
        }
    }
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var summary: MasterRatingSummary?
    @Published private(set) var count: Int64?
    @Published private(set) var nextPage: Int?
    @Published private(set) var replying = false
    private var generation = 0
    private let apiClient: APIClient
    let bookingID: String?

    init(apiClient: APIClient = .shared, bookingID: String? = nil) {
        self.apiClient = apiClient
        self.bookingID = bookingID
    }

    func loadSummary() async {
        do {
            let profile: MasterProfile = try await apiClient.request(.masterProfile)
            let ratings: [MasterRatingSummary] = try await apiClient.request(.reviewRatings)
            summary = ratings.first { $0.kind == "master" && $0.code == profile.id }
                ?? MasterRatingSummary(kind: "master", code: profile.id, average: 0, count: 0)
        } catch {
            if !Task.isCancelled { summary = nil }
        }
    }

    func load(page: Int = 1) async {
        guard !Task.isCancelled, page == 1 || (!isLoading && nextPage == page) else { return }
        generation += 1
        let current = generation
        isLoading = true
        errorMessage = nil
        if page == 1 { nextPage = nil }
        defer { if current == generation { isLoading = false } }
        do {
            let endpoint = bookingID.map(Endpoint.masterBookingReview)
                ?? .masterReviews(rating: ratingFilter > 0 ? ratingFilter : nil, page: page, size: 20)
            let response: ReviewListResponse = try await apiClient.request(endpoint)
            guard current == generation, !Task.isCancelled else { return }
            if let bookingID {
                reviews = response.list.filter { $0.targetType == "booking" && $0.targetId == bookingID }
                return
            }
            if ratingFilter == 0 { count = response.total }
            var result = page == 1 ? [] : reviews
            var ids = Set(result.map(\.id))
            result.append(contentsOf: response.list.filter { ids.insert($0.id).inserted })
            reviews = result
            nextPage = !response.list.isEmpty && page * 20 < response.total ? page + 1 : nil
        } catch {
            if current == generation && !Task.isCancelled { errorMessage = error.localizedDescription }
        }
    }

    func reply(to review: Review, content: String) async throws {
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !replying, (1...500).contains(text.unicodeScalars.count), review.targetType == "booking",
              review.masterReply?.isEmpty != false else { throw APIError.serverError(400, "请检查回复内容") }
        replying = true
        defer { replying = false }
        let result: MasterReviewConfirmation = try await apiClient.request(.masterReviewReply(id: review.id, content: text))
        guard result.id == review.id else { throw APIError.serverError(400, "回复结果未确认，请刷新后重试") }
        if let index = reviews.firstIndex(where: { $0.id == review.id }) {
            reviews[index].masterReply = text
        }
    }
}

// The server paginates each status independently. Only decode the totals for off-screen tabs.
private struct MasterStatusTotal: Decodable { let total: Int64 }
extension APIClient {
    func masterStatusCounts(_ queries: [(String, Endpoint)]) async -> [String: Int64] {
        await withTaskGroup(of: (String, Int64?).self) { group in
            for (key, endpoint) in queries {
                group.addTask {
                    let page: MasterStatusTotal? = try? await self.request(endpoint)
                    return (key, page?.total)
                }
            }
            var totals = [String: Int64]()
            for await (key, total) in group { totals[key] = total }
            return totals
        }
    }
}

struct MasterStatusPicker<Tag: Hashable>: View {
    let options: [(Tag, String)]
    @Binding var selection: Tag
    var count: (Tag) -> Int64? = { _ in nil }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var underline

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppSpacing.sm) {
                ForEach(options, id: \.1) { option in
                    let active = selection == option.0
                    Button {
                        if !active { selection = option.0 }
                    } label: {
                        HStack(spacing: 5) {
                            Text(L10n.lookup(option.1))
                                .font(AppTypography.supporting.weight(active ? .semibold : .regular))
                            if let total = count(option.0) {
                                Text(String(total)).font(AppTypography.micro).monospacedDigit().appNumericTransition(value: total)
                            }
                        }
                            .foregroundStyle(active ? Color.brandDefault : Color.textSecondary)
                            .padding(.horizontal, 7)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                            .overlay(alignment: .bottom) {
                                if active {
                                    Capsule().fill(Color.brandDefault).frame(height: 2)
                                        .matchedGeometryEffect(id: "active", in: underline)
                                }
                            }
                    }
                    .buttonStyle(CardPressButtonStyle())
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            .animation(reduceMotion ? nil : AppMotion.selection, value: selection)
            .padding(.horizontal, AppSpacing.pageHorizontal)
        }
        .sensoryFeedback(.selection, trigger: selection)
        .overlay(alignment: .bottom) { Divider() }
    }
}

struct ReviewsView: View {
    @StateObject private var viewModel: ReviewsViewModel
    @State private var selected: Review?
    @State private var reply = ""
    @State private var replyError = ""
    @State private var draftID: Int64?

    init(bookingID: String? = nil) {
        _viewModel = StateObject(wrappedValue: ReviewsViewModel(bookingID: bookingID))
    }

    private let filters: [(Int, String)] = [
        (0, "全部"), (5, "5星"), (4, "4星"), (3, "3星"), (2, "2星"), (1, "1星")
    ]

    var body: some View {
        VStack(spacing: 0) {
            if viewModel.bookingID == nil {
                summaryHeader
                MasterStatusPicker(options: filters, selection: $viewModel.ratingFilter)
            }
            reviewList
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.lookup(viewModel.bookingID == nil ? "评价管理" : "服务评价"))
        .navigationBarTitleDisplayMode(.large)

        .task(id: viewModel.ratingFilter) { await viewModel.load() }
        .task { if viewModel.bookingID == nil { await viewModel.loadSummary() } }
        .refreshable {
            await viewModel.load()
            if viewModel.bookingID == nil { await viewModel.loadSummary() }
        }
        .sheet(item: $selected) { review in replySheet(review) }
    }

    private var ratingText: String {
        guard let summary = viewModel.summary else { return "—" }
        return summary.count == 0 ? L10n.text("暂无评分") : String(format: "%.1f", summary.average)
    }

    private var summaryHeader: some View {
        HStack(spacing: AppSpacing.lg) {
            VStack(spacing: 2) {
                Text(ratingText)
                    .appNumericFont(viewModel.summary?.count == 0 ? 18 : 32)
                    .foregroundStyle(.accentDefault)
                Text(L10n.text("平均评分"))
                    .font(.micro)
                    .foregroundStyle(.textTertiary)
            }
            .frame(width: 100)
            Divider().background(Color.borderDivider).frame(height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text((viewModel.summary?.count ?? viewModel.count).map { L10n.text("共 \($0) 条评价") } ?? L10n.text("总评价"))
                    .font(.cardTitle)
                    .foregroundStyle(.textPrimary)
                if viewModel.summary == nil {
                    Button(L10n.text("刷新评分")) { Task { await viewModel.loadSummary() } }
                        .font(.callout)
                }
            }
            Spacer()
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.md)
        .background(Color.bgSecondary)
    }

    @ViewBuilder
    private var reviewList: some View {
        if viewModel.isLoading && viewModel.reviews.isEmpty {
            LoadingView(fullScreen: true)
        } else if viewModel.reviews.isEmpty {
            EmptyState(icon: "star.slash",
                       title: viewModel.errorMessage == nil ? L10n.text("暂无评价") : L10n.text("加载失败"),
                       message: viewModel.errorMessage ?? (viewModel.bookingID == nil ? nil : L10n.text("评价同步中，请稍后刷新"))) {
                Task { await viewModel.load() }
            }
        } else {
            ScrollView {
                LazyVStack(spacing: AppSpacing.md) {
                    ForEach(viewModel.reviews) { review in
                        reviewCard(review)
                            .onAppear {
                                if review.id == viewModel.reviews.last?.id, viewModel.errorMessage == nil,
                                   let next = viewModel.nextPage { Task { await viewModel.load(page: next) } }
                            }
                    }
                    if viewModel.isLoading {
                        LoadingView(message: L10n.text("加载更多..."))
                    } else if let error = viewModel.errorMessage {
                        Text(error).font(.callout).foregroundStyle(Color.stateError)
                        Button(L10n.text("重试")) { Task { await viewModel.load(page: viewModel.nextPage ?? 1) } }
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.xl)
            }
        }
    }

    private func reviewCard(_ review: Review) -> some View {
        MasterCard(padding: AppSpacing.md) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack {
                    Text(L10n.lookup(review.ratingText))
                        .font(AppTypography.body)
                        .foregroundStyle(.stateWarning)
                    Spacer()
                    Text(L10n.lookup(review.targetTypeText))
                        .font(.micro)
                        .foregroundStyle(.textTertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.bgTertiary)
                        .cornerRadius(AppRadius.sm)
                }
                if let service = review.serviceName, !service.isEmpty {
                    Text([review.templeName, service].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline.weight(.medium))
                }
                Text(review.content.isEmpty ? L10n.text("（用户未填写评价内容）") : review.content)
                    .font(AppTypography.body)
                    .foregroundStyle(.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if !review.imageUrls.isEmpty {
                    MasterPhotoGrid(images: review.imageUrls)
                }

                if let reply = review.masterReply, !reply.isEmpty {
                    Text(L10n.text("服务方回复：") + reply)
                        .font(AppTypography.supporting)
                        .foregroundStyle(Color.textSecondary)
                        .padding(12).frame(maxWidth:.infinity,alignment:.leading)
                        .background(Color.bgTertiary,in: RoundedRectangle(cornerRadius:AppRadius.sm))
                } else if review.targetType == "booking" {
                    Button(L10n.text("回复评价"), systemImage: "arrowshape.turn.up.left") {
                        if draftID != review.id { reply = "" }
                        replyError = ""
                        draftID = review.id
                        selected = review
                    }.frame(minHeight: 44).accessibilityIdentifier("master.reply.\(review.id)")
                }
                if review.targetType == "booking", !review.targetId.isEmpty, viewModel.bookingID == nil {
                    NavigationLink {
                        BookingDetailView(bookingId: review.targetId)
                    } label: {
                        Label(L10n.text("查看关联预约") + " · " + review.targetId, systemImage: "calendar")
                            .font(.subheadline).frame(minHeight: 44)
                    }
                }
                Text(L10n.text("单号 ") + (review.reviewNo.isEmpty ? String(review.id) : review.reviewNo))
                    .font(AppTypography.caption).foregroundStyle(Color.textSecondary)
                    .textSelection(.enabled)
                HStack {
                    Text(L10n.text("信众：\(review.userId.isEmpty ? L10n.text("匿名") : review.userId)"))
                        .font(.micro)
                        .foregroundStyle(.textTertiary)
                    Spacer()
                    Text(L10n.lookup(DFDateFormatter.friendly(review.createTime)))
                        .font(.micro)
                        .foregroundStyle(.textTertiary)
                }
            }
        }
    }

    private func replySheet(_ review: Review) -> some View {
        NavigationStack {
            Form {
                Section {
                    Text(review.content.isEmpty ? review.ratingText : review.content)
                }
                Section(L10n.text("回复内容")) {
                    TextEditor(text:$reply).frame(minHeight:105)
                        .accessibilityLabel(L10n.text("回复内容")).accessibilityIdentifier("master.reply.text")
                        .disabled(viewModel.replying)
                        .onChange(of:reply) { _, value in
                            if value.unicodeScalars.count > 500 { reply = String(value.unicodeScalars.prefix(500)) }
                            replyError = ""
                        }
                    Text("\(reply.unicodeScalars.count) / 500").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    if !replyError.isEmpty { Text(replyError).foregroundStyle(Color.stateError) }
                }
            }
            .workspaceTitle(L10n.text("回复评价"))
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button(L10n.text("取消")) { selected = nil }.disabled(viewModel.replying)
                }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("提交回复")) {
                        Task {
                            do {
                                try await viewModel.reply(to: review, content: reply)
                                selected = nil
                                reply = ""
                                draftID = nil
                            } catch { replyError = error.localizedDescription }
                        }
                    }.disabled(viewModel.replying || reply.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("master.reply.submit")
                }
            }
            .interactiveDismissDisabled(viewModel.replying)
        }
        .presentationDetents([.medium,.large])
        .presentationDragIndicator(.visible)
    }
}

#Preview {
    NavigationStack {
        ReviewsView()
    }
    .preferredColorScheme(.dark)
}
