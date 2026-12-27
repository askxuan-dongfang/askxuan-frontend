//
//  WorkspaceView.swift
//  MasterApp
//
//  工作台首页（页面 1）。
//  今日待办 + 数据统计 + 快捷入口：并发拉取待确认预约、待接单加持任务、收益概览。
//

import SwiftUI
import PhotosUI
import AVKit

@MainActor
final class WorkspaceViewModel: ObservableObject {
    @Published var allBookings: [Booking] = []
    @Published var pendingBookings: [Booking] = []
    @Published var assignedTasks: [BlessingTask] = []
    @Published var earnings: EarningsSummary?
    @Published var reviewTotal: Int64 = 0
    @Published var positiveReviewTotal: Int64 = 0

    @Published var todayTotal: Int64?
    @Published var pendingTotal: Int64?
    @Published var tasksLoaded = false
    @Published var reviewsLoaded = false
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil

    private let apiClient: APIClient

    init(apiClient: APIClient = .shared) {
        self.apiClient = apiClient
    }

    static var today: String {
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
    var todayBookings: [Booking] { allBookings.sorted { $0.timeSlot < $1.timeSlot } }
    var positiveReviewRate: Double {
        guard reviewTotal > 0 else { return 0 }
        return Double(positiveReviewTotal) / Double(reviewTotal) * 100
    }

    func load() async {
        isLoading = true
        errorMessage = nil

        async let bookingsResult = fetchBookings()
        async let tasksResult = fetchBlessingTasks()
        async let earningsResult = fetchEarnings()
        async let reviewsResult = fetchReviewStats()

        let (b, t, e, r) = await (bookingsResult, tasksResult, earningsResult, reviewsResult)

        switch b {
        case .success(let results):
            allBookings = results.0.list; todayTotal = results.0.total
            pendingBookings = results.1.list; pendingTotal = results.1.total
        case .failure:
            allBookings = []; pendingBookings = []; todayTotal = nil; pendingTotal = nil
            errorMessage = "预约暂时无法加载，请重试"
        }
        switch t {
        case .success(let list): self.assignedTasks = list; tasksLoaded = true
        case .failure: self.assignedTasks = []; tasksLoaded = false
        }
        switch e {
        case .success(let summary): self.earnings = summary
        case .failure: self.earnings = nil
        }
        switch r {
        case .success(let stats):
            reviewsLoaded = true
            self.reviewTotal = stats.total
            self.positiveReviewTotal = stats.positive
        case .failure:
            reviewsLoaded = false
            self.reviewTotal = 0
            self.positiveReviewTotal = 0
        }

        isLoading = false
    }

    private func fetchBookings() async -> Result<(BookingListResponse, BookingListResponse), Error> {
        do {
            async let today: BookingListResponse = apiClient.request(.masterBookings(status: nil, page: 1, size: 100, date: Self.today))
            async let pending: BookingListResponse = apiClient.request(.masterBookings(status: "pending", page: 1, size: 3))
            return .success(try await (today, pending))
        } catch { return .failure(error) }
    }

    private func fetchBlessingTasks() async -> Result<[BlessingTask], Error> {
        do {
            let resp: BlessingTaskListResponse = try await apiClient.request(
                .blessingTasks(status: BlessingTaskStatus.assigned.rawValue, page: 1, size: 50)
            )
            return .success(resp.list)
        } catch { return .failure(error) }
    }

    private func fetchEarnings() async -> Result<EarningsSummary, Error> {
        do {
            let summary: EarningsSummary = try await apiClient.request(.earningsSummary)
            return .success(summary)
        } catch { return .failure(error) }
    }

    private func fetchReviewStats() async -> Result<(total: Int64, positive: Int64), Error> {
        do {
            async let all: ReviewListResponse = apiClient.request(.masterReviews(rating: nil, page: 1, size: 1))
            async let four: ReviewListResponse = apiClient.request(.masterReviews(rating: 4, page: 1, size: 1))
            async let five: ReviewListResponse = apiClient.request(.masterReviews(rating: 5, page: 1, size: 1))
            let values = try await (all, four, five)
            return .success((values.0.total, values.1.total + values.2.total))
        } catch { return .failure(error) }
    }
}

private struct WorkspaceStat {
    let value: String
    let label: String
}

private enum WorkspaceAction: String, CaseIterable {
    case schedule = "设置日程"
    case leave = "休息请假"
    case profile = "个人主页"
    case earnings = "收支记录"
    case studio = "内容与直播"
}

struct WorkspaceView: View {
    @StateObject private var viewModel = WorkspaceViewModel()
    @EnvironmentObject private var authStore: AuthStore
    @State private var manageBy: String = ""
    @State private var showToday = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.xl) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.text("今日工作台")).font(AppTypography.hero).foregroundStyle(.textPrimary)
                    HStack(spacing: 10) {
                        Text(Date().formatted(.dateTime.month(.wide).day().weekday(.wide).locale(L10n.store.locale)))
                        Divider().frame(height: 12)
                        Text(authStore.nickname ?? L10n.text("师傅"))
                    }
                    .font(AppTypography.supporting)
                    .foregroundStyle(.textSecondary)
                    Color.textPrimary.frame(height: 1).padding(.top, 8)
                }
                bookingRegister
                JourneyEntryView()
                blessingTaskSection
                quickActionsSection
                statsRow
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.lg)
            .padding(.bottom, 70)
        }
        .softScrollEdge(.bottom)
        .background(Color.bgPrimary)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await viewModel.load()
            if let profile: MasterProfile = try? await APIClient.shared.request(.masterProfile) {
                manageBy = profile.manageBy ?? "temple"
            }
        }
        .refreshable { await viewModel.load() }
    }

    private var bookingRegister: some View {
        let bookings = showToday ? Array(viewModel.todayBookings.prefix(5)) : viewModel.pendingBookings
        let total = showToday ? viewModel.todayTotal : viewModel.pendingTotal
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L10n.text("预约管理")).font(AppTypography.section)
                Spacer()
                NavigationLink {
                    if showToday { BookingsView(date: WorkspaceViewModel.today) }
                    else { BookingsView(status: .pending) }
                } label: {
                    Text(L10n.text("查看全部"))
                        .font(AppTypography.caption).foregroundStyle(.textSecondary)
                        .frame(minHeight: 44)
                }
            }
            HStack(spacing: 22) {
                ForEach([false, true], id: \.self) { today in
                    Button {
                        showToday = today
                    } label: {
                        HStack(spacing: 6) {
                            Text(L10n.lookup(today ? "今日预约" : "待确认预约"))
                            Text((today ? viewModel.todayTotal : viewModel.pendingTotal).map(String.init) ?? "—")
                                .font(AppTypography.caption).monospacedDigit()
                        }
                        .font(AppTypography.supporting.weight(showToday == today ? .semibold : .regular))
                        .foregroundStyle(showToday == today ? Color.brandDefault : Color.textSecondary)
                        .frame(minHeight: 44)
                        .overlay(alignment: .bottom) {
                            if showToday == today { Rectangle().fill(Color.brandDefault).frame(height: 2) }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(showToday == today ? .isSelected : [])
                }
            }
            Divider()
            if viewModel.isLoading {
                ProgressView().frame(maxWidth: .infinity).padding()
            } else if total == nil {
                retryRow(showToday ? "今日预约暂时无法加载" : "待处理预约暂时无法加载")
            } else if bookings.isEmpty {
                Text(L10n.lookup(showToday ? "今日暂无预约" : "暂时没有待确认的预约"))
                    .font(AppTypography.caption).foregroundStyle(.textSecondary).padding(.vertical, AppSpacing.lg)
            }
            ForEach(bookings) { booking in
                NavigationLink {
                    BookingDetailView(bookingId: booking.id)
                } label: {
                    let times = booking.timeSlot.split(separator: "-", maxSplits: 1).map(String.init)
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(times.first ?? booking.timeSlot).font(AppTypography.reading.weight(.semibold))
                            Text(showToday ? (times.dropFirst().first ?? "") : booking.bookingDate)
                                .font(AppTypography.caption).foregroundStyle(.textSecondary)
                        }
                        .monospacedDigit()
                        .frame(minWidth: 74, alignment: .leading)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L10n.lookup(booking.serviceName)).font(AppTypography.body.weight(.semibold))
                            Text(booking.templeName.isEmpty ? L10n.text("独立服务") : booking.templeName)
                                .font(AppTypography.caption).foregroundStyle(.textSecondary)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        if showToday {
                            Text(L10n.lookup(booking.statusEnum.badgeInfo.text)).font(AppTypography.caption)
                                .foregroundStyle(booking.statusEnum.badgeInfo.color)
                        }
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.textTertiary)
                    }
                    .padding(.vertical, 12)
                    .frame(minHeight: 64)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider()
            }
        }
        .foregroundStyle(.textPrimary)
    }

    private func retryRow(_ text: String) -> some View {
        HStack {
            Text(L10n.lookup(text)).font(.caption).foregroundStyle(.textSecondary)
            Spacer()
            Button(L10n.text("重试")) { Task { await viewModel.load() } }.frame(minHeight: 44)
        }
        .tint(.brandDefault)
    }

    private var blessingTaskSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L10n.text("加持任务")).font(AppTypography.section)
                Spacer()
                NavigationLink {
                    BlessingTasksView()
                } label: {
                    Text(L10n.text("查看全部")).font(AppTypography.caption).foregroundStyle(.textSecondary).frame(minHeight: 44)
                }
            }
            Divider()
            if viewModel.isLoading {
                ProgressView().frame(maxWidth: .infinity).padding()
            } else if !viewModel.tasksLoaded {
                retryRow("加持任务暂时无法加载")
            } else if let task = viewModel.assignedTasks.first {
                NavigationLink {
                    BlessingTaskDetailView(taskId: task.id)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L10n.text("加持任务 \(task.taskNo)")).font(AppTypography.body.weight(.semibold))
                            Text(L10n.text("订单 \(task.diyOrderNo) · \(task.assignTime)")).font(AppTypography.caption).foregroundStyle(.textSecondary)
                        }
                        Spacer()
                        Text(L10n.lookup(task.statusEnum.badgeInfo.text)).font(AppTypography.caption).foregroundStyle(.brandDefault)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.textTertiary)
                    }
                    .padding(.vertical, 10).frame(minHeight: 56).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Text(L10n.text("暂无待接单加持任务")).font(AppTypography.caption)
                    .foregroundStyle(.textSecondary).padding(.vertical, AppSpacing.lg)
            }
        }
        .foregroundStyle(.textPrimary)
    }

    private var quickActionsSection: some View {
        let actions = WorkspaceAction.allCases.filter { $0 != .schedule || manageBy == "temple" }
        return VStack(alignment: .leading, spacing: 10) {
            Text(L10n.text("常用功能")).font(AppTypography.section)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 18)], alignment: .leading, spacing: 0) {
                ForEach(actions, id: \.self) { action in
                    NavigationLink {
                        switch action {
                        case .schedule, .leave: CalendarView()
                        case .profile: ProfileView(showsBackButton: true)
                        case .earnings: EarningsView()
                        case .studio: MediaStudioView()
                        }
                    } label: {
                        HStack {
                            Text(L10n.lookup(action.rawValue)).font(AppTypography.supporting)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.textTertiary)
                        }
                        .frame(minHeight: 48).contentShape(Rectangle())
                        .overlay(alignment: .bottom) { Divider() }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .foregroundStyle(.textPrimary)
    }

    private var statsRow: some View {
        let stats = [
            WorkspaceStat(value: viewModel.earnings.map { String(format: "¥%.2f", $0.monthIncome) } ?? "—", label: L10n.text("本月记录收益")),
            WorkspaceStat(value: viewModel.reviewsLoaded && viewModel.reviewTotal > 0 ? String(format: "%.1f%%", viewModel.positiveReviewRate) : "—", label: L10n.text("好评率"))
        ]
        return VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("经营概览")).font(AppTypography.section)
            Divider()
            HStack(alignment: .top, spacing: 18) {
                ForEach(stats, id: \.label) { stat in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(stat.label).font(AppTypography.caption).foregroundStyle(.textSecondary)
                        Text(stat.value).font(AppTypography.section).monospacedDigit().appNumericTransition(value: stat.value)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .foregroundStyle(.textPrimary)
    }
}

@MainActor
private final class MediaStudioViewModel: ObservableObject {
    @Published var media: MediaAsset?
    @Published var imageMedia: [MediaAsset] = []
    @Published var posts: [MasterCommunityPost] = []
    @Published var capabilities: LiveCapabilities?
    @Published var room: LiveRoom?
    @Published var isUploading = false
    @Published var isWorking = false
    @Published var errorMessage: String?

    func loadCapabilities() async {
        do {
            capabilities = try await APIClient.shared.request(.liveCapabilities)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadPosts() async {
        do {
            let response: MasterCommunityPostList = try await APIClient.shared.request(.masterCommunityPosts(status: nil, page: 1, size: 50))
            posts = response.list
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func upload(video: Data, cover: Data?) async {
        isUploading = true
        errorMessage = nil
        defer { isUploading = false }
        do {
            var coverId: Int64?
            if let cover {
                let uploadedCover = try await uploadAsset(
                    data: cover, fileName: "cover.jpg", mediaType: "image", contentType: "image/jpeg", coverMediaId: nil
                )
                coverId = uploadedCover.id
            }
            media = try await uploadAsset(
                data: video, fileName: "video.mov", mediaType: "video", contentType: "video/quicktime", coverMediaId: coverId
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func upload(images: [Data]) async {
        isUploading = true
        errorMessage = nil
        defer { isUploading = false }
        do {
            var uploaded: [MediaAsset] = []
            for (index, data) in images.prefix(9).enumerated() {
                uploaded.append(try await uploadAsset(
                    data: data, fileName: "article-\(index + 1).jpg", mediaType: "image", contentType: "image/jpeg", coverMediaId: nil
                ))
            }
            imageMedia = uploaded
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func savePost(id: String?, type: String, title: String, content: String, beliefCode: String, submit: Bool) async -> Bool {
        guard !isWorking, !isUploading else { return false }
        isWorking = true; defer { isWorking = false }
        errorMessage = nil
        let assets: [MasterContentAsset]
        let coverMediaId: Int64?
        if type == "video", let media {
            assets = [.init(mediaId: media.id, assetType: "video", sort: 0)]
            coverMediaId = media.coverMediaId > 0 ? media.coverMediaId : nil
        } else {
            assets = imageMedia.enumerated().map { .init(mediaId: $0.element.id, assetType: "image", sort: $0.offset) }
            coverMediaId = imageMedia.first?.id
        }
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !assets.isEmpty else {
            errorMessage = "请填写标题并上传内容素材"
            return false
        }
        guard title.count <= 120, content.count <= 10000 else { errorMessage = "标题最多 120 字，正文最多 10000 字"; return false }
        let request = MasterContentCreateRequest(
            type: type, title: title, content: content, coverMediaId: coverMediaId,
            beliefCode: beliefCode.isEmpty ? nil : beliefCode, assets: assets, submit: submit
        )
        do {
            if let id {
                let _: MasterCommunityPost = try await APIClient.shared.request(.masterCommunityPostUpdate(id: id, request))
            } else {
                let _: MasterCommunityPost = try await APIClient.shared.request(.masterCommunityPostCreate(request))
            }
            await loadPosts()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func changeStatus(_ post: MasterCommunityPost, status: String) async {
        guard !isWorking, !isUploading else { return  }
        isWorking = true; defer { isWorking = false }
        errorMessage = nil
        do {
            let _: MasterCommunityPost = try await APIClient.shared.request(.masterCommunityPostStatus(id: post.id, status: status))
            await loadPosts()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createAndStartLive(title: String, groupId: String) async {
        guard !isWorking, !isUploading else { return  }
        isWorking = true; defer { isWorking = false }
        errorMessage = nil
        guard capabilities?.canStart == true else { return }
        do {
            var created: LiveRoom = try await APIClient.shared.request(
                .liveRoomCreate(LiveRoomCreateRequest(title: title, coverMediaId: media?.coverMediaId, openimGroupId: nil))
            )
            created = try await APIClient.shared.request(.liveRoomBindOpenIM(id: created.id, groupId: groupId))
            room = try await APIClient.shared.request(.liveRoomStart(id: created.id))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func closeLive() async {
        guard !isWorking, !isUploading else { return  }
        isWorking = true; defer { isWorking = false }
        errorMessage = nil
        guard let room else { return }
        do {
            self.room = try await APIClient.shared.request(.liveRoomClose(id: room.id))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func uploadAsset(data: Data, fileName: String, mediaType: String, contentType: String, coverMediaId: Int64?) async throws -> MediaAsset {
        let credential: MediaUploadCredential = try await APIClient.shared.request(
            .mediaUploadCredential(MediaUploadCredentialRequest(
                fileName: fileName, mediaType: mediaType, contentType: contentType, fileSize: Int64(data.count)
            ))
        )
        guard let uploadURL = URL(string: credential.uploadUrl) else { throw APIError.invalidURL }
        try await APIClient.shared.upload(data, to: uploadURL, headers: credential.uploadHeaders)
        return try await APIClient.shared.request(.mediaComplete(id: credential.mediaId, coverMediaId: coverMediaId))
    }
}

struct MediaStudioView: View {
    @StateObject private var viewModel = MediaStudioViewModel()
    @State private var videoItem: PhotosPickerItem?
    @State private var coverItem: PhotosPickerItem?
    @State private var videoData: Data?
    @State private var coverData: Data?
    @State private var imageItems: [PhotosPickerItem] = []
    @State private var imageData: [Data] = []
    @State private var postType = "video"
    @State private var postTitle = ""
    @State private var postContent = ""
    @State private var beliefCode = ""
    @State private var editingId: String?
    @State private var liveTitle = "线上开示"
    @State private var openIMGroupId = ""

    var body: some View {
        Form {
            Section(L10n.text("发布内容")) {
                Picker(L10n.text("类型"), selection: $postType) {
                    Text(L10n.text("短视频")).tag("video")
                    Text(L10n.text("图文")).tag("article")
                }
                .pickerStyle(.segmented)
                TextField(L10n.text("标题"), text: $postTitle)
                TextField(L10n.text("正文"), text: $postContent, axis: .vertical)
                Picker(L10n.text("信仰流派"), selection: $beliefCode) {
                    Text(L10n.text("不限定")).tag("")
                    Text(L10n.text("汉传佛教")).tag("han_buddhism")
                    Text(L10n.text("藏传佛教")).tag("tibetan_buddhism")
                    Text(L10n.text("道教")).tag("daoism")
                    Text(L10n.text("民间信仰")).tag("folk")
                }

                if postType == "video" {
                    PhotosPicker(selection: $coverItem, matching: .images) {
                        Label(L10n.lookup(coverData == nil ? L10n.text("选择封面") : L10n.text("已选择封面")), systemImage: "photo")
                    }
                    PhotosPicker(selection: $videoItem, matching: .videos) {
                        Label(L10n.lookup(videoData == nil ? L10n.text("选择视频") : L10n.text("已选择视频")), systemImage: "video")
                    }
                    Button {
                        guard let videoData else { return }
                        Task { await viewModel.upload(video: videoData, cover: coverData) }
                    } label: {
                        Label(L10n.lookup(viewModel.isUploading ? L10n.text("上传中") : L10n.text("上传")), systemImage: "arrow.up.circle")
                    }
                    .disabled(videoData == nil || viewModel.isUploading)

                    if let media = viewModel.media {
                        Text(L10n.lookup(media.status == "ready" ? L10n.text("可播放 · 审核\(media.auditStatus)") : media.status))
                        if media.status == "ready", let url = URL(string: media.playbackUrl), !media.playbackUrl.isEmpty {
                            VideoPlayer(player: AVPlayer(url: url))
                                .frame(minHeight: 220)
                        }
                    }
                } else {
                    PhotosPicker(selection: $imageItems, maxSelectionCount: 9, matching: .images) {
                        Label(L10n.lookup(imageData.isEmpty ? L10n.text("选择图片（最多 9 张）") : L10n.text("已选择 \(imageData.count) 张")), systemImage: "photo.stack")
                    }
                    Button {
                        Task { await viewModel.upload(images: imageData) }
                    } label: {
                        Label(L10n.lookup(viewModel.isUploading ? L10n.text("上传中") : L10n.text("上传图片")), systemImage: "arrow.up.circle")
                    }
                    .disabled(imageData.isEmpty || viewModel.isUploading)
                    if !viewModel.imageMedia.isEmpty {
                        Text(L10n.text("已上传 \(viewModel.imageMedia.count) 张图片")).foregroundStyle(.secondary)
                    }
                }

                HStack {
                    Button(L10n.text("保存草稿")) { Task { await save(submit: false) } }
                    Button(L10n.text("提交审核")) { Task { await save(submit: true) } }
                        .buttonStyle(.borderedProminent)
                }
                if editingId != nil {
                    Button(L10n.text("取消编辑")) { resetEditor() }.foregroundStyle(.secondary)
                }
            }.listRowBackground(Color.bgSecondary)

            Section(L10n.text("我的内容")) {
                if viewModel.posts.isEmpty { Text(L10n.text("暂无内容")).foregroundStyle(.secondary) }
                ForEach(viewModel.posts) { post in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(L10n.lookup(post.title)).font(.headline)
                            Spacer()
                            Text(L10n.lookup(statusText(post.status))).font(AppTypography.caption).foregroundStyle(statusColor(post.status))
                        }
                        Text(L10n.text("点赞 \(post.likeCount) · 评论 \(post.commentCount)")).font(AppTypography.caption).foregroundStyle(.secondary)
                        if let remark = post.auditRemark, !remark.isEmpty {
                            Text(L10n.text("驳回原因：\(remark)")).font(AppTypography.caption).foregroundStyle(.red)
                        }
                        HStack {
                            if ["draft", "rejected"].contains(post.status) {
                                Button { beginEditing(post) } label: { Label(L10n.text("编辑"), systemImage: "pencil") }
                                Button(L10n.text("提交")) { Task { await viewModel.changeStatus(post, status: "submit") } }
                            }
                            if post.status == "approved" {
                                Button(L10n.text("下架"), role: .destructive) { Task { await viewModel.changeStatus(post, status: "off_shelf") } }
                            }
                        }
                        .buttonStyle(SecondaryActionButtonStyle())
                    }
                    .padding(.vertical, 4)
                }
            }.listRowBackground(Color.bgSecondary)

            Section(L10n.text("直播")) {
                if viewModel.capabilities?.canStart == true {
                    TextField(L10n.text("直播标题"), text: $liveTitle)
                    TextField(L10n.text("OpenIM 群组 ID"), text: $openIMGroupId)
                    Button {
                        Task { await viewModel.createAndStartLive(title: liveTitle, groupId: openIMGroupId) }
                    } label: {
                        Label(L10n.text("开始直播"), systemImage: "dot.radiowaves.left.and.right")
                    }
                    .disabled(liveTitle.isEmpty || openIMGroupId.isEmpty)
                } else {
                    Label(L10n.text("直播能力未开放"), systemImage: "video.slash")
                        .foregroundStyle(.secondary)
                }
                if let room = viewModel.room {
                    Text(L10n.text("房间 \(room.roomNo) · \(room.status)"))
                    if room.status == "live" {
                        Button(L10n.text("结束直播"), role: .destructive) {
                            Task { await viewModel.closeLive() }
                        }
                    }
                }
            }.listRowBackground(Color.bgSecondary)

            if let message = viewModel.errorMessage {
                Section { Text(L10n.lookup(message)).foregroundStyle(Color.stateError) }.listRowBackground(Color.bgSecondary)
            }
        }
        .scrollContentBackground(.hidden).background(Color.bgPrimary)
        .disabled(viewModel.isWorking || viewModel.isUploading)
        .overlay { if viewModel.isWorking { ProgressView(L10n.text("正在处理…")).padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: AppRadius.lg)) } }
        .workspaceTitle(L10n.text("内容与直播"))
        .task {
            await viewModel.loadCapabilities()
            await viewModel.loadPosts()
        }
        .onChange(of: coverItem) { _, item in
            Task { coverData = try? await item?.loadTransferable(type: Data.self) }
        }
        .onChange(of: videoItem) { _, item in
            Task { videoData = try? await item?.loadTransferable(type: Data.self) }
        }
        .onChange(of: imageItems) { _, items in
            Task {
                var values: [Data] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) { values.append(data) }
                }
                imageData = values
            }
        }
    }

    private func save(submit: Bool) async {
        if await viewModel.savePost(id: editingId, type: postType, title: postTitle, content: postContent, beliefCode: beliefCode, submit: submit) {
            resetEditor()
        }
    }

    private func beginEditing(_ post: MasterCommunityPost) {
        editingId = post.id
        postType = post.type
        postTitle = post.title
        postContent = post.content
        beliefCode = post.beliefCode
        if post.type == "video", let asset = post.assets.first {
            Task { viewModel.media = try? await APIClient.shared.request(.mediaDetail(id: asset.mediaId)) }
        } else {
            Task {
                var values: [MediaAsset] = []
                for asset in post.assets {
                    if let media: MediaAsset = try? await APIClient.shared.request(.mediaDetail(id: asset.mediaId)) { values.append(media) }
                }
                viewModel.imageMedia = values
            }
        }
    }

    private func resetEditor() {
        editingId = nil
        postTitle = ""
        postContent = ""
        beliefCode = ""
        videoData = nil
        coverData = nil
        imageData = []
        imageItems = []
        viewModel.media = nil
        viewModel.imageMedia = []
    }

    private func statusText(_ status: String) -> String {
        ["draft": "草稿", "pending": "审核中", "approved": "已发布", "rejected": "已驳回", "off_shelf": "已下架"][status] ?? status
    }

    private func statusColor(_ status: String) -> Color {
        switch status {
        case "approved": return .green
        case "rejected": return .red
        case "pending": return .orange
        default: return .secondary
        }
    }
}

#Preview {
    NavigationStack {
        WorkspaceView()
            .environmentObject(AuthStore.shared)
    }
    .preferredColorScheme(.dark)
}
