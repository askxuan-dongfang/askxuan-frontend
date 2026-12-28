//
//  ProfileSubPages.swift
//  DongFangApp
//
//  个人中心二级页面集合：14 个二级页面统一存放于本文件，
//  供 ProfileView 的各菜单项 NavigationLink 跳转使用。
//  有服务端契约的页面读取真实 API；尚无个人数据契约的页面只展示空状态。
//

import SwiftUI
import PhotosUI

// MARK: - 1. 订单列表
/// 订单列表：顶部状态筛选 Tab + 订单卡片列表。
/// `initialStatus` 用于从个人中心不同入口直达对应分类。
struct OrderListView: View {
    var initialStatus: String? = nil
    @EnvironmentObject private var authStore: AuthStore
    @State private var selectedTab: String
    @State private var bookings: [Booking] = []
    @State private var shopOrders: [ShopOrder] = []
    @State private var diyOrders: [DiyOrder] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var reviewBooking: Booking?
    @State private var status = ""
    @State private var page = 1
    @State private var total = 0
    private var pageSize: Int { selectedTab == "all" ? 50 : 20 }
    private var query: String { "\(authStore.sessionID)-\(selectedTab)-\(status)-\(page)" }
    private var statusFilters: [(String, String)] {
        switch selectedTab {
        case "booking": [("", "全部"), ("pending_payment", "待付款"), ("pending", "待确认"), ("confirmed", "待执行"),
                         ("in_progress", "执行中"), ("pending_receipt", "待确认回执"), ("completed", "待评价"),
                         ("reviewed", "已评价"), ("cancelled", "已取消")]
        case "shop": [("", "全部"), ("pending_payment", "待付款"), ("paid", "待发货"), ("shipped", "待收货"),
                      ("completed", "已完成"), ("in_return", "售后中"), ("cancelled", "已取消")]
        case "diy": [("", "全部"), ("pending_review", "待处理"), ("in_making", "制作中"), ("awaiting_shipment", "待发货"),
                     ("shipped", "待收货"), ("completed", "已完成"), ("in_return", "售后中"), ("cancelled", "已取消")]
        default: []
        }
    }

    init(initialStatus: String? = nil) {
        self.initialStatus = initialStatus
        _selectedTab = State(initialValue: initialStatus ?? "all")
    }

    private let tabs: [(key: String, title: String)] = [
        ("all", "全部"), ("booking", "服务订单"), ("shop", "商城订单"),
        ("diy", "手串订单")
    ]

