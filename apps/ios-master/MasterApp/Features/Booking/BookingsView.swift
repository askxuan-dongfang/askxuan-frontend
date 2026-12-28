//
//  BookingsView.swift
//  MasterApp
//
//  预约列表（页面 3）。
//  顶部状态筛选 Tab，下拉刷新，分页加载。GET admin/masters/bookings。
//

import SwiftUI

@MainActor
final class BookingsViewModel: ObservableObject {
    struct Filter: Equatable {
        var status: BookingStatus?
        var date: String?
    }

    @Published var filter: Filter {
        didSet {
            guard filter != oldValue else { return }
            // Invalidate the in-flight page before SwiftUI starts the new filter task.
            generation += 1
            if filter.date != oldValue.date { counts = [:] }
            bookings = []
            nextPage = nil
            failure = nil
            isLoading = true
        }
    }
    @Published private(set) var bookings: [Booking] = []
    @Published private(set) var isLoading = false
    @Published private(set) var failure: (message: String, page: Int)?
    @Published private(set) var counts = [String: Int64]()
    private(set) var nextPage: Int?
    private let apiClient: APIClient
    private var generation = 0

    init(date: String? = nil, status: BookingStatus? = nil, apiClient: APIClient = .shared) {
        filter = Filter(status: status ?? (date == nil ? .pending : nil), date: date)
        self.apiClient = apiClient
    }

    func loadCounts(_ statuses: [BookingStatus?]) async {
        let date = filter.date
        let result = await apiClient.masterStatusCounts(statuses.map {
            ($0?.rawValue ?? "", .masterBookings(status: $0?.rawValue, page: 1, size: 1, date: date))
        })
        guard !Task.isCancelled, date == filter.date else { return }
        counts = result
    }

    func load(page: Int = 1) async {
        guard !Task.isCancelled, page == 1 || (!isLoading && page == nextPage) else { return }
        generation += 1
        let request = generation
        isLoading = true
        failure = nil
        defer { if request == generation { isLoading = false } }
        do {
            let resp: BookingListResponse = try await apiClient.request(
                .masterBookings(status: filter.status?.rawValue, page: page, size: 20, date: filter.date)
            )
            guard request == generation, !Task.isCancelled else { return }
            var rows = page == 1 ? [] : bookings
            var seen = Set(rows.map(\.id))
            rows.append(contentsOf: resp.list.filter { seen.insert($0.id).inserted })
            bookings = rows
            counts[filter.status?.rawValue ?? ""] = resp.total
            nextPage = !resp.list.isEmpty && page * 20 < resp.total ? page + 1 : nil
        } catch {
            guard request == generation, !Task.isCancelled else { return }
            failure = (error.localizedDescription, page)
        }
    }
}

struct BookingsView: View {
    private let pushed: Bool
    @StateObject private var viewModel: BookingsViewModel

    private let tabs: [(BookingStatus?, String)] = [
        (nil, "全部"), (.pending, "待处理"), (.confirmed, "已确认"), (.inProgress, "进行中"),
        (.pendingReceipt, "待确认回执"), (.completed, "已完成"), (.reviewed, "已评价"), (.cancelled, "已取消")
    ]

    init(date: String? = nil, status: BookingStatus? = nil) {
        pushed = date != nil || status != nil
        _viewModel = StateObject(wrappedValue: BookingsViewModel(date: date, status: status))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L10n.text("预约")).font(AppTypography.section)
                Spacer()
                NavigationLink { CalendarView() } label: {
                    Image(systemName: "calendar").frame(width: 44, height: 44)
                }.accessibilityLabel(L10n.text("日程管理"))
            }.padding(.horizontal, AppSpacing.pageHorizontal)
            if let date = viewModel.filter.date {
                HStack { Text(L10n.lookup(date + L10n.text(" 的预约"))).font(.caption); Spacer(); Button(L10n.text("所有日期")) { viewModel.filter.date = nil } }.padding(.horizontal).frame(minHeight: 44)
            }
            MasterStatusPicker(options: tabs, selection: $viewModel.filter.status) {
                viewModel.counts[$0?.rawValue ?? ""]
            }
            bookingList
        }
        .background(Color.bgPrimary)
        .toolbar(pushed ? .visible : .hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: viewModel.filter) { await viewModel.load() }
        .task(id: viewModel.filter.date) { await viewModel.loadCounts(tabs.map { $0.0 }) }
        .refreshable { await viewModel.load(); await viewModel.loadCounts(tabs.map { $0.0 }) }
    }

    // MARK: - 预约列表

    @ViewBuilder
    private var bookingList: some View {
        if viewModel.isLoading && viewModel.bookings.isEmpty {
            LoadingView(fullScreen: true)
        } else if let failure = viewModel.failure, viewModel.bookings.isEmpty {
            EmptyState(icon: "exclamationmark.triangle.fill", title: L10n.text("加载失败"), message: failure.message, actionTitle: L10n.text("重试")) {
                Task { await viewModel.load() }
            }
        } else if viewModel.bookings.isEmpty {
            EmptyState(icon: "calendar.badge.checkmark", title: L10n.text("暂无预约"), message: L10n.text("当前状态下没有预约记录"))
        } else {
            if let failure = viewModel.failure {
                HStack {
                    Text(L10n.lookup(failure.message)).font(AppTypography.caption)
                    Spacer()
                    Button(L10n.text("重试")) { Task { await viewModel.load(page: failure.page) } }
                }.padding(.horizontal, AppSpacing.pageHorizontal).frame(minHeight: 44)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(viewModel.bookings) { booking in
                        NavigationLink {
                            BookingDetailView(bookingId: booking.id)
                        } label: {
                            bookingRow(booking)
                        }
                        .buttonStyle(CardPressButtonStyle())
                        .accessibilityIdentifier("master.booking.\(booking.id)")
                        .onAppear {
                            guard booking.id == viewModel.bookings.last?.id, viewModel.failure == nil,
                                  let page = viewModel.nextPage else { return }
                            Task { await viewModel.load(page: page) }
                        }
                    }
                    if viewModel.isLoading {
                        ProgressView()
                            .tint(.brandDefault)
                            .padding(.vertical, AppSpacing.lg)
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, 70)
            }
            .softScrollEdge(.bottom)
        }
    }

    private func bookingRow(_ booking: Booking) -> some View {
        let badge = booking.statusEnum.badgeInfo
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.lookup(booking.serviceName))
                    .font(AppTypography.body.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                Text("\(booking.bookingDate) \(booking.timeSlot)")
                    .font(AppTypography.caption).monospacedDigit().foregroundStyle(.textSecondary)
                Text([booking.userId.isEmpty ? L10n.text("匿名信众") : booking.userId, booking.templeName]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(AppTypography.caption).foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // 右侧金额和状态
            VStack(alignment: .trailing, spacing: 4) {
                Text(L10n.lookup(booking.orderAmountText))
                    .font(AppTypography.body.weight(.semibold))
                    .monospacedDigit().foregroundStyle(.textPrimary)
                Text(L10n.lookup(badge.text))
                    .font(AppTypography.micro.weight(.medium))
                    .foregroundStyle(badge.color)

            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Divider().padding(.horizontal, AppSpacing.pageHorizontal) }
        .contentShape(Rectangle())
    }
}

#Preview {
    NavigationStack {
        BookingsView()
    }
    .preferredColorScheme(.dark)
}
