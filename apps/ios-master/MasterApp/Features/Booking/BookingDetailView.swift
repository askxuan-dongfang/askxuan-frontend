//
//  BookingDetailView.swift
//  MasterApp
//
//  预约详情：接单、执行、阶段记录与最终回执；由信众确认完成。
//  GET admin/masters/bookings/:id
//  PUT admin/masters/bookings/:id/confirm
//  PUT admin/masters/bookings/:id/start
//

import SwiftUI

@MainActor
final class BookingDetailViewModel: ObservableObject {
    @Published var booking: Booking?
    @Published var isLoading: Bool = false
    @Published var isActionLoading: Bool = false
    @Published var errorMessage: String? = nil
    @Published var successMessage: String? = nil

    let bookingId: String
    private let apiClient: APIClient

    init(bookingId: String, apiClient: APIClient = .shared) {
        self.bookingId = bookingId
        self.apiClient = apiClient
    }

    func load(showLoading: Bool = true) async {
        if showLoading { isLoading = true }
        errorMessage = nil
        do {
            let booking: Booking = try await apiClient.request(.masterBookingDetail(id: bookingId))
            self.booking = booking
        } catch let error as APIError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = "加载失败：\(error.localizedDescription)"
        }
        isLoading = false
    }

    func cancel(reason: String) async {
        guard !isActionLoading, let booking, ["pending", "confirmed", "in_progress"].contains(booking.status) else { return }
        let reason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...255).contains(reason.unicodeScalars.count) else { return }
        isActionLoading = true
        errorMessage = nil
        defer { isActionLoading = false }
        do {
            let response: BookingStatusResponse = try await apiClient.request(.masterBookingCancel(id: booking.id, remark: reason))
            guard response.status == "cancelled" else { await load(); return }
            successMessage = "预约已取消，已支付款项将原路退回。"
            await load()
        } catch { errorMessage = error.localizedDescription }
    }

}

struct BookingDetailView: View {
    let bookingId: String
    @StateObject private var viewModel: BookingDetailViewModel
    @EnvironmentObject private var auth: AuthStore
    @State private var editingReason = false
    @State private var reason = ""

    init(bookingId: String) {
        self.bookingId = bookingId
        _viewModel = StateObject(wrappedValue: BookingDetailViewModel(bookingId: bookingId))
    }