    private var isEmpty: Bool {
        switch selectedTab {
        case "booking": return bookings.isEmpty
        case "shop": return shopOrders.isEmpty
        case "diy": return diyOrders.isEmpty
        default: return bookings.isEmpty && shopOrders.isEmpty && diyOrders.isEmpty
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: AppSpacing.md) {
                tabBar
                if selectedTab != "all" {
                    HStack {
                        Picker(L10n.text("订单状态"), selection: $status) {
                            ForEach(statusFilters, id: \.0) { filter in Text(L10n.lookup(filter.1)).tag(filter.0) }
                        }.onChange(of: status) { _, _ in page = 1 }
                        Spacer()
                        Text(L10n.text("\(total)单")).monospacedDigit().appNumericTransition(value: total)
                    }
                }
                if isLoading && isEmpty {
                    ProgressView(L10n.text("正在加载订单"))
                        .tint(Color.accentDefault)
                        .frame(height: 320)
                } else if isEmpty {
                    DFEmptyState(icon: "doc.text", title: L10n.text("暂无订单"), subtitle: L10n.text("去首页看看吧"))
                        .frame(height: 320)
                } else {
                    orderContent
                }
                if selectedTab != "all" && (page > 1 || total > pageSize) {
                    HStack {
                        Button(L10n.text("上一页")) { page -= 1 }.disabled(page == 1)
                        Spacer()
                        Text(L10n.text("第 \(page) 页")).monospacedDigit().appNumericTransition(value: page)
                        Spacer()
                        Button(L10n.text("下一页")) { page += 1 }.disabled(page * pageSize >= total)
                    }.buttonStyle(.bordered).disabled(isLoading)
                }
                Spacer(minLength: AppSpacing.xl)
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.top, AppSpacing.md)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("订单中心"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: query) { await loadOrders(reset: true) }
        .refreshable { await loadOrders() }
        .sheet(item: $reviewBooking) { booking in
            BookingReviewSheet(booking: booking) {
                reviewBooking = nil
                Task { await loadOrders() }
            }
        }
        .alert(L10n.text("订单加载失败"), isPresented: .init(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button(L10n.text("知道了"), role: .cancel) {}
        } message: {
            Text(L10n.lookup(errorMessage ?? ""))
        }
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppSpacing.sm) {
                ForEach(tabs, id: \.key) { tab in
                    Button {
                        guard selectedTab != tab.key else { return }
                        AppMotion.perform { selectedTab = tab.key; status = ""; page = 1 }
                    } label: { Text(L10n.lookup(tab.title))
                        .font(AppTypography.supporting.weight(selectedTab == tab.key ? .semibold : .regular))
                        .foregroundStyle(selectedTab == tab.key ? Color.accentDefault : Color.textTertiary)
                        .padding(.horizontal, AppSpacing.md)
                        .padding(.vertical, AppSpacing.sm)
                        .background(selectedTab == tab.key ? Color.bgTertiary : Color.bgSecondary)
                        .overlay(
                            Capsule().stroke(selectedTab == tab.key ? Color.borderDefault : Color.clear, lineWidth: 1)
                        )
                        .clipShape(Capsule())
                        .contentShape(Capsule())
                        .frame(minHeight: 44)
                    }.buttonStyle(.plain).accessibilityAddTraits(selectedTab == tab.key ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder
    private var orderContent: some View {
        if selectedTab == "all" || selectedTab == "booking" {
            orderSectionTitle("服务与预约", count: bookings.count)
            ForEach(bookings) { booking in
                VStack(spacing: AppSpacing.sm) {
                    NavigationLink {
                        CustomerBookingDetailView(bookingId: booking.id)
                    } label: {
                        orderCard(
                            icon: "calendar",
                            title: booking.serviceName.isEmpty ? L10n.text("预约服务") : booking.serviceName,
                            desc: [booking.templeName, booking.masterName, booking.bookingDate].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                            amount: booking.orderAmountText,
                            number: booking.id, kind: "booking", statusCode: booking.status, status: booking.statusDisplayText
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("customer.booking.\(booking.id)")
                    if booking.statusEnum == .completed {
                        Button {
                            reviewBooking = booking
                        } label: {
                            Label(L10n.text("评价本次服务"), systemImage: "star.bubble")
                                .font(AppTypography.supporting.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                        }
                        .buttonStyle(SecondaryActionButtonStyle())
                        .tint(Color.accentDefault)
                    }
                }
            }
        }
        if selectedTab == "all" || selectedTab == "shop" {
            orderSectionTitle("商城订单", count: shopOrders.count)
            ForEach(shopOrders) { order in
                NavigationLink {
                    ShopOrderDetailView(orderId: order.id)
                } label: {
                    orderCard(
                        icon: "bag",
                        title: order.items?.first?.productName ?? L10n.text("商城订单 \(order.orderNo)"),
                        desc: order.orderNo,
                        amount: String(format: "¥%.2f", order.payAmount),
                        number: order.orderNo, kind: "shop_order", statusCode: order.status, status: order.statusText
                    )
                }
                .buttonStyle(.plain)
            }
        }
        if selectedTab == "all" || selectedTab == "diy" {
            orderSectionTitle("DIY 手串", count: diyOrders.count)
            ForEach(diyOrders) { order in
                let summary = DiyOrderSummary(order: order)
                NavigationLink {
                    CustomerDiyOrderDetailView(orderId: order.id)
                } label: {
                    orderCard(
                        icon: "circle.grid.2x2",
                        title: summary.title.isEmpty ? L10n.text("专属定制手串") : summary.title,
                        desc: summary.rows.isEmpty ? (order.source == "design_square" ? "设计广场下单" : "自定义设计")
                            : summary.rows.prefix(3).map(\.name).joined(separator: " · "),
                        amount: order.totalFeeText,
                        number: order.orderNo, kind: "diy_order", statusCode: order.status, status: order.statusDisplayText
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func orderSectionTitle(_ title: String, count: Int) -> some View {
        HStack {
            Text(L10n.lookup(title))
                .font(AppTypography.body.weight(.semibold))
                .foregroundStyle(Color.textPrimary)
            Spacer()
            Text(L10n.text("\(count)单"))
                .font(AppTypography.caption)
                .foregroundStyle(Color.textTertiary)
        }
        .padding(.top, AppSpacing.sm)
    }

    private func orderCard(icon: String, title: String, desc: String, amount: String, number: String, kind: String, statusCode: String, status: String) -> some View {
        let statusColor: Color = switch statusCode {
        case "completed", "reviewed": .stateSuccess
        case "cancelled", "refunded": .textSecondary
        default: .accentDefault
        }
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Text(L10n.text("订单 \(number)"))
                    .font(AppTypography.micro).foregroundStyle(Color.textSecondary)
                    .monospacedDigit().lineLimit(1)
                Spacer(minLength: 4)
                Text(L10n.lookup(status)).font(AppTypography.micro)
                    .foregroundStyle(statusColor).padding(.horizontal, 9).padding(.vertical, 5)
                    .background(statusColor.opacity(0.08), in: Capsule())
            }
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 24))
                    .foregroundStyle(Color.accentDefault)
                    .frame(width: 64, height: 64)
                    .background(Color.bgTertiary, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.lookup(title)).font(AppTypography.body.weight(.semibold))
                        .foregroundStyle(Color.textPrimary).lineLimit(2)
                    if !desc.isEmpty {
                        Text(L10n.lookup(desc)).font(AppTypography.caption)
                            .foregroundStyle(Color.textSecondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            GrowthOrderPriceView(kind: kind, number: number)
            Rectangle().fill(Color.borderDivider).frame(height: 1)
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.text("订单金额")).font(AppTypography.caption).foregroundStyle(Color.textSecondary)
                Text(amount).font(AppTypography.title(22)).foregroundStyle(Color.accentDefault).monospacedDigit()
                Spacer(minLength: 6)
                Label(L10n.text("订单详情"), systemImage: "chevron.right")
                    .labelStyle(.titleAndIcon).font(AppTypography.caption).foregroundStyle(Color.textPrimary)
            }
        }
        .padding(18)
        .background(Color.bgSecondary, in: RoundedRectangle(cornerRadius: 18))
    }

    @MainActor
    private func loadOrders(reset: Bool = false) async {
        guard reset || !isLoading else { return }
        let requested = query
        if reset { bookings = []; shopOrders = []; diyOrders = []; total = 0 }
        isLoading = true
        defer { if requested == query { isLoading = false } }
        errorMessage = nil
        var failures: [String] = []

        if selectedTab == "all" || selectedTab == "booking" {
          do {
            let response: PageResponse<Booking> = try await APIClient.shared.request(
                .bookings(userId: nil, status: status, page: page, size: pageSize)
            )
            guard requested == query, !Task.isCancelled else { return }
            bookings = response.list
            total = response.total
          } catch {
            guard requested == query, !Task.isCancelled else { return }
            bookings = []
            failures.append("预约")
          }
        }
        if selectedTab == "all" || selectedTab == "shop" {
          do {
            let response: PageResponse<ShopOrder> = try await APIClient.shared.request(
                .shopOrders(status: status, page: page, size: pageSize)
            )
            guard requested == query, !Task.isCancelled else { return }
            shopOrders = response.list
            total = response.total
          } catch {
            guard requested == query, !Task.isCancelled else { return }
            shopOrders = []
            failures.append("商城")
          }
        }
        if selectedTab == "all" || selectedTab == "diy" {
          do {
            let response: PageResponse<DiyOrder> = try await APIClient.shared.request(
                .diyOrders(userId: authStore.userId, status: status, page: page, size: pageSize)
            )
            guard requested == query, !Task.isCancelled else { return }
            diyOrders = response.list
            total = response.total
          } catch {
            guard requested == query, !Task.isCancelled else { return }
            diyOrders = []
            failures.append("DIY")
          }
        }

        if !failures.isEmpty {
            errorMessage = "未能加载：\(failures.joined(separator: "、"))订单"
        }
    }
}

struct CustomerBookingDetailView: View {
    @State private var confirmCancel = false
    @State private var busy = false
    @State private var review: BookingReview?
    @State private var showReview = false
    @State private var reviewLoaded = false
    @State private var openedReview = false
    let bookingId: String
    var requestReview = false
    @State private var booking: Booking?
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let booking {
                List {
                    Section(L10n.text("预约")) {
                        detailRow("预约单号", booking.id)
                        detailRow("状态", booking.statusDisplayText)
                        detailRow("寺院", booking.templeName ?? booking.templeId)
                        detailRow("大师", booking.masterId.isEmpty ? "全院执行" : booking.masterName ?? booking.masterId)
                        detailRow("服务", booking.serviceName)
                        detailRow("日期", booking.bookingDate)
                        detailRow("时段", booking.timeSlot)
                        if let mode = booking.modeLabel { detailRow("办理方式", mode) }
                    }
                    if let errorMessage { Section { Text(L10n.lookup(errorMessage)).foregroundStyle(.red) } }
                    Section {
                        if booking.hasConversation {
                            NavigationLink(booking.status == "cancelled" ? L10n.text("查看沟通记录") : booking.masterId.isEmpty ? L10n.text("联系寺院") : L10n.text("联系法师")) {
                                ChatExperienceView(conversationID: booking.id, role: "customer", accountID: AuthStore.shared.userId)
                            }.accessibilityIdentifier("customer.booking.chat")
                        }
                        if booking.status == "pending_payment" {
                            if let deadline = booking.paymentExpireTime, !deadline.isEmpty { Text(L10n.text("支付截止时间：\(deadline)")) }
                            Button(L10n.text("继续支付")) { Task { await act(cancel: false) } }
                        }
                        if booking.canCancel {
                            Button(L10n.text("取消预约"), role: .destructive) { confirmCancel = true }
                        }
                    }.disabled(busy)
                    if let review {
                        Section(L10n.text("我的评价")) {
                            Text(String(repeating: "★", count: min(5, max(0, review.rating)))).foregroundStyle(Color.stateWarning)
                            Text(review.content)
                            ReviewPhotos(urls: review.images)
                            if !review.masterReply.isEmpty {
                                VStack(alignment: .leading, spacing: 6) {
                                    Label(L10n.text("服务方回复"), systemImage: "arrowshape.turn.up.left")
                                        .font(.footnote.weight(.medium)).foregroundStyle(Color.accentDefault)
                                    Text(review.masterReply).textSelection(.enabled)
                                }.accessibilityIdentifier("customer.booking.reply")
                            }
                            if !review.createTime.isEmpty { Text(review.createTime).font(.caption).foregroundStyle(.secondary) }
                        }
                    } else if reviewLoaded && booking.status == "completed" {
                        Button(L10n.text("评价本次体验"), systemImage: "star.bubble") { showReview = true }
                            .accessibilityIdentifier("customer.booking.review")
                    }
                    Section(L10n.text("服务进度与回执")) {
                        JourneyRecordPanel(bookingId: bookingId, bookingStatus: booking.status, onStatusChange: { _ in Task { await load() } })
                            .buttonStyle(.borderless)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }
                    Section(L10n.text("费用与备注")) {
                        detailRow("预约合同总额", booking.orderAmountText)
                        detailRow("法师执行费", String(format: "¥%.2f", booking.serviceFee ?? 0))
                        detailRow("寺院服务费与随喜", String(format: "¥%.2f", booking.meritMoney))
                        if let status = booking.paymentStatusText { detailRow("支付状态", status) }
                        if let channel = booking.paymentChannelText { detailRow("支付渠道", channel) }
                        if let number = booking.paymentNo, !number.isEmpty { detailRow("支付单号", number).textSelection(.enabled) }
                        if !booking.createdAt.isEmpty { detailRow("下单时间", String(booking.createdAt.prefix(19)).replacingOccurrences(of: "T", with: " ")) }
                        GrowthOrderPriceView(kind: "booking", number: booking.id)
                        if !booking.note.isEmpty {
                            Text(booking.note).foregroundStyle(Color.textSecondary)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            } else if let errorMessage {
                VStack {
                    DFEmptyState(icon: "exclamationmark.triangle", title: L10n.text("预约加载失败"), subtitle: errorMessage)
                    Button(L10n.text("重新加载")) { Task { await load() } }.buttonStyle(.bordered).padding()
                }
            } else {
                DFLoadingView()
            }
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("预约详情"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { if !busy { await load() } }
        .confirmationDialog(L10n.text("确定要取消该预约吗？取消后不可恢复。"), isPresented: $confirmCancel, titleVisibility: .visible) {
            Button(L10n.text("确认取消"), role: .destructive) { Task { await act(cancel: true) } }
            Button(L10n.text("返回"), role: .cancel) {}
        }
        .sheet(isPresented: $showReview) {
            if let booking {
                BookingReviewSheet(booking: booking) {
                    showReview = false
                    Task { await load() }
                }
            }
        }
    }

    private func act(cancel: Bool) async {
        guard !busy, let booking else { return }
        busy = true
        defer { busy = false }
        do {
            if cancel && booking.canCancel {
                let _: EmptyResponse = try await APIClient.shared.request(.updateBookingStatus(id: bookingId, status: "cancelled"))
            } else if !cancel && booking.status == "pending_payment" {
                _ = try await CashCheckout.pay("booking", bookingId)
                let _: CreateBookingResponse = try await CashAPI.request("bookings/\(bookingId)/pay", body: [:])
            }
            await load()
        } catch { errorMessage = error.localizedDescription }
    }

    @MainActor
    private func load() async {
        do {
            errorMessage = nil
            reviewLoaded = false
            booking = try await APIClient.shared.request(.bookingById(bookingId))
            if booking?.status == "completed" || booking?.status == "reviewed" {
                do {
                    review = try await APIClient.shared.request(.bookingReviewById(bookingId))
                } catch APIError.serverError(40409, _) { review = nil }
                reviewLoaded = true
                if requestReview, !openedReview, booking?.status == "completed", review == nil {
                    openedReview = true
                    showReview = true
                }
            } else { review = nil }
        } catch {
            if !Task.isCancelled { errorMessage = error.localizedDescription }
        }
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(L10n.lookup(label)).foregroundStyle(Color.textSecondary)
            Spacer()
            Text(L10n.lookup(value.isEmpty ? "—" : value))
                .foregroundStyle(Color.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct CustomerDiyOrderDetailView: View {
    let orderId: Int64
    @State private var order: DiyOrder?
    @State private var busy=false
    @State private var confirmReceipt=false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let order {
                let summary = DiyOrderSummary(order: order)
                List {
                    Section(L10n.text("制作与交付")) {
                        if !summary.title.isEmpty { Text(summary.title).font(.headline) }
                        if let logistics = order.logistics, !logistics.trackingNo.isEmpty {
                            Label("\(logistics.expressCompany) · \(logistics.trackingNo)", systemImage: "shippingbox")
                                .textSelection(.enabled)
                        }
                        Text(L10n.text("选材 → 审核 → 制作 → 开光（选购）→ 发货 → 收货")).font(AppTypography.caption).foregroundStyle(Color.accentDefault)
                        if let errorMessage {Text(L10n.lookup(errorMessage)).foregroundStyle(.red)}
                        if order.status == "completed" {
                            NavigationLink(L10n.text("评价本次体验")) { NativeOrderReview(kind: "diy_order", orderID: order.id) }
                        }
                        if order.status=="shipped" {Button(L10n.text("确认收到作品")){confirmReceipt=true}.disabled(busy)}
                        if order.canPay {Button(L10n.text("继续支付")){Task{await act(false)}}.disabled(busy)}
                        Button(L10n.text("刷新制作进度")){Task{await load()}}.disabled(busy)
                    }
                    Section(L10n.text("订单")) {
                        detailRow("订单号", order.orderNo)
                        detailRow("状态", order.statusDisplayText)
                        if let created = order.createTime, !created.isEmpty {
                            detailRow("下单时间", String(created.prefix(16)).replacingOccurrences(of: "T", with: " "))
                        }
                        detailRow("支付 / 退款", ["success":"已支付","pending":"待支付","refunding":"退款中","refunded":"已退款"][order.paymentStatus ?? "pending"] ?? "待确认")
                        detailRow("材料费", String(format: "¥%.2f", order.materialFee))
                        detailRow(order.consecrationService == nil ? "加持费" : "开光服务", String(format: "¥%.2f", order.blessFee))
                        if let service = order.consecrationService { detailRow("开光提供方", service.providerName) }
                        detailRow("合计", String(format: "¥%.2f", order.totalFee))
                        GrowthOrderPriceView(kind: "diy_order", number: order.orderNo)
                    }
                    DiyConsecrationSection(order: order)
                    Section(L10n.lookup(summary.priced ? "材料明细" : "设计材料")) {
                        if summary.rows.isEmpty {
                            Text(L10n.text("此订单暂无材料明细记录。")).foregroundStyle(.secondary)
                        }
                        ForEach(Array(summary.rows.enumerated()), id: \.offset) { _, item in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(L10n.lookup(item.name))
                                    let quantity = item.quantity.map { "× \($0)" } ?? L10n.text("数量待补充")
                                    Text([item.spec, quantity].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(AppTypography.caption).foregroundStyle(Color.textTertiary)
                                }
                                Spacer()
                                if let subtotal = item.subtotal {
                                    Text(String(format: "¥%.2f", subtotal)).monospacedDigit()
                                }
                            }
                        }
                        if !summary.priced && !summary.rows.isEmpty {
                            Text(L10n.text("材料来自下单时的设计记录，费用以上方订单金额为准。"))
                                .font(.footnote).foregroundStyle(Color.textSecondary)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            } else if let errorMessage {
                DFEmptyState(icon: "exclamationmark.triangle", title: L10n.text("DIY 订单加载失败"), subtitle: errorMessage)
            } else {
                DFLoadingView()
            }
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("DIY 订单详情"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }.refreshable{await load()}
        .alert(L10n.text("确认已收到定制作品？"),isPresented:$confirmReceipt){Button(L10n.text("返回"),role:.cancel){};Button(L10n.text("确认收货")){Task{await act(true)}}}
    }

    @MainActor
    private func load() async {
        do {
            errorMessage = nil
            order = try await APIClient.shared.request(.diyOrderById(orderId))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor private func act(_ confirm:Bool) async {
        guard !busy,let order else{return};busy=true;defer{busy=false}
        do {
            if confirm { let _: DiyOrder = try await APIClient.shared.request(.diyOrderConfirm(orderId)) }
            else { _ = try await CashCheckout.pay("diy_order", order.orderNo) }
            await load()
        } catch { errorMessage = error.localizedDescription }
    }
    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(L10n.lookup(label)).foregroundStyle(Color.textSecondary)
            Spacer()
            Text(L10n.lookup(value)).foregroundStyle(Color.textPrimary)
        }
    }
}

private struct BookingReviewSheet: View {
    let booking: Booking
    let onSubmitted: () -> Void

    @State private var photos = [PhotosPickerItem]()
    @State private var rating = 0
    @State private var content = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(L10n.text("本次服务")) {
                    Text(L10n.lookup(booking.serviceName))
                    Text([booking.templeName, booking.masterName].compactMap { $0 }.joined(separator: " · "))
                        .foregroundStyle(Color.textSecondary)
                }
                ReviewFields(rating: $rating, text: $content, photos: $photos)
                    .disabled(isSubmitting)
            }
            .scrollDismissesKeyboard(.interactively)
            .interactiveDismissDisabled(isSubmitting)
            .workspaceTitle(L10n.text("服务评价"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("取消")) { dismiss() }.disabled(isSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.lookup(isSubmitting ? "正在提交…" : "提交评价")) { Task { await submit() } }
                        .disabled(isSubmitting || rating == 0 || content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("customer.review.submit")
                }
            }
            .alert(L10n.text("提交失败"), isPresented: .init(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button(L10n.text("知道了"), role: .cancel) {}
            } message: {
                Text(L10n.lookup(errorMessage ?? ""))
            }
        }
    }

    @MainActor
    private func submit() async {
        guard !isSubmitting else { return }
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard rating > 0, !text.isEmpty else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let owner = AuthStore.shared.sessionID
            let imageURLs = try await ReviewPhotoPicker.upload(photos)
            guard AuthStore.shared.sessionID == owner else { throw CancellationError() }
            let request = BookingReviewCreateRequest(rating: rating, content: text, images: imageURLs)
            let _: BookingReviewCreateResponse = try await APIClient.shared.request(
                .bookingReviewCreate(id: booking.id, request))
            onSubmitted()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 2. 收藏列表
struct FavoritesView: View {
    private enum Section: String, CaseIterable, Identifiable {
        case masters = "法师"
        case temples = "寺院"
        case products = "商品"
        var id: String { rawValue }
    }

    @State private var section: Section = .masters
    @State private var masters: [Master] = []
    @State private var temples: [Temple] = []
    @State private var products: [ShopProduct] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            Picker(L10n.text("收藏分类"), selection: $section) {
                ForEach(Section.allCases) { s in
                    Text(L10n.lookup(s.rawValue)).tag(s)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, AppSpacing.lg)
            .padding(.vertical, AppSpacing.sm)

            Group {
                if isLoading && isEmpty {
                    ProgressView(L10n.text("正在加载收藏"))
                        .tint(Color.accentDefault)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if isEmpty {
                    DFEmptyState(icon: emptyIcon, title: L10n.text("暂无收藏"),
                                 subtitle: errorMessage ?? emptySubtitle)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            switch section {
                            case .masters:
                                ForEach(masters) { master in
                                    NavigationLink {
                                        MasterProfileView(masterId: master.id)
                                    } label: {
                                        masterRow(master)
                                    }
                                    .buttonStyle(.plain)
                                }
                            case .temples:
                                ForEach(temples) { temple in
                                    NavigationLink {
                                        TempleDetailView(templeId: temple.id, templeName: temple.name)
                                    } label: {
                                        templeRow(temple)
                                    }
                                    .buttonStyle(.plain)
                                }
                            case .products:
                                ForEach(products) { product in
                                    NavigationLink {
                                        ShopProductDetailView(product: product)
                                    } label: {
                                        productRow(product)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("我的收藏"))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
    }

    private var isEmpty: Bool {
        switch section {
        case .masters:   return masters.isEmpty
        case .temples:   return temples.isEmpty
        case .products:  return products.isEmpty
        }
    }

    private var emptyIcon: String {
        switch section {
        case .masters:   return "heart"
        case .temples:   return "building.columns"
        case .products:  return "bag"
        }
    }

    private var emptySubtitle: String {
        switch section {
        case .masters:   return "在法师主页点击关注后，会显示在这里"
        case .temples:   return "在寺院详情页点击收藏后，会显示在这里"
        case .products:  return "在商品详情页点击收藏后，会显示在这里"
        }
    }

    private func load() async {
        if masters.isEmpty && temples.isEmpty && products.isEmpty { isLoading = true }
        errorMessage = nil
        // 三类收藏并行加载
        async let m: FollowedMastersResponse? = try? APIClient.shared.request(.communityMyFollowing)
        async let t: TempleFavoritesResponse? = try? APIClient.shared.request(.templeFavorites)
        async let pr: ProductFavoritesResponse? = try? APIClient.shared.request(.productFavorites)
        let (mResp, tResp, prResp) = await (m, t, pr)

        if let ids = mResp?.list {
            let details = await withTaskGroup(of: (String, Master?).self) { group -> [Master] in
                for id in ids {
                    group.addTask {
                        let master: Master? = try? await APIClient.shared.request(.masterById(id))
                        return (id, master)
                    }
                }
                var byId: [String: Master] = [:]
                for await (id, master) in group {
                    if let master { byId[id] = master }
                }
                return ids.compactMap { byId[$0] }
            }
            masters = details
        }
        if let tResp { temples = tResp.list }
        if let prResp { products = prResp.list }
        if !Task.isCancelled && (mResp == nil || tResp == nil || prResp == nil) {
            errorMessage = L10n.text("部分收藏未能加载，请重试。")
        }
        isLoading = false
    }

    // MARK: - 行视图
    private func masterRow(_ master: Master) -> some View {
        HStack(spacing: 12) {
            RemoteAvatar(urlString: master.avatar, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.lookup(master.dharmaName))
                    .font(AppTypography.body.weight(.semibold))
                    .foregroundStyle(Color.textPrimary)
                Text(master.templeName)
                    .font(AppTypography.caption)
                    .foregroundStyle(Color.textTertiary)
            }
            Spacer()
            chevron
        }
        .rowStyle()
    }

    private func templeRow(_ temple: Temple) -> some View {
        HStack(spacing: 12) {
            RemoteImage(urlString: temple.coverImage, placeholderIcon: "building.columns.fill")
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.lookup(temple.name))
                    .font(AppTypography.body.weight(.semibold))
                    .foregroundStyle(Color.textPrimary)
                Text("\(temple.region) · \(temple.sect)")
                    .font(AppTypography.caption)
                    .foregroundStyle(Color.textTertiary)
            }
            Spacer()
            chevron
        }
        .rowStyle()
    }

    private func productRow(_ product: ShopProduct) -> some View {
        HStack(spacing: 12) {
            RemoteImage(urlString: product.mainImage, placeholderIcon: "bag.fill")
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.lookup(product.name))
                    .font(AppTypography.body.weight(.semibold))
                    .foregroundStyle(Color.textPrimary)
                Text("¥\(product.price, specifier: "%.2f")")
                    .font(AppTypography.caption)
                    .foregroundStyle(Color.brandDefault)
            }
            Spacer()
            chevron
        }
        .rowStyle()
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(AppTypography.caption.weight(.semibold))
            .foregroundStyle(Color.textTertiary)
    }
}

private extension View {
    func rowStyle() -> some View {
        self
            .padding(.horizontal, AppSpacing.lg)
            .padding(.vertical, 12)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.borderDivider)
                    .frame(height: 1)
                    .padding(.leading, AppSpacing.lg + 48 + 12)
            }
            .contentShape(Rectangle())
    }
}

// MARK: - 3. 收货地址列表
struct AddressListView: View {
    @State private var addresses: [UserAddress] = []
    @State private var editingAddress: UserAddress?
    @State private var showingCreate = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading && addresses.isEmpty {
                ProgressView(L10n.text("正在加载地址"))
                    .tint(Color.accentDefault)
            } else if addresses.isEmpty {
                DFEmptyState(icon: "mappin.and.ellipse", title: L10n.text("暂无收货地址"), subtitle: L10n.text("点击右上角添加地址"))
            } else {
                List {
                    ForEach(addresses) { addr in
                        Button {
                            editingAddress = addr
                        } label: {
                            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                                HStack(spacing: AppSpacing.sm) {
                                    Text(L10n.lookup(addr.name))
                                        .font(AppTypography.body.weight(.semibold))
                                        .foregroundStyle(Color.textPrimary)
                                    Text(L10n.lookup(addr.maskedPhone))
                                        .font(AppTypography.supporting)
                                        .foregroundStyle(Color.textTertiary)
                                    if addr.isDefault {
                                        Text(L10n.text("默认"))
                                            .font(AppTypography.micro.weight(.medium))
                                            .foregroundStyle(Color.white)
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Color.brandDefault)
                                            .clipShape(Capsule())
                                    }
                                    Spacer()
                                    Image(systemName: "square.and.pencil")
                                        .font(AppTypography.body)
                                        .foregroundStyle(Color.accentDefault)
                                }
                                Text(L10n.lookup(addr.fullAddress))
                                    .font(AppTypography.supporting)
                                    .foregroundStyle(Color.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, AppSpacing.sm)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.bgSecondary)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                Task { await deleteAddress(addr) }
                            } label: {
                                Label(L10n.text("删除"), systemImage: "trash")
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .refreshable { await loadAddresses() }
            }
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("收货地址"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingCreate = true
                } label: {
                    Image(systemName: "plus")
                        .font(AppTypography.reading.weight(.semibold))
                        .foregroundStyle(Color.accentDefault)
                }
            }
        }
        .task { await loadAddresses() }
        .sheet(isPresented: $showingCreate) {
            NavigationStack {
                AddressEditorView(address: nil) {
                    showingCreate = false
                    Task { await loadAddresses() }
                }
            }
        }
        .sheet(item: $editingAddress) { address in
            NavigationStack {
                AddressEditorView(address: address) {
                    editingAddress = nil
                    Task { await loadAddresses() }
                }
            }
        }
        .alert(L10n.text("地址操作失败"), isPresented: .init(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button(L10n.text("知道了"), role: .cancel) {}
        } message: {
            Text(L10n.lookup(errorMessage ?? ""))
        }
    }

    @MainActor
    private func loadAddresses() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let response: ListResponse<UserAddress> = try await APIClient.shared.request(.addressList)
            addresses = response.list
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func deleteAddress(_ address: UserAddress) async {
        do {
            let _: AddressDeleteResponse = try await APIClient.shared.request(.addressDelete(address.id))
            addresses.removeAll { $0.id == address.id }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct AddressDeleteResponse: Decodable {
    let deleted: Bool
}

struct AddressCreateResponse: Decodable {
    let id: Int64
}

private struct AddressEditorView: View {
    let address: UserAddress?
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var phone: String
    @State private var province: String
    @State private var city: String
    @State private var district: String
    @State private var detail: String
    @State private var isDefault: Bool
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(address: UserAddress?, onSaved: @escaping () -> Void) {
        self.address = address
        self.onSaved = onSaved
        _name = State(initialValue: address?.name ?? "")
        _phone = State(initialValue: address?.phone ?? "")
        _province = State(initialValue: address?.province ?? "")
        _city = State(initialValue: address?.city ?? "")
        _district = State(initialValue: address?.district ?? "")
        _detail = State(initialValue: address?.detail ?? "")
        _isDefault = State(initialValue: address?.isDefault ?? false)
    }

    var body: some View {
        Form {
            Section(L10n.text("联系人")) {
                TextField(L10n.text("姓名"), text: $name)
                TextField(L10n.text("手机号"), text: $phone)
                    .keyboardType(.phonePad)
            }
            Section(L10n.text("所在地区")) {
                TextField(L10n.text("省份"), text: $province)
                TextField(L10n.text("城市"), text: $city)
                TextField(L10n.text("区县"), text: $district)
                TextField(L10n.text("详细地址"), text: $detail, axis: .vertical)
                    .lineLimit(2...4)
            }
            Section {
                Toggle(L10n.text("设为默认地址"), isOn: $isDefault)
                    .tint(Color.brandDefault)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.lookup(address == nil ? L10n.text("新增地址") : L10n.text("编辑地址")))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L10n.text("取消")) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(L10n.lookup(isSaving ? L10n.text("保存中") : L10n.text("保存"))) {
                    Task { await save() }
                }
                .disabled(isSaving || !isValid)
            }
        }
        .alert(L10n.text("保存失败"), isPresented: .init(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button(L10n.text("知道了"), role: .cancel) {}
        } message: {
            Text(L10n.lookup(errorMessage ?? ""))
        }
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        phone.count >= 7 && !detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @MainActor
    private func save() async {
        guard isValid else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            if let address {
                let request = AddressUpdateRequest(
                    name: name, phone: phone, province: province, city: city,
                    district: district, detail: detail, isDefault: isDefault
                )
                let _: UserAddress = try await APIClient.shared.request(.addressUpdate(id: address.id, request))
            } else {
                let request = AddressCreateRequest(
                    name: name, phone: phone, province: province, city: city,
                    district: district, detail: detail, isDefault: isDefault
                )
                let _: AddressCreateResponse = try await APIClient.shared.request(.addressCreate(request))
            }
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 4. 我的评价
struct ReviewListView: View {
    @EnvironmentObject private var authStore: AuthStore
    @State private var reviews: [UserReview] = []
    @State private var reviewPage = 1
    @State private var totalReviews = 0
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: AppSpacing.md) {
                if isLoading && reviews.isEmpty {
                    ProgressView(L10n.text("正在加载评价"))
                        .tint(Color.accentDefault)
                        .frame(height: 300)
                } else if reviews.isEmpty {
                    DFEmptyState(icon: "star", title: L10n.text("暂无评价"), subtitle: L10n.text("完成服务后可提交评价"))
                        .frame(height: 300)
                }
                ForEach(reviews) { item in
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        HStack {
                            Text(L10n.lookup(targetName(item)))
                                .font(AppTypography.body.weight(.medium))
                                .foregroundStyle(Color.textPrimary)
                            Spacer()
                            HStack(spacing: 2) {
                                ForEach(0..<5, id: \.self) { i in
                                    Image(systemName: i < item.rating ? "star.fill" : "star")
                                        .font(AppTypography.micro)
                                        .foregroundStyle(Color.stateWarning)
                                }
                            }
                        }
                        Text(item.content)
                            .font(AppTypography.supporting)
                            .foregroundStyle(Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        ReviewPhotos(urls: item.imageURLs)
                        if let reply = item.masterReply, !reply.isEmpty {
                            Text(L10n.text("服务方回复") + " · " + reply).font(.footnote)
                        }
                        if item.targetType == "booking" {
                            NavigationLink(L10n.text("查看关联预约")) { CustomerBookingDetailView(bookingId: item.targetId) }
                        } else if let id = Int64(item.targetId), item.targetType == "shop_order" {
                            NavigationLink(L10n.text("查看商城订单")) { ShopOrderDetailView(orderId: id) }
                        } else if let id = Int64(item.targetId), item.targetType == "diy_order" {
                            NavigationLink(L10n.text("查看手串订单")) { CustomerDiyOrderDetailView(orderId: id) }
                        }
                        Text(L10n.lookup(item.createTime))
                            .font(AppTypography.micro)
                            .foregroundStyle(Color.textTertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppSpacing.md)
                    .background(Color.bgSecondary)
                    .cornerRadius(AppRadius.lg)
                }
                if reviews.count < totalReviews {
                    Button(L10n.text("加载更多")) { Task { await loadReviews(more: true) } }.disabled(isLoading)
                }
                Spacer(minLength: AppSpacing.xl)
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.top, AppSpacing.md)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("我的评价"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadReviews() }
        .refreshable { await loadReviews() }
        .alert(L10n.text("评价加载失败"), isPresented: .init(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button(L10n.text("知道了"), role: .cancel) {}
        } message: {
            Text(L10n.lookup(errorMessage ?? ""))
        }
    }

    private func targetName(_ review: UserReview) -> String {
        let type: String
        switch review.targetType {
        case "master": type = "法师"
        case "temple": type = "寺院"
        case "product", "shop_order": type = "商城购物"
        case "diy_order": type = "手串定制"
        default: type = "服务"
        }
        return "\(type) · \(review.targetId)"
    }

    @MainActor
    private func loadReviews(more: Bool = false) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let response: PageResponse<UserReview> = try await APIClient.shared.request(
                .reviews(userId: authStore.userId, page: more ? reviewPage + 1 : 1, size: 20)
            )
            reviews = more ? reviews + response.list : response.list
            reviewPage = response.page
            totalReviews = response.total
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 6. 优惠券
struct CouponView: View {
    @State private var coupons: [UserCoupon] = []
    @State private var page = 1
    @State private var hasMore = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: AppSpacing.md) {
                if isLoading && coupons.isEmpty {
                    ProgressView(L10n.text("正在加载优惠券"))
                        .tint(Color.accentDefault)
                        .frame(height: 300)
                } else if coupons.isEmpty {
                    DFEmptyState(icon: "ticket", title: L10n.text("暂无优惠券"), subtitle: L10n.text("可在活动页面领取优惠券"))
                        .frame(height: 300)
                }
                ForEach(coupons) { item in
                    HStack(spacing: 0) {
                        VStack(spacing: 2) {
                            Text(L10n.lookup(item.valueText))
                                .font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                                .foregroundStyle(Color.brandDefault)
                                .monospacedDigit()
                            Text(L10n.lookup(item.minAmount > 0 ? L10n.text("满¥\(item.minimumText)可用") : L10n.text("无门槛")))
                                .font(AppTypography.micro)
                                .foregroundStyle(Color.textTertiary)
                        }
                        .frame(width: 92)
                        .padding(.vertical, AppSpacing.md)

                        Rectangle().fill(Color.borderDivider).frame(width: 1)

                        VStack(alignment: .leading, spacing: 6) {
                            Text(L10n.lookup(item.name))
                                .font(AppTypography.body.weight(.medium))
                                .foregroundStyle(Color.textPrimary)
                            Text(L10n.lookup(item.statusText))
                                .font(AppTypography.caption)
                                .foregroundStyle(item.status == "unused" ? Color.stateSuccess : Color.textSecondary)
                            Text(L10n.text("\(item.endTime) 到期"))
                                .font(AppTypography.micro)
                                .foregroundStyle(Color.textTertiary)
                        }
                        .padding(.leading, AppSpacing.md)
                        Spacer()
                    }
                    .background(Color.bgSecondary)
                    .cornerRadius(AppRadius.lg)
                }
                if hasMore {
                    Button(L10n.text("加载更多")) { Task { await loadCoupons(append: true) } }
                        .frame(minHeight: 44).disabled(isLoading)
                }
                Spacer(minLength: AppSpacing.xl)
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.top, AppSpacing.md)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("优惠券"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadCoupons() }
        .refreshable { await loadCoupons() }
        .alert(L10n.text("优惠券加载失败"), isPresented: .init(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button(L10n.text("知道了"), role: .cancel) {}
        } message: {
            Text(L10n.lookup(errorMessage ?? ""))
        }
    }

    @MainActor
    private func loadCoupons(append: Bool = false) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let next = append ? page + 1 : 1
            let response: PageResponse<UserCoupon> = try await APIClient.shared.request(
                .myCoupons(status: nil, page: next, size: 50)
            )
            var seen = Set(append ? coupons.map(\.id) : [])
            coupons = (append ? coupons : []) + response.list.filter { seen.insert($0.id).inserted }
            page = next
            hasMore = !response.list.isEmpty && response.size * next < response.total
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 7. 积分明细
struct PointsAccount: Decodable { let balance: Int64 }
struct PointsEntry: Decodable, Identifiable {
    let id: Int64; let kind: String; let delta: Int64; let balanceAfter: Int64; let referenceNo: String; let createdAt: String
    var title: String { ["earn":"消费获得", "refund":"退款扣回", "redeem":"兑换商品", "return":"取消兑换退回", "reward_pool":"奖池参与", "reward_wheel":"转盘抽奖", "ai_report_retired_refund":"AI报告积分退回", "ai_report_retired_rollback":"AI报告积分退回撤销"][kind] ?? kind }
}
struct PointsProduct: Decodable, Identifiable {
    let id: Int64; let name: String; let category: String; let description: String; let image: String; let pointsPrice: Int64; let stock: Int64
}
struct PointsOrder: Decodable, Identifiable {
    var catalogSnapshot: CustomerCatalog.Snapshot? = nil
    let id: Int64; let orderNo: String; let productName: String; let quantity: Int64; let pointsTotal: Int64; let status: String; let carrier: String; let trackingNo: String; let address: String; let createdAt: String
    var statusText: String { ["pending":"待发货", "shipped":"已发货", "completed":"已完成", "cancelled":"已取消"][status] ?? status }
}
struct PointsRedeemRequest: Encodable {
    var catalogRevisions: [String: String]? = nil
    let productId: Int64; let quantity: Int; let expectedPrice: Int64; let requestKey: String; let receiver: String; let mobile: String; let address: String
}
struct PointsActionResult: Decodable { let success: Bool }
struct PointsWalletCard: View {
    @Environment(\.colorScheme) private var colorScheme
    private var palette: PointsPalette { PointsPalette(scheme: colorScheme) }
    let balance: Int64?
    let onRules: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text(L10n.text("可用积分")).font(.subheadline); Spacer(); Button(L10n.text("规则"), action: onRules).font(.subheadline) }.foregroundStyle(palette.muted)
            HStack(alignment: .firstTextBaseline) { Text(L10n.lookup(balance.map { $0.formatted() } ?? "—")).font(AppTypography.numeric(42, weight: .medium)).minimumScaleFactor(0.6).lineLimit(1).contentTransition(.numericText()); Text(L10n.text("积分")).font(AppTypography.caption) }.foregroundStyle(palette.text)
            if (balance ?? 0) < 0 { Text(L10n.text("退款扣回后余额不足，后续获得的积分先补足余额。")).font(.caption2).foregroundStyle(palette.muted) }
        }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.card, in: RoundedRectangle(cornerRadius: 20))
    }
}
struct PointsRulesSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section(L10n.text("01 · 消费积累")) { Text(L10n.text("每笔实付满 100 元得 1 积分，不足部分舍去。例如 199 元得 1 积分，200 元得 2 积分。")) }
                Section(L10n.text("02 · 兑换与参与")) { Text(L10n.text("积分商城按标价兑换；转盘按次扣分，可多次抽奖，中奖后也可继续；奖池同一奖品每人限参与一次，满员或到期独立开奖。成功参与后无论中奖与否均不退回，奖品预算由平台承担。")) }
                Section(L10n.text("03 · 退款与记录")) { Text(L10n.text("退款按净实付重算所得积分，余额不足时可能为负；后续获得的积分先补足。取消待发货兑换会退回积分。所有变动可查积分明细。")) }
                Text(L10n.text("功德值独立记录成长，不用于兑换，也不影响中奖概率。")).font(AppTypography.caption).foregroundStyle(.secondary)
            }.workspaceTitle(L10n.text("积分规则")).navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .confirmationAction) { Button(L10n.text("知道了")) { dismiss() } } }
        }.tint(Color.accentDefault)
    }
}
struct PointsView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var balance: Int64?
    @State private var mode: Int
    @State private var showRules = false
    @State private var history: Int?
    init(initialMode: Int = 0) { _mode = State(initialValue: (0...2).contains(initialMode) ? initialMode : 0) }
    var body: some View {
        VStack(spacing: 0) {
            PointsWalletCard(balance: balance) { showRules = true }.padding(.horizontal, 16).padding(.top, 12)
            HStack(spacing: 0) {
                ForEach(Array(["兑换记录", "抽奖记录", "开奖记录", "我的奖品"].enumerated()), id: \.offset) { i, label in
                    Button(L10n.lookup(label)) { history = i + 1 }.font(.system(size: 12)).frame(maxWidth: .infinity, minHeight: 44)
                }
            }.padding(.horizontal, 12).tint(Color.textSecondary)
            Picker(L10n.text("积分模式"), selection: $mode) { Text(L10n.text("积分转盘")).tag(0); Text(L10n.text("积分商城")).tag(1); Text(L10n.text("奖池")).tag(2) }
                .pickerStyle(.segmented).padding(.horizontal, 16).padding(.bottom, 10).accessibilityIdentifier("points-modes")
            if mode == 1 { PointsRecordsView(initialTab: 1, embedded: true, onBalanceChange: { balance = $0 }) }
            else { RewardsView(initialTab: mode == 0 ? 1 : 0, embedded: true, onBalanceChange: { balance = $0 }).id(mode) }
        }.background(Color.bgPrimary)
            .workspaceTitle(L10n.text("积分中心")).navigationBarTitleDisplayMode(.inline)
            .boardVisit(.points)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(L10n.text("明细")) { history = 0 } } }
            .task(id: auth.userId) { balance = nil; if auth.isLoggedIn { let account: PointsAccount? = try? await APIClient.shared.request(.pointsAccount); balance = account?.balance } }
            .sheet(isPresented: $showRules) { PointsRulesSheet() }
            .navigationDestination(isPresented: Binding(get: { history != nil }, set: { if !$0 { history = nil } })) { PointsHistoryView(initialTab: history ?? 0) }
    }
}
struct PointsHistoryView: View {
    @State private var tab: Int
    init(initialTab: Int = 0) { _tab = State(initialValue: initialTab) }
    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 20) {
                    ForEach(Array(["积分明细", "兑换记录", "抽奖记录", "开奖记录", "我的奖品"].enumerated()), id: \.offset) { i, title in
                        Button { tab = i } label: { Text(L10n.lookup(title)).font(.subheadline).foregroundStyle(tab == i ? Color.accentDefault : Color.textSecondary).padding(.vertical, 14).overlay(alignment: .bottom) { if tab == i { Rectangle().fill(Color.accentDefault).frame(height: 2) } } }
                    }
                }.padding(.horizontal, 16)
            }
            if tab < 2 { PointsRecordsView(initialTab: tab == 0 ? 0 : 2, embedded: true).id(tab) }
            else { RewardsView(initialTab: tab == 2 ? 2 : tab == 3 ? 4 : 3, embedded: true).id(tab) }
        }.background(Color.bgPrimary).workspaceTitle(L10n.text("积分记录")).navigationBarTitleDisplayMode(.inline)
            .boardVisit(.points)
    }
}
struct PointsHomeEntry: View {
    @Environment(\.colorScheme) private var colorScheme
    private var palette: PointsPalette { PointsPalette(scheme: colorScheme) }
    @EnvironmentObject private var auth: AuthStore
    @State private var balance: Int64?
    var body: some View {
        NavigationLink { PointsView() } label: {
            HStack(spacing: 14) {
                Image(systemName: "star.circle").font(.system(size: 36, weight: .light)).foregroundStyle(palette.accent)
                VStack(alignment: .leading, spacing: 6) { Text(L10n.text("积分中心")).font(.system(size: 17, weight: .semibold)); Text(L10n.text("转盘 · 商城 · 奖池")).font(.system(size: 12)).foregroundStyle(palette.muted) }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 4) { Text(L10n.lookup(balance.map { $0.formatted() } ?? L10n.text("去看看"))).font(.system(size: 20, weight: .medium)).monospacedDigit().foregroundStyle(palette.accent); if balance != nil { Text(L10n.text("可用积分")).font(.system(size: 11)).foregroundStyle(palette.muted) } }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(palette.accent)
            }.foregroundStyle(palette.text).padding(18).background(palette.card, in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(CardPressButtonStyle()).accessibilityIdentifier("home-points")
            .task(id: auth.userId) { balance = nil; if auth.isLoggedIn { let account: PointsAccount? = try? await APIClient.shared.request(.pointsAccount); balance = account?.balance } }
    }
}

struct PointsRecordsView: View {
    @State private var catalog = CustomerCatalog()
    @State private var orderStatus = ""
    private let statuses = [("", "全部"), ("pending", "待发货"), ("shipped", "已发货"), ("completed", "已完成"), ("cancelled", "已取消")]
    var embedded: Bool
    var onBalanceChange: ((Int64) -> Void)?
    init(initialTab: Int = 0, embedded: Bool = false, onBalanceChange: ((Int64) -> Void)? = nil) { _tab = State(initialValue: initialTab); self.embedded = embedded; self.onBalanceChange = onBalanceChange }
    @State private var showRules = false
    @State private var generation = 0
    @State private var keyword=""
    @State private var balance: Int64?
    @State private var tab: Int
    @State private var page = 1
    @State private var entries: [PointsEntry] = []
    @State private var products: [PointsProduct] = []
    @State private var orders: [PointsOrder] = []
    @State private var busy = false
    @State private var error: String?
    @State private var selected: PointsProduct?
    @State private var pendingAction: PointsOrder?
    private var count: Int { tab == 0 ? entries.count : tab == 1 ? products.count : orders.count }
    var body: some View {
        List {
            if !embedded { PointsWalletCard(balance: balance) { showRules = true }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
            if tab == 2 {
                Picker(L10n.text("兑换订单状态"), selection: $orderStatus) {
                    ForEach(statuses, id: \.0) { status in Text(L10n.lookup(status.1)).tag(status.0) }
                }
                .onChange(of: orderStatus) { _, _ in page = 1 }
            }
            if tab == 1 { HStack { TextField(L10n.text("搜索积分商品"), text: $keyword).onSubmit { page = 1; Task { await load() } }; Button(L10n.text("搜索")) { page = 1; Task { await load() } } }.listRowBackground(Color.bgSecondary) }
            if let error { Text(L10n.lookup(error)).foregroundStyle(.red); Button(L10n.text("重试")) { Task { await load() } } }
            if busy { ProgressView() }
            if tab == 0 {
                ForEach(entries) { e in
                    DisclosureGroup {
                        Text(L10n.text("关联单号：\(e.referenceNo)")).font(.caption2).foregroundStyle(.secondary).textSelection(.enabled)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: e.delta > 0 ? "plus.circle.fill" : "minus.circle").font(.title2).foregroundStyle(Color.accentDefault)
                            VStack(alignment: .leading, spacing: 6) { Text(L10n.lookup(e.title)); Text(L10n.lookup(e.createdAt)).font(.caption2).foregroundStyle(.secondary) }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 6) { Text("\(e.delta > 0 ? "+" : "")\(e.delta)").font(.title3).monospacedDigit().foregroundStyle(e.delta > 0 ? Color.accentDefault : Color.textPrimary); Text(L10n.text("余额 \(e.balanceAfter)")).font(.caption2).foregroundStyle(.secondary) }
                        }.padding(.vertical, 6)
                    }
                }
            } else if tab == 1 {
                ForEach(products) { p in
                    Button { selected = p } label: {
                        HStack {
                            if let url = URL(string: p.image), !p.image.isEmpty { AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.gray.opacity(0.15) }.frame(width: 64, height: 64).clipped().cornerRadius(12) } else { Image(systemName: "gift.fill").font(.title).foregroundStyle(Color.accentDefault).frame(width: 64, height: 64).background(Color.accentDefault.opacity(0.12), in: RoundedRectangle(cornerRadius: 12)) }
                            VStack(alignment: .leading, spacing: 6) { Text(catalog.text(.init(.points, p.id), p.name)).foregroundStyle(Color.textPrimary); Text(L10n.text("\(p.pointsPrice) 积分 · 库存 \(p.stock)")).foregroundStyle(Color.accentDefault); Text(L10n.lookup(p.stock < 1 ? L10n.text("已兑完") : (balance ?? 0) < p.pointsPrice ? L10n.text("还差 \(p.pointsPrice - (balance ?? 0)) 积分") : L10n.text("立即兑换 →"))).font(AppTypography.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
            } else {
                ForEach(orders) { o in
                    VStack(alignment: .leading, spacing: 8) {
                        let terms = CustomerCatalog.english ? o.catalogSnapshot?.values.first : nil
                        Text("\(terms?.text("title") ?? o.productName) × \(o.quantity)").font(.headline)
                        CatalogTerms(terms: terms, accepted: true)
                        Text(L10n.text("\(o.pointsTotal) 积分 · \(o.statusText)"))
                        if o.status != "cancelled" { RewardDeliverySteps(status: o.status, firstLabel: "已兑换") }
                        DisclosureGroup(L10n.text("订单与收货信息")) { Text(L10n.lookup(o.orderNo)).font(.caption2); Text(o.address).font(AppTypography.caption); Text(L10n.lookup(o.createdAt)).font(.caption2) }
                        if !o.trackingNo.isEmpty { Text("\(o.carrier)：\(o.trackingNo)").font(AppTypography.caption) }
                        if o.status == "pending" || o.status == "shipped" { Button(L10n.lookup(o.status == "pending" ? L10n.text("取消兑换") : L10n.text("确认收货"))) { pendingAction = o }.disabled(busy) }
                    }
                }
            }
            if !busy && error == nil && count == 0 { ContentUnavailableView(tab == 1 ? L10n.text("暂无积分商品") : tab == 0 ? L10n.text("暂无积分明细") : L10n.text("暂无兑换记录"), systemImage: tab == 0 ? "list.bullet.rectangle" : "gift", description: Text(L10n.lookup(tab == 1 ? L10n.text("商品上架后可用积分兑换。") : L10n.text("消费、兑换和活动扣分会显示在这里。")))) }
            if page > 1 || count >= 20 { HStack { Button(L10n.text("上一页")) { page -= 1 }.disabled(page == 1 || busy); Spacer(); Text(L10n.text("第 \(page) 页")); Spacer(); Button(L10n.text("下一页")) { page += 1 }.disabled(count < 20 || busy) } }
        }
        .scrollContentBackground(.hidden).background(Color.bgPrimary)
        .workspaceTitle(L10n.lookup(embedded && tab == 1 ? L10n.text("积分中心") : L10n.text("积分记录"))).navigationBarTitleDisplayMode(.inline)
        .customerCatalog($catalog, keys: tab == 1 ? products.map { .init(.points, $0.id) } : [])
        .task(id: "\(tab)-\(page)-\(orderStatus)") { await load() }.refreshable { await load() }
        .onChange(of: tab) { _, _ in page = 1 }
        .sheet(isPresented: $showRules) { PointsRulesSheet() }
        .sheet(item: $selected, onDismiss: { Task { await load() } }) { product in PointsRedeemSheet(product: product, balance: balance ?? 0) }
        .alert(L10n.text("确认操作"), isPresented: Binding(get: { pendingAction != nil }, set: { if !$0 { pendingAction = nil } })) {
            Button(L10n.text("返回"), role: .cancel) { pendingAction = nil }
            Button(L10n.text("确认")) { if let order = pendingAction { Task { await transition(order) } }; pendingAction = nil }
        } message: { Text(L10n.lookup(pendingAction?.status == "pending" ? L10n.text("取消兑换后将退回积分。") : L10n.text("请确认已收到商品。"))) }
    }
    @MainActor private func load() async {
        generation += 1; let version = generation
        busy = true; error = nil
        defer { if version == generation { busy = false } }
        do {
            let a: PointsAccount = try await APIClient.shared.request(.pointsAccount); try Task.checkCancellation(); guard version == generation else { return }; balance = a.balance; onBalanceChange?(a.balance)
            if tab == 0 { let rows: [PointsEntry] = try await APIClient.shared.request(.pointsLedger(page)); try Task.checkCancellation(); if version == generation { entries = rows } }
            if tab == 1 { let rows: [PointsProduct] = try await APIClient.shared.request(.pointsSearch(page,keyword)); try Task.checkCancellation(); if version == generation { products = rows } }
            if tab == 2 { let rows: [PointsOrder] = try await APIClient.shared.request(.pointsOrders(page, status: orderStatus)); try Task.checkCancellation(); if version == generation { orders = rows } }
        } catch is CancellationError {} catch { if version == generation { self.error = error.localizedDescription } }
    }
    @MainActor private func transition(_ order: PointsOrder) async {
        busy = true
        do { let _: PointsActionResult = try await APIClient.shared.request(.pointsOrderAction(order.id, order.status == "pending" ? "cancel" : "complete")); await load() }
        catch { self.error = error.localizedDescription }
        busy = false
    }
}
struct PointsRedeemSheet: View {
    let product: PointsProduct
    let balance: Int64
    @Environment(\.dismiss) private var dismiss
    @State private var addresses: [UserAddress] = []
    @State private var addressID: Int64 = 0
    @State private var quantity = 1
    @State private var busy = false
    @State private var error: String?
    @State private var request: PointsRedeemRequest?
    @State private var catalog = CustomerCatalog()
    @State private var catalogRefresh = 0
    private var key: CustomerCatalog.Key { .init(.points, product.id) }
    private var blocked: Bool {
        if let request { return CustomerCatalog.english && request.catalogRevisions == nil }
        return catalog.blocked([key])
    }
    var body: some View {
        NavigationStack {
            Form {
                Section(catalog.text(key, product.name)) { Text(catalog.text(key, product.description, field: "description")); Text(L10n.text("每件 \(product.pointsPrice) 积分 · 库存 \(product.stock)")) }
                if product.stock > 0 { Stepper("数量：\(quantity)", value: $quantity, in: 1...Int(min(99, product.stock))).disabled(busy || request != nil) }
                Section(L10n.text("收货地址")) {
                    if addresses.isEmpty { Text(L10n.text("请先在“我的”添加收货地址")) }
                    Picker(L10n.text("地址"), selection: $addressID) { ForEach(addresses) { a in Text("\(a.name) \(a.phone) \(a.fullAddress)").tag(a.id) } }.disabled(busy || request != nil)
                }
                Section(L10n.text("兑换合计")) { Text(L10n.text("\(Int64(quantity) * product.pointsPrice) 积分")).font(.title2).foregroundStyle(Color.accentDefault); Text(L10n.lookup(balance >= Int64(quantity) * product.pointsPrice ? L10n.text("兑换后剩余 \(balance - Int64(quantity) * product.pointsPrice) 积分") : L10n.text("还差 \(Int64(quantity) * product.pointsPrice - balance) 积分"))).font(AppTypography.caption).foregroundStyle(.secondary) }
                if let error { Text(L10n.lookup(error)).foregroundStyle(.red) }
                if blocked { CatalogNotice() }
                Button(L10n.lookup(busy ? L10n.text("兑换中…") : request == nil ? L10n.text("确认兑换") : L10n.text("重试本次兑换"))) { Task { await redeem() } }.disabled(blocked || busy || addressID == 0 || product.stock < quantity || balance < Int64(quantity) * product.pointsPrice)
            }
            .workspaceTitle(L10n.text("兑换商品"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L10n.text("关闭")) { dismiss() }.disabled(busy) } }
            .interactiveDismissDisabled(busy)
            .customerCatalog($catalog, keys: [key], refresh: catalogRefresh)
            .task {
                do {
                    let response: ListResponse<UserAddress> = try await APIClient.shared.request(.addressList)
                    addresses = response.list
                    addressID = (addresses.first(where: { $0.isDefault }) ?? addresses.first)?.id ?? 0
                } catch { self.error = error.localizedDescription }
            }
        }
    }
    @MainActor private func redeem() async {
        guard !blocked, !busy, let a = addresses.first(where: { $0.id == addressID }) else { return }
        busy = true; error = nil; defer { busy = false }
        let payload = request ?? PointsRedeemRequest(catalogRevisions: catalog.checkout([key]), productId: product.id, quantity: quantity, expectedPrice: product.pointsPrice, requestKey: UUID().uuidString, receiver: a.name, mobile: a.phone, address: a.fullAddress)
        request = payload
        do {
            let _: PointsOrder = try await APIClient.shared.request(.pointsRedeem(payload))
            dismiss()
        } catch APIError.serverError(46010, let message) {
            request = nil
            catalogRefresh += 1
            self.error = message
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: - 8. 浏览记录
struct HistoryView: View {
    var body: some View {
        DFEmptyState(icon: "clock", title: L10n.text("暂无浏览记录"), subtitle: L10n.text("最近浏览的内容会显示在这里"))
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("浏览记录"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 9. 通话记录
struct CallHistoryView: View {
    var body: some View {
        DFEmptyState(icon: "phone", title: L10n.text("暂无通话记录"), subtitle: L10n.text("已完成的音视频通话会显示在这里"))
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("通话记录"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 10. 帮助中心
struct HelpView: View {
    private let faqs: [(q: String, a: String)] = [
        ("如何预约法师？", "在法师主页点击「预约咨询」，选择时间并提交即可。"),
        ("订单如何退款？", "在「我的订单」中找到对应订单，点击「申请退款」并填写原因。"),
        ("积分、活动与功德值有什么区别？", "积分可兑换确定权益，也可用于转盘抽奖和奖池参与；奖品由平台预算提供。功德值独立记录成长，不用于支付或兑换。"),
        ("如何修改收货地址？", "进入「收货地址」页面，点击对应地址进行编辑。"),
        ("DIY 手串定制流程？", "在首页进入「DIY 手串」，选择珠子材质与搭配后提交定制。")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: AppSpacing.sm) {
                ForEach(Array(faqs.enumerated()), id: \.offset) { _, item in
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        HStack(spacing: AppSpacing.sm) {
                            Image(systemName: "questionmark.circle")
                                .font(AppTypography.body)
                                .foregroundStyle(Color.accentDefault)
                            Text(L10n.lookup(item.q))
                                .font(AppTypography.body.weight(.medium))
                                .foregroundStyle(Color.textPrimary)
                            Spacer()
                        }
                        Text(L10n.lookup(item.a))
                            .font(AppTypography.supporting)
                            .foregroundStyle(Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppSpacing.md)
                    .background(Color.bgSecondary)
                    .cornerRadius(AppRadius.lg)
                }
                Spacer(minLength: AppSpacing.xl)
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.top, AppSpacing.md)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("帮助与客服"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 11. 个人资料编辑
struct ProfileEditView: View {
    @EnvironmentObject private var authStore: AuthStore
    @State private var nickname = ""
    @StateObject private var avatarDraft = AvatarDraftState()
    var editAvatar = false
    @State private var mobile = ""
    @State private var gender = "unknown"
    @State private var birthday = ""
    @State private var region = ""
    @State private var bio = ""
    @State private var loaded = false
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var savedMessage: String?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: AppSpacing.lg) {
                if loaded {
                    avatarSection
                    infoSection.disabled(isSaving)
                    Spacer(minLength: AppSpacing.xl)
                } else if let errorMessage, !isLoading {
                    Text(errorMessage).foregroundStyle(Color.textSecondary)
                    Button(L10n.text("重试")) { Task { await loadProfile() } }
                        .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.top, AppSpacing.md)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("个人资料"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L10n.lookup(isSaving ? L10n.text("保存中") : L10n.text("保存"))) {
                    Task { await saveProfile() }
                }
                .disabled(!loaded || isSaving || isLoading || nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .navigationBarBackButtonHidden(isSaving)
        .task { if !loaded { await loadProfile() } }
        .overlay {
            if isLoading { ProgressView().tint(Color.accentDefault) }
        }
        .alert(L10n.text("提示"), isPresented: .init(
            get: { loaded && (errorMessage != nil || savedMessage != nil) },
            set: {
                if !$0 {
                    errorMessage = nil
                    savedMessage = nil
                }
            }
        )) {
            Button(L10n.text("知道了"), role: .cancel) {}
        } message: {
            Text(L10n.lookup(errorMessage ?? savedMessage ?? ""))
        }
    }

    private var avatarSection: some View {
        AvatarPhotoField(draft: avatarDraft, disabled: isSaving || isLoading, initialOpen: editAvatar)
            .padding(.vertical, AppSpacing.md)
    }

    private var infoSection: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L10n.text("用户名"))
                Spacer()
                NavigationLink { AccountSecurityView() } label: {
                    HStack { ProfileUsername(); Image(systemName: "chevron.right").font(.caption) }
                }.accessibilityLabel(L10n.text("账号与安全"))
            }.padding(AppSpacing.md)
            divider
            editRow(label: L10n.text("昵称"), value: $nickname)
            divider
            if !mobile.isEmpty {
            HStack {
                Text(L10n.text("手机号"))
                    .font(AppTypography.body)
                    .foregroundStyle(Color.textPrimary)
                Spacer()
                Text(L10n.lookup(maskedMobile))
                    .font(AppTypography.body)
                    .foregroundStyle(Color.textTertiary)
            }
            .padding(AppSpacing.md)
            divider
            }
            HStack {
                Text(L10n.text("性别"))
                    .font(AppTypography.body)
                    .foregroundStyle(Color.textPrimary)
                Spacer()
                Picker(L10n.text("性别"), selection: $gender) {
                    Text(L10n.text("未知")).tag("unknown")
                    Text(L10n.text("男")).tag("male")
                    Text(L10n.text("女")).tag("female")
                }
                .labelsHidden()
                .tint(Color.textSecondary)
            }
            .padding(AppSpacing.md)
            divider
            editRow(label: L10n.text("生日"), value: $birthday)
            divider
            editRow(label: L10n.text("地区"), value: $region)
            divider
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text(L10n.text("个人简介"))
                    .font(AppTypography.body)
                    .foregroundStyle(Color.textPrimary)
                TextEditor(text: $bio)
                    .font(AppTypography.supporting)
                    .foregroundStyle(Color.textSecondary)
                    .frame(height: 80)
                    .padding(AppSpacing.sm)
                    .background(Color.bgTertiary)
                    .cornerRadius(AppRadius.md)
                    .overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(Color.borderDefault, lineWidth: 1))
            }
            .padding(AppSpacing.md)
        }
        .background(Color.bgSecondary)
        .cornerRadius(AppRadius.lg)
    }

    private var maskedMobile: String {
        guard mobile.count >= 11 else { return mobile }
        return "\(mobile.prefix(3))****\(mobile.suffix(4))"
    }

    private func editRow(label: String, value: Binding<String>) -> some View {
        HStack {
            Text(L10n.lookup(label))
                .font(AppTypography.body)
                .foregroundStyle(Color.textPrimary)
            Spacer()
            TextField("", text: value)
                .font(AppTypography.body)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(AppSpacing.md)
    }

    private var divider: some View {
        Rectangle().fill(Color.borderDivider).frame(height: 1).padding(.leading, AppSpacing.md)
    }

    @MainActor
    private func loadProfile() async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }
        do {
            let profile: UserProfile = try await APIClient.shared.request(.userProfile)
            loaded = true
            nickname = profile.nickname
            avatarDraft.url = profile.avatar
            mobile = profile.mobile
            gender = profile.gender
            birthday = profile.birthday ?? ""
            region = profile.region ?? ""
            bio = profile.bio ?? ""
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func saveProfile() async {
        isSaving = true
        defer { isSaving = false }
        do {
        let avatar = try await avatarDraft.resolve()
        let request = UpdateProfileRequest(
            nickname: nickname.trimmingCharacters(in: .whitespacesAndNewlines),
            avatar: avatar,
            gender: gender,
            birthday: birthday,
            region: region,
            bio: bio
        )
            let profile: UserProfile = try await APIClient.shared.request(.updateProfile(request))
            nickname = profile.nickname
            avatarDraft.url = profile.avatar
            mobile = profile.mobile
            authStore.updateCachedProfile(nickname: profile.nickname, avatar: profile.avatar, mobile: profile.mobile)
            savedMessage = "个人资料已保存"
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 12. 消息通知设置
struct NotificationSettingsView: View {
    @State private var orderNotify = true
    @State private var activityNotify = true
    @State private var systemNotify = false
    @State private var chatNotify = true

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: AppSpacing.lg) {
                toggleGroup
                Spacer(minLength: AppSpacing.xl)
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.top, AppSpacing.md)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("消息通知"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var toggleGroup: some View {
        VStack(spacing: 0) {
            toggleRow(icon: "doc.text", title: L10n.text("订单通知"), subtitle: L10n.text("订单状态变更提醒"), isOn: $orderNotify)
            divider
            toggleRow(icon: "gift", title: L10n.text("活动通知"), subtitle: L10n.text("优惠活动与福利提醒"), isOn: $activityNotify)
            divider
            toggleRow(icon: "bell", title: L10n.text("系统通知"), subtitle: L10n.text("系统消息与公告"), isOn: $systemNotify)
            divider
            toggleRow(icon: "bubble.left", title: L10n.text("消息通知"), subtitle: L10n.text("法师/客服消息提醒"), isOn: $chatNotify)
        }
        .background(Color.bgSecondary)
        .cornerRadius(AppRadius.lg)
    }

    private func toggleRow(icon: String, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: AppSpacing.md) {
            Image(systemName: icon)
                .font(AppTypography.reading)
                .foregroundStyle(Color.textTertiary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.lookup(title))
                    .font(AppTypography.body)
                    .foregroundStyle(Color.textPrimary)
                Text(L10n.lookup(subtitle))
                    .font(AppTypography.caption)
                    .foregroundStyle(Color.textTertiary)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(Color.brandDefault)
        }
        .padding(AppSpacing.md)
    }

    private var divider: some View {
        Rectangle().fill(Color.borderDivider).frame(height: 1).padding(.leading, 52)
    }
}

// MARK: - 14. 关于
struct AboutView: View {
    private let items: [(icon: String, title: String)] = [
        ("doc.text", "用户协议"),
        ("hand.raised", "隐私政策"),
        ("star", "给我们评分"),
        ("trash", "清除缓存")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: AppSpacing.lg) {
                VStack(spacing: AppSpacing.sm) {
                    Image("brand-logo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .accessibilityHidden(true)
                    Text(L10n.text("问玄东方"))
                        .font(AppTypography.title(20))
                        .foregroundStyle(Color.accentDefault)
                    Text(L10n.text("版本 \(AppConfig.clientVersion) (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"))"))
                        .font(AppTypography.caption)
                        .foregroundStyle(Color.textTertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.xl)

                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                        if index > 0 { divider }
                        HStack(spacing: AppSpacing.md) {
                            Image(systemName: item.icon)
                                .font(AppTypography.reading)
                                .foregroundStyle(Color.textTertiary)
                                .frame(width: 24)
                            Text(L10n.lookup(item.title))
                                .font(AppTypography.body)
                                .foregroundStyle(Color.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(AppTypography.caption)
                                .foregroundStyle(Color.textTertiary)
                        }
                        .padding(.horizontal, AppSpacing.md)
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                    }
                }
                .background(Color.bgSecondary)
                .cornerRadius(AppRadius.lg)

                Text(L10n.text("© 2026 问玄东方 保留所有权利"))
                    .font(AppTypography.micro)
                    .foregroundStyle(Color.textTertiary)
                Spacer(minLength: AppSpacing.xl)
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.top, AppSpacing.md)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("关于问玄东方"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var divider: some View {
        Rectangle().fill(Color.borderDivider).frame(height: 1).padding(.leading, 52)
    }
}

// MARK: - 消息中心：业务通知与私聊保持独立
struct NativeMessageCenterView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var messages: [ChatMessage] = []
    @State private var page = 1
    @State private var total = 0
    @State private var unread = 0
    @State private var loading = false
    @State private var busy = false
    @State private var expandedID: Int64?
    @State private var deletion: ChatMessage?
    @State private var error: String?
    var body: some View {
        List {
            Section {
                ChatNotificationPrompt()
                NavigationLink(L10n.text("公告")) { NativeAnnouncementList(role: "customer") }
            }
            Section {
                HStack {
                    Text(L10n.text("\(unread) 条未读")).foregroundStyle(Color.textSecondary)
                    Spacer()
                    Button(L10n.text("全部已读")) { Task { await markAll() } }.disabled(busy || unread == 0)
                }.listRowBackground(Color.bgSecondary)
            }
            if let error { Section { Text(L10n.lookup(error)).foregroundStyle(Color.brandDefault); Button(L10n.text("重试")) { Task { await load(reset: true) } } } }
            if messages.isEmpty && !loading { ContentUnavailableView(L10n.text("暂无消息"), systemImage: "bell", description: Text(L10n.text("预约和服务进度更新会显示在这里"))) }
            ForEach(messages) { message in
                VStack(alignment: .leading, spacing: 10) {
                    Button { Task { await expand(message) } } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Circle().fill(message.isReadBool ? Color.clear : Color.brandDefault).frame(width: 7, height: 7).padding(.top, 7)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(L10n.lookup(message.title)).font(AppTypography.body.weight(message.isReadBool ? .regular : .semibold)).foregroundStyle(Color.textPrimary)
                                if expandedID != message.id { Text(message.content).lineLimit(1).font(.footnote).foregroundStyle(Color.textSecondary) }
                                Text(L10n.lookup(message.typeTitle) + " · " + (message.createdAt ?? "")).font(AppTypography.micro).foregroundStyle(Color.textTertiary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: expandedID == message.id ? "chevron.up" : "chevron.down").foregroundStyle(Color.textTertiary)
                        }.frame(minHeight: 44)
                    }.buttonStyle(CardPressButtonStyle()).disabled(busy)
                    .accessibilityValue([message.isReadBool ? L10n.text("已读") : L10n.text("未读"), expandedID == message.id ? L10n.text("已展开") : L10n.text("已收起")].joined(separator: " · "))
                    if expandedID == message.id {
                        Text(message.content).font(AppTypography.body).foregroundStyle(Color.textSecondary).textSelection(.enabled)
                        if message.bizType == "booking", let id = message.bizId, !id.isEmpty {
                            NavigationLink(L10n.text("查看服务进度")) { JourneyDetailView(bookingId: id) }
                        }
                    }
                }.padding(.vertical, 5).listRowBackground(Color.bgSecondary)
                    .swipeActions { Button(L10n.text("删除"), role: .destructive) { deletion = message } }
            }
            if loading { ProgressView().frame(maxWidth: .infinity) }
            if messages.count < total { Button(L10n.text("加载更多")) { Task { await load(reset: false) } }.disabled(loading) }
        }
        .scrollContentBackground(.hidden).background(Color.bgPrimary)
        .workspaceTitle(L10n.text("消息")).navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task(id: auth.userId) { await load(reset: true) }
        .refreshable { await load(reset: true) }
        .confirmationDialog(L10n.text("删除这条消息？"), isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }), titleVisibility: .visible) {
            Button(L10n.text("删除"), role: .destructive) { if let message = deletion { Task { await remove(message) } } }
            Button(L10n.text("取消"), role: .cancel) { deletion = nil }
        }
    }
    private func load(reset: Bool) async {
        guard auth.isLoggedIn, !loading else { return }
        let owner = auth.userId
        loading = true; defer { loading = false }
        let nextPage = reset ? 1 : page + 1
        do {
            let response: PageResponse<ChatMessage> = try await APIClient.shared.request(.messages(userId: owner, isRead: -1, page: nextPage, size: 20))
            guard owner == auth.userId else { return }
            if reset { messages = response.list } else { let ids = Set(messages.map(\.id)); messages += response.list.filter { !ids.contains($0.id) } }
            total = Int(response.total); page = nextPage; error = nil
            let count: UnreadCountResponse = try await APIClient.shared.request(.unreadCount(userId: owner))
            guard owner == auth.userId else { return }; unread = Int(count.count)
        } catch { if owner == auth.userId { self.error = error.localizedDescription } }
    }
    private func expand(_ message: ChatMessage) async {
        AppMotion.perform { expandedID = expandedID == message.id ? nil : message.id }
        guard expandedID != nil, !message.isReadBool else { return }
        busy = true; defer { busy = false }
        do {
            let _: EmptyResponse = try await APIClient.shared.request(.messageRead(String(message.id)))
            // Refresh the loaded pages so expanding a row does not discard older messages.
            await refreshLoaded()
        } catch { self.error = error.localizedDescription }
    }
    private func refreshLoaded() async {
        let owner = auth.userId
        do {
            var refreshed: [ChatMessage] = []
            var refreshedTotal = 0
            for number in 1...page {
                let response: PageResponse<ChatMessage> = try await APIClient.shared.request(.messages(userId: owner, isRead: -1, page: number, size: 20))
                refreshed += response.list; refreshedTotal = response.total
                if refreshed.count >= refreshedTotal { break }
            }
            let count: UnreadCountResponse = try await APIClient.shared.request(.unreadCount(userId: owner))
            guard owner == auth.userId else { return }
            messages = refreshed; total = refreshedTotal; unread = Int(count.count)
        } catch { self.error = error.localizedDescription }
    }
    private func markAll() async {
        busy = true; defer { busy = false }
        do { let _: EmptyResponse = try await APIClient.shared.request(.readAllMessages(userId: auth.userId)); await refreshLoaded() }
        catch { self.error = error.localizedDescription }
    }
    private func remove(_ message: ChatMessage) async {
        busy = true; defer { busy = false; deletion = nil }
        do { let _: EmptyResponse = try await APIClient.shared.request(.deleteMessage(String(message.id))); await refreshLoaded() }
        catch { self.error = error.localizedDescription }
    }
}


struct NativeOrderReview: View {
    let kind: String
    let orderID: Int64
    @ObservedObject private var auth = AuthStore.shared
    @State private var rating = 0
    @State private var text = ""
    @State private var photos = [PhotosPickerItem]()
    @State private var submitted: Review?
    @State private var error: String?
    @State private var busy = false
    @State private var ready = false
    private struct Page: Decodable { let list: [Review] }
    private struct Review: Decodable {
        let rating: Int
        let content: String
        let masterReply: String?
        let images: NativeSearchValue?
        var urls: [String] {
            if case .string(let raw) = images { return (try? JSONDecoder().decode([String].self, from: Data(raw.utf8))) ?? [] }
            return images?.strings ?? []
        }
    }

    var body: some View {
        Form {
            if let submitted {
                Section(L10n.text("已提交评价")) {
                    Text(String(repeating: "★", count: min(5, max(0, submitted.rating)))).foregroundStyle(Color.stateWarning)
                    Text(submitted.content).textSelection(.enabled)
                    ReviewPhotos(urls: submitted.urls)
                    if let reply = submitted.masterReply, !reply.isEmpty {
                        LabeledContent(L10n.text("服务方回复"), value: reply)
                    }
                }
                NavigationLink(L10n.text("我的评价")) { ReviewListView() }
            } else if ready {
                ReviewFields(rating: $rating, text: $text, photos: $photos)
                Button(L10n.text("提交评价")) { Task { await submit() } }
                    .disabled(rating == 0 || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("customer.review.submit")
            }
            if busy { ProgressView() }
            if let error {
                Text(error).foregroundStyle(Color.stateError)
                Button(L10n.text("重新查询")) { Task { await load() } }
            }
        }
        .disabled(busy)
        .workspaceTitle(L10n.text("评价本次体验")).toolbar(.visible, for: .navigationBar)
        .task(id: auth.sessionID) { await load() }
    }

    private func load() async {
        busy = true
        error = nil
        defer { busy = false }
        do {
            guard let user = Int64(auth.userId) else { throw APIError.unauthorized }
            let page: Page = try await CashAPI.request("reviews?userId=\(user)&targetType=\(kind)&targetId=\(orderID)")
            submitted = page.list.first
            ready = true
        } catch { self.error = error.localizedDescription }
    }

    private func submit() async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let owner = auth.sessionID
            let urls = try await ReviewPhotoPicker.upload(photos)
            guard auth.sessionID == owner else { throw CancellationError() }
            let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let _: NativeSearchValue = try await CashAPI.request("reviews", body: [
                "userId":auth.userId, "targetType":kind, "targetId":String(orderID), "rating":rating,
                "content":body, "images":String(decoding: try JSONEncoder().encode(urls), as: UTF8.self)
            ])
            submitted = Review(rating: rating, content: body, masterReply: nil, images: .array(urls.map(NativeSearchValue.string)))
        } catch { self.error = error.localizedDescription }
    }
}

private struct ReviewFields: View {
    @Binding var rating: Int
    @Binding var text: String
    @Binding var photos: [PhotosPickerItem]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Section(L10n.text("评分")) {
            HStack(spacing: 2) {
                ForEach(1...5, id: \.self) { score in
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) { rating = score }
                    } label: {
                        Image(systemName: rating >= score ? "star.fill" : "star")
                            .font(.title2).foregroundStyle(Color.stateWarning)
                            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityLabel(L10n.text("\(score)星"))
                        .accessibilityIdentifier("customer.review.star.\(score)")
                        .accessibilityAddTraits(rating == score ? .isSelected : [])
                }
            }.frame(maxWidth: .infinity).sensoryFeedback(.selection, trigger: rating)
        }
        Section(L10n.text("体验说明")) {
            TextField(L10n.text("请写下真实的服务体验"), text: $text, axis: .vertical)
                .lineLimit(4...8).accessibilityIdentifier("customer.review.text")
                .onChange(of: text) { _, value in
                    if value.unicodeScalars.count > 500 { text = String(value.unicodeScalars.prefix(500)) }
                }
            Text("\(text.unicodeScalars.count) / 500").font(.caption).monospacedDigit()
                .foregroundStyle(Color.textSecondary).frame(maxWidth: .infinity, alignment: .trailing)
            ReviewPhotoPicker(selection: $photos)
        }
    }
}

private struct ReviewPhotoPicker: View {
    @Binding var selection: [PhotosPickerItem]
    var body: some View {
        PhotosPicker(selection: $selection, maxSelectionCount: 6, matching: .images) {
            Label(L10n.text("添加图片 · \(selection.count)/6"), systemImage: "photo.on.rectangle")
        }
        Text(L10n.text("评价会公开展示，请勿上传个人隐私或服务回执中的私密内容。"))
            .font(.caption).foregroundStyle(.secondary)
        if !selection.isEmpty {
            ScrollView(.horizontal) {
                HStack {
                    ForEach(selection, id: \.self) { item in
                        PhotoThumb(item: item) { selection.removeAll { $0 == item } }
                    }
                }
            }
        }
    }
    struct PhotoThumb: View {
        let item: PhotosPickerItem
        let remove: () -> Void
        @State private var image: UIImage?
        var body: some View {
            ZStack(alignment: .topTrailing) {
                if let image { Image(uiImage: image).resizable().scaledToFill().frame(width:80,height:80).clipped() }
                Button(action: remove) {
                    Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.7))
                        .padding(6)
                }.buttonStyle(.borderless).accessibilityLabel(L10n.text("移除图片"))
            }
            .frame(width:80,height:80)
            .task { if let data = try? await item.loadTransferable(type: Data.self) { image = UIImage(data: data) } }
        }
    }

    @MainActor
    static func upload(_ items: [PhotosPickerItem]) async throws -> [String] {
        var urls: [String] = []
        for item in items {
            guard let raw = try await item.loadTransferable(type: Data.self),
                  let data = UIImage(data: raw)?.jpegData(compressionQuality: 0.84), data.count <= 5 * 1024 * 1024
            else { throw APIError.serverError(400, "请选择 5 MB 以内的图片") }
            let image = try await AiReportUpload.image(data)
            urls.append(image.url)
        }
        return urls
    }
}

private struct ReviewPhotos: View {
    let urls: [String]
    @State private var selected: String?
    var body: some View {
        if !urls.isEmpty {
            ScrollView(.horizontal) {
                HStack {
                    ForEach(Array(urls.enumerated()), id: \.offset) { _, url in
                        Button { selected = url } label: {
                            RemoteImage(urlString: url, placeholderIcon: "photo").frame(width: 90, height: 90).clipped()
                        }.buttonStyle(.plain).accessibilityLabel(L10n.text("查看评价图片"))
                    }
                }
            }
            .sheet(isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } })) {
                NavigationStack {
                    if let selected, let url = URL(string: selected, relativeTo: AppConfig.baseURL)?.absoluteURL {
                        AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { ProgressView() }
                            .toolbar { Button(L10n.text("完成")) { self.selected = nil } }
                    }
                }
            }
        }
    }
}

