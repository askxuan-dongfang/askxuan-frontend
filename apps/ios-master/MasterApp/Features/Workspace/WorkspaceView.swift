//
//  WorkspaceView.swift
//  MasterApp
//
//  工作台首页（页面 1）。
//  今日待办 + 数据统计 + 快捷入口：并发拉取待确认预约、待接单加持任务、收益概览。
//

import SwiftUI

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
    @Published var profile: MasterProfile?

    private let apiClient: APIClient

    init(apiClient: APIClient = .shared) {
        self.apiClient = apiClient
    }

    static var today: String {
        DFDateFormatter.day.string(from: Date())
    }
    var todayBookings: [Booking] { allBookings.sorted { $0.timeSlot < $1.timeSlot } }
    var positiveReviewRate: Double {
        guard reviewTotal > 0 else { return 0 }
        return Double(positiveReviewTotal) / Double(reviewTotal) * 100
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        async let identity: MasterProfile? = try? apiClient.request(.masterProfile)
        async let today: BookingListResponse? = try? apiClient.request(
            .masterBookings(status: nil, page: 1, size: 100, date: Self.today))
        async let pending: BookingListResponse? = try? apiClient.request(
            .masterBookings(status: "pending", page: 1, size: 3))
        async let tasks: BlessingTaskListResponse? = try? apiClient.request(
            .blessingTasks(status: BlessingTaskStatus.assigned.rawValue, page: 1, size: 5))
        async let income: EarningsSummary? = try? apiClient.request(.earningsSummary)
        async let reviews = fetchReviewStats()
        let (me, todayRows, pendingRows, taskRows, summary, r) = await (identity, today, pending, tasks, income, reviews)
        guard !Task.isCancelled else { return }
        profile = me
        allBookings = todayRows?.list ?? []
        todayTotal = todayRows?.total
        pendingBookings = pendingRows?.list ?? []
        pendingTotal = pendingRows?.total
        assignedTasks = taskRows?.list ?? []
        tasksLoaded = taskRows != nil
        earnings = summary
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
    @Namespace private var focus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showToday = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.xl) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Image("brand-logo").resizable().scaledToFit().frame(width: 32, height: 32).accessibilityHidden(true)
                        Text(L10n.text("今日工作台")).font(AppTypography.hero).foregroundStyle(.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                    }
                    HStack(spacing: 10) {
                        Text(Date().formatted(.dateTime.month(.wide).day().weekday(.wide).locale(L10n.store.locale)))
                        Divider().frame(height: 12)
                        Text(viewModel.profile?.dharmaName ?? authStore.nickname ?? L10n.text("师傅"))
                    }
                    .font(AppTypography.supporting)
                    .foregroundStyle(.textSecondary)
                    Color.textPrimary.frame(height: 1).padding(.top, 8)
                }
                if !viewModel.isLoading && viewModel.profile == nil { retryRow("身份信息暂时无法加载") }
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
        .task { await viewModel.load() }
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
                            if showToday == today {
                                Capsule().fill(Color.brandDefault).frame(height: 2)
                                    .matchedGeometryEffect(id: "filter", in: focus)
                            }
                        }
                    }
                    .buttonStyle(CardPressButtonStyle())
                    .accessibilityAddTraits(showToday == today ? .isSelected : [])
                }
            }
            .animation(reduceMotion ? nil : AppMotion.selection, value: showToday)
            .sensoryFeedback(.selection, trigger: showToday)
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
                .buttonStyle(CardPressButtonStyle())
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
            } else if !viewModel.assignedTasks.isEmpty {
                ForEach(viewModel.assignedTasks.prefix(5)) { task in
                    NavigationLink {
                        BlessingTaskDetailView(taskId: task.id)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.text("加持任务 \(task.taskNo)")).font(AppTypography.body.weight(.semibold))
                                Text(L10n.text("订单 \(task.diyOrderNo) · \(DFDateFormatter.friendly(task.assignTime))")).font(AppTypography.caption).foregroundStyle(.textSecondary)
                            }
                            Spacer()
                            Text(L10n.lookup(task.statusEnum.badgeInfo.text)).font(AppTypography.caption).foregroundStyle(.brandDefault)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.textTertiary)
                        }
                        .padding(.vertical, 10).frame(minHeight: 56).contentShape(Rectangle())
                    }
                    .buttonStyle(CardPressButtonStyle())
                    Divider()
                }
            } else {
                Text(L10n.text("暂无待接单加持任务")).font(AppTypography.caption)
                    .foregroundStyle(.textSecondary).padding(.vertical, AppSpacing.lg)
            }
        }
        .foregroundStyle(.textPrimary)
    }

    private var quickActionsSection: some View {
        let actions = WorkspaceAction.allCases.filter {
            $0 != .schedule || (viewModel.profile != nil && viewModel.profile?.manageBy != "platform")
        }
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
                    .buttonStyle(CardPressButtonStyle())
                }
            }
        }
        .foregroundStyle(.textPrimary)
    }

    private var statsRow: some View {
        let columns = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) :
            AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("经营概览")).font(AppTypography.section)
            columns {
                NavigationLink { EarningsView() } label: {
                    metric("本月记录收益", value: viewModel.earnings.map { String(format: "¥%.2f", $0.monthIncome) } ?? "—")
                }.accessibilityIdentifier("workspace.earnings")
                NavigationLink { ReviewsView() } label: {
                    metric("好评率", value: viewModel.reviewsLoaded && viewModel.reviewTotal > 0 ?
                           String(format: "%.1f%%", viewModel.positiveReviewRate) : "—",
                           note: viewModel.reviewsLoaded ? L10n.text("共 \(viewModel.reviewTotal) 条评价") : nil)
                }.accessibilityIdentifier("workspace.reviews")
            }.buttonStyle(CardPressButtonStyle())
            if !viewModel.isLoading && (viewModel.earnings == nil || !viewModel.reviewsLoaded) {
                retryRow("部分统计暂时无法加载")
            }
        }.foregroundStyle(.textPrimary)
    }

    private func metric(_ title: String, value: String, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L10n.lookup(title))
                Spacer()
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }.font(AppTypography.caption).foregroundStyle(.textSecondary)
            Text(value).font(AppTypography.section).monospacedDigit().appNumericTransition(value: value)
            if let note { Text(note).font(AppTypography.caption).foregroundStyle(.textSecondary) }
        }
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
        .padding(12)
        .modifier(WorkspaceMetricSurface())
        .accessibilityElement(children: .combine)
    }
}

private struct WorkspaceMetricSurface: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous)
        if reduceTransparency { content.background(Color.bgSecondary, in: shape) }
        else if #available(iOS 26, *) { content.glassEffect(.regular.interactive(), in: shape) }
        else { content.background(.regularMaterial, in: shape) }
    }
}

#Preview {
    NavigationStack {
        WorkspaceView()
            .environmentObject(AuthStore.shared)
    }
    .preferredColorScheme(.dark)
}