    var body: some View {
        ScrollView {
            if viewModel.isLoading {
                LoadingView(fullScreen: true)
            } else if let booking = viewModel.booking {
                VStack(spacing: AppSpacing.lg) {
                    // 状态头
                    statusHeader(booking)

                    if booking.status == "reviewed" {
                        NavigationLink {
                            ReviewsView(bookingID: booking.id)
                        } label: {
                            Label(L10n.text("查看与回复评价"), systemImage: "star.bubble")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }.buttonStyle(.borderedProminent).accessibilityIdentifier("master.booking.review")
                    }

                    // 服务信息
                    infoCard(title: L10n.text("服务信息"), icon: "sparkles") {
                        infoRow("服务", booking.serviceName)
                        infoRow("寺院", booking.templeName)
                        infoRow("时段", "\(booking.bookingDate)  \(booking.timeSlot)")
                        if let mode = booking.participationMode, ["onsite", "proxy"].contains(mode) {
                            infoRow("办理方式", mode == "onsite" ? "到场" : "代办")
                        }
                        if let channel = booking.paymentChannel, ["mock", "demo_balance"].contains(channel) {
                            infoRow("支付渠道", "演示支付")
                        }
                        infoRow("法师执行费", String(format: "¥%.2f", booking.serviceFee ?? 0))
                        infoRow("寺院服务费与随喜", String(format: "¥%.2f", booking.meritMoney))
                        infoRow("预约合同总额", booking.orderAmountText)
                        let status = booking.paymentStatus ?? "pending"
                        infoRow("支付状态", ["success":"支付成功", "pending":"待支付", "failed":"支付失败",
                                       "refunding":"退款中","refunded":"已退款","closed":"已关闭"][status] ?? status)
                    }

                    // 信众信息
                    infoCard(title: L10n.text("信众信息"), icon: "person") {
                        infoRow("信众ID", booking.userId.isEmpty ? "匿名" : booking.userId)
                        infoRow("备注", booking.note.isEmpty ? "无" : booking.note)
                        infoRow("下单时间", DFDateFormatter.friendly(booking.createdAt))
                    }

                    // 操作按钮
                    if booking.status == "pending_payment" {
                        Text(L10n.text("信众尚未支付，暂不可操作")).foregroundStyle(Color.textSecondary)
                    } else {
                        JourneyRecordPanel(bookingId: bookingId, bookingStatus: booking.status, onStatusChange: { _ in Task { await viewModel.load(showLoading: false) } })
                    }
                    if ["pending","confirmed","in_progress","pending_receipt","completed"].contains(booking.status),
                       let master = auth.masterId {
                        NavigationLink {
                            ChatExperienceView(conversationID: bookingId, role: "master", accountID: master)
                        } label: {
                            Label(L10n.text("联系用户"), systemImage: "bubble.left.and.bubble.right")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }.buttonStyle(.bordered).accessibilityIdentifier("master.booking.chat")
                    }
                    if ["pending","confirmed","in_progress"].contains(booking.status) {
                        cancellation(pending: booking.status == "pending")
                    }
                    if let message = viewModel.errorMessage {
                        Text(L10n.lookup(message)).foregroundStyle(Color.stateError)
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xl)
            } else {
                EmptyState(icon: "exclamationmark.triangle.fill",
                           title: L10n.text("加载失败"),
                           message: viewModel.errorMessage) {
                    Task { await viewModel.load() }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await viewModel.load(showLoading: false) }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("预约详情"))
        .navigationBarTitleDisplayMode(.inline)

        .toolbar(.visible, for: .navigationBar)
        .task { await viewModel.load() }
        .alert(L10n.text("提示"), isPresented: Binding(
            get: { viewModel.successMessage != nil },
            set: { if !$0 { viewModel.successMessage = nil } }
        )) {
            Button(L10n.text("好的")) { viewModel.successMessage = nil }
        } message: {
            Text(L10n.lookup(viewModel.successMessage ?? ""))
        }
    }

    @ViewBuilder
    private func cancellation(pending: Bool) -> some View {
        if editingReason {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.text("请说明原因，信众将看到该说明。已支付款项将原路退回。"))
                    .font(AppTypography.caption).foregroundStyle(Color.textSecondary)
                TextField(L10n.text("填写原因"), text: $reason, axis: .vertical)
                    .lineLimit(3...6).textFieldStyle(.roundedBorder)
                    .onChange(of: reason) { _, value in
                        if value.unicodeScalars.count > 255 { reason = String(value.unicodeScalars.prefix(255)) }
                    }
                HStack {
                    Button(L10n.text("返回")) { editingReason = false }
                    Spacer()
                    Button(L10n.lookup(pending ? "确认驳回" : "确认取消"), role: .destructive) {
                        Task { await viewModel.cancel(reason: reason) }
                    }.disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }.buttonStyle(.bordered)
            }.disabled(viewModel.isActionLoading)
        } else {
            Button(L10n.lookup(pending ? "驳回预约" : "取消预约"), role: .destructive) {
                editingReason = true
            }.frame(minHeight: 44)
        }
    }

    private func statusHeader(_ booking: Booking) -> some View {
        MasterCard(padding: AppSpacing.lg) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.lookup(booking.serviceName))
                        .font(.pageTitle)
                        .foregroundStyle(.textPrimary)
                    Text(L10n.text("单号：\(booking.id)"))
                        .font(AppTypography.caption)
                        .foregroundStyle(.textTertiary)
                }
                Spacer()
                StatusBadge(status: booking.status, kind: .booking)
            }
        }
    }

    private func infoCard<Content: View>(title: String, icon: String,
                                         @ViewBuilder content: () -> Content) -> some View {
        MasterCard(padding: AppSpacing.md) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(AppTypography.body)
                        .foregroundStyle(.accentDefault)
                    Text(L10n.lookup(title))
                        .font(.cardTitle)
                        .foregroundStyle(.textPrimary)
                }
                content()
            }
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        let title = Text(L10n.lookup(label)).font(AppTypography.caption).foregroundStyle(.textSecondary)
        let detail = Text(L10n.lookup(value)).font(AppTypography.body).foregroundStyle(.textPrimary)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                title.fixedSize()
                Spacer(minLength: 0)
                detail.fixedSize().monospacedDigit()
            }
            VStack(alignment: .leading, spacing: 4) {
                title
                detail.fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }


}

#Preview {
    NavigationStack {
        BookingDetailView(bookingId: "B20260630001")
    }
    .preferredColorScheme(.dark)
}