struct NativePublicReviews: View {
    let master: Bool
    let code: String
    @State private var expanded = false
    @State private var list = [UserReview]()
    @State private var total = 0
    @State private var page = 1
    @State private var busy = false
    @State private var issue: String?

    var body: some View {
        DisclosureGroup(L10n.text("服务评价"), isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 16) {
                if list.isEmpty && !busy && issue == nil { Text(L10n.text("暂无评价")).foregroundStyle(.secondary) }
                ForEach(list) { review in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(String(repeating: "★", count: min(5, max(0, review.rating)))).foregroundStyle(Color.stateWarning)
                        Text(review.content)
                        ReviewPhotos(urls: review.imageURLs)
                        if let reply = review.masterReply, !reply.isEmpty {
                            Text(L10n.text("服务方回复") + " · " + reply).foregroundStyle(Color.textSecondary)
                        }
                        Text(review.createTime).font(.caption).foregroundStyle(.secondary)
                    }
                    Divider()
                }
                if let issue { Text(issue).foregroundStyle(Color.stateError) }
                if busy { ProgressView() }
                else if list.count < total || issue != nil {
                    Button(L10n.lookup(issue == nil ? "加载更多" : "重试")) { Task { await load() } }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.top,12)
        }
        .padding(16).appCardSurface().padding(.horizontal,16).padding(.top,12)
        .task(id: expanded) { if expanded && list.isEmpty { await load() } }
    }

    private func load() async {
        guard !busy else { return }
        busy = true
        issue = nil
        defer { busy = false }
        do {
            let url = APIClient.shared.baseURL.appending(path:"reviews").appending(queryItems: [
                .init(name:master ? "masterCode" : "templeCode", value: code),
                .init(name:"page", value:String(page)), .init(name:"size",value:"20")
            ])
            let (data, _) = try await URLSession.shared.data(from: url)
            let envelope = try JSONDecoder().decode(APIResponse<PageResponse<UserReview>>.self, from: data)
            guard envelope.isSuccess, let result = envelope.data else { throw APIError.serverError(envelope.code, envelope.message) }
            list += result.list
            total = result.total
            page += 1
        } catch { if !Task.isCancelled { issue = error.localizedDescription } }
    }
}
