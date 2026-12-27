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
            bookings = []
            total = nil
            nextPage = nil
            failure = nil
            isLoading = true
        }
    }
    @Published private(set) var bookings: [Booking] = []
    @Published private(set) var isLoading = false
    @Published private(set) var failure: (message: String, page: Int)?
    @Published private(set) var total: Int64?
    private(set) var nextPage: Int?
    private let apiClient: APIClient
    private var generation = 0

    init(date: String? = nil, status: BookingStatus? = nil, apiClient: APIClient = .shared) {
        filter = Filter(status: status ?? (date == nil ? .pending : nil), date: date)
        self.apiClient = apiClient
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
            if page == 1 {
                bookings = resp.list
            } else {
                let existing = Set(bookings.map(\.id))
                bookings.append(contentsOf: resp.list.filter { !existing.contains($0.id) })
            }
            total = resp.total
            nextPage = bookings.count < resp.total ? page + 1 : nil
        } catch {
            guard request == generation, !Task.isCancelled else { return }
            failure = (error.localizedDescription, page)
        }
    }
}

private struct TabFilterItem {
    let title: String
    let status: BookingStatus?
}

struct BookingsView: View {
    @Namespace private var filterSelection
    private let pushed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var viewModel: BookingsViewModel

    private let tabs: [TabFilterItem] = [
        TabFilterItem(title: L10n.text("全部"), status: nil),
        TabFilterItem(title: L10n.text("待处理"), status: .pending),
        TabFilterItem(title: L10n.text("已确认"), status: .confirmed),
        TabFilterItem(title: L10n.text("进行中"), status: .inProgress),
        TabFilterItem(title: L10n.text("待确认回执"), status: .pendingReceipt),
        TabFilterItem(title: L10n.text("已完成"), status: .completed),
        TabFilterItem(title: L10n.text("已取消"), status: .cancelled)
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
            tabFilters
            bookingList
        }
        .background(Color.bgPrimary)
        .toolbar(pushed ? .visible : .hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: viewModel.filter) { await viewModel.load() }
        .refreshable { await viewModel.load() }
    }

    // MARK: - Tab 筛选器

    private var tabFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tabs.indices, id: \.self) { index in
                    let tab = tabs[index]
                    let isSelected = viewModel.filter.status == tab.status
                    Button {
                        if !isSelected { viewModel.filter.status = tab.status }
                    } label: {
                        HStack(spacing: 5) {
                            Text(L10n.lookup(tab.title))
                                .font(AppTypography.supporting.weight(isSelected ? .semibold : .regular))
                            if isSelected, let total = viewModel.total {
                                Text("\(total)")
                                    .font(AppTypography.micro)
                                    .appNumericTransition(value: total)
                                    .monospacedDigit()
                            }
                        }
                        .foregroundStyle(isSelected ? Color.brandDefault : Color.textSecondary)
                        .padding(.horizontal, 8).frame(minHeight: 44)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Rectangle().fill(Color.brandDefault).frame(height: 2)
                                    .matchedGeometryEffect(id: "booking-filter", in: filterSelection)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(CardPressButtonStyle())
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .animation(reduceMotion ? nil : AppMotion.selection, value: viewModel.filter.status)
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, 8)
        }
        .sensoryFeedback(.selection, trigger: viewModel.filter.status)
        .overlay(alignment: .bottom) { Color.borderDefault.frame(height: 1) }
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
