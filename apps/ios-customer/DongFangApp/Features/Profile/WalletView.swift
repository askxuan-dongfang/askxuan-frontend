import SwiftUI
import UIKit

struct CustomerWallet: Decodable {
    struct Summary: Decodable { let paidCents: Int64; let refundedCents: Int64; let refundingCents: Int64 }
    struct Refund: Decodable, Identifiable { let id: Int64; let refundNo: String; let amountCents: Int64; let status: String; let reason: String; let createdAt: String }
    struct Entry: Decodable, Identifiable { let id: Int64; let paymentNo: String; let orderType: String; let orderNo: String; let amountCents: Int64; let channel: String; let status: String; let createdAt: String; let refunds: [Refund] }
    let summary: Summary
    let list: [Entry]
    let total: Int
    let page: Int
    let pageSize: Int
    let mode: String
}

struct WalletView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var mode = "channel"
    @State private var filter = "all"
    @State private var page = 1
    @State private var revision = 0
    @State private var data: CustomerWallet?
    @State private var error: String?
    private var requestKey: String { "\(auth.sessionID)-\(mode)-\(filter)-\(page)-\(revision)" }
    private func money(_ cents: Int64) -> String { (Decimal(cents) / 100).formatted(.currency(code: "CNY")) }
    private let kinds = ["garden_order":"问玄·十方 · 线上体验", "booking":"预约服务", "consultation":"即时咨询", "shop_order":"商城购物", "diy_order":"DIY 手串", "ai_report":"AI 报告"]
    private let statuses = ["pending":"待支付", "success":"支付成功", "failed":"支付失败", "refunding":"退款中", "refunded":"已退款", "closed":"已关闭"]
    private let refunds = ["pending":"待处理", "processing":"退款处理中", "success":"退款完成", "failed":"退款失败"]
    var body: some View {
        List {
            Section { NavigationLink { CreatorWalletView().id(auth.sessionID) } label: { Label(L10n.text("创作收益与提现"), systemImage: "paintpalette") } }
            Section {
                Picker(L10n.text("账单渠道"), selection: $mode) { Text(L10n.text("真实消费")).tag("channel"); Text(L10n.text("模拟收支")).tag("mock") }.pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: 18) {
                    Label(L10n.lookup(mode == "mock" ? L10n.text("演示累计支付") : L10n.text("累计支付记录")), systemImage: "wallet.bifold")
                        .font(.subheadline).foregroundStyle(Color.textSecondary)
                    Text(L10n.lookup(data.map { money($0.summary.paidCents) } ?? "—")).font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit()
                    Divider()
                    HStack {
                        stat("已退款", data?.summary.refundedCents)
                        Spacer()
                        stat("退款处理中", data?.summary.refundingCents)
                    }
                }.padding(.vertical, 12)
                Text(L10n.lookup(mode == "mock" ? L10n.text("演示支付和模拟退款不代表真实扣款或到账。") : L10n.text("汇总已支付账单，退款单独列示。实际扣款、退款到账以支付渠道为准。")))
                    .font(.caption).foregroundStyle(Color.textSecondary)
            }
            Section {
                Picker(L10n.text("账单类型"), selection: $filter) { Text(L10n.text("全部账单")).tag("all"); Text(L10n.text("退款记录")).tag("refunds") }.pickerStyle(.segmented)
                if let error {
                    Text(L10n.lookup(error)).foregroundStyle(Color.red)
                    Button(L10n.text("重新加载")) { revision += 1 }
                } else if let data {
                    if data.list.isEmpty {
                        ContentUnavailableView(filter == "refunds" ? L10n.text("暂无退款记录") : L10n.text("暂无这类账单"), systemImage: "doc.text", description: Text(L10n.lookup(mode == "channel" ? L10n.text("演示支付请切换至演示账单查看。") : L10n.text("演示支付后，记录会出现在这里。"))))
                    }
                    ForEach(data.list) { entry in
                        DisclosureGroup {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(L10n.text("支付单号：\(entry.paymentNo)"))
                                Text(L10n.text("订单编号：\(entry.orderNo)"))
                                Text(L10n.text("支付渠道：\(CashPayment.channelTitle(entry.channel))"))
                                ForEach(entry.refunds) { refund in
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("\(refunds[refund.status] ?? refund.status) · \(money(refund.amountCents))").fontWeight(.medium)
                                        Text(refund.reason)
                                        Text("\(refund.createdAt) · \(refund.refundNo)").foregroundStyle(.secondary)
                                    }.padding(.vertical, 8)
                                }
                                if entry.status == "pending", entry.channel == "stripe" {
                                    NavigationLink(L10n.text("查看支付结果")) { NativePaymentResult(paymentNo: entry.paymentNo) }
                                }
                                if entry.orderType == "garden_order" {
                                    NavigationLink(L10n.text("查看供奉记录")) { ShifangOrders() }
                                } else if entry.orderType == "consultation" {
                                    NavigationLink(L10n.text("查看关联对话")) {
                                        ChatExperienceView(conversationID: entry.orderNo, role: "customer", accountID: auth.userId)
                                    }
                                } else if entry.orderType == "booking" {
                                    NavigationLink("查看关联预约") { CustomerBookingDetailView(bookingId: entry.orderNo) }
                                } else if entry.orderType == "shop_order" || entry.orderType == "diy_order" {
                                    NavigationLink("查看我的订单") { OrderListView(initialStatus: entry.orderType == "shop_order" ? "shop" : "diy") }
                                }
                            }.font(.caption).textSelection(.enabled).padding(.vertical, 8)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(L10n.lookup(kinds[entry.orderType] ?? L10n.text("订单支付"))).font(.body)
                                    Text(L10n.lookup(entry.createdAt)).font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 6) {
                                    Text(L10n.lookup(money(entry.amountCents))).monospacedDigit()
                                    Text(L10n.lookup(statuses[entry.status] ?? entry.status)).font(.caption).foregroundStyle(.secondary)
                                }
                            }.padding(.vertical, 6)
                        }
                    }
                    if page > 1 || data.total > 20 {
                        HStack {
                            Button(L10n.text("上一页")) { page -= 1 }.disabled(page == 1)
                            Spacer(); Text(L10n.text("第 \(page) 页")).font(.caption); Spacer()
                            Button(L10n.text("下一页")) { page += 1 }.disabled(page * 20 >= data.total)
                        }.buttonStyle(.borderless)
                    }
                } else { ProgressView(L10n.text("正在读取账单…")) }
            }
            Section { Text(L10n.text("积分用于兑换与活动，成长值用于成长记录，均与现金账单分开。")).font(.caption).foregroundStyle(.secondary) }
        }
        .scrollContentBackground(.hidden).background(Color.bgPrimary)
        .workspaceTitle(L10n.text("收支记录")).navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
        .onChange(of: mode) { _, _ in page = 1 }
        .onChange(of: filter) { _, _ in page = 1 }
        .task(id: requestKey) { await load() }
        .refreshable { revision += 1 }
    }
    private func stat(_ title: String, _ cents: Int64?) -> some View {
        VStack(alignment: .leading, spacing: 6) { Text(L10n.lookup(title)).font(.caption).foregroundStyle(.secondary); Text(L10n.lookup(cents.map(money) ?? "—")).monospacedDigit() }
    }
    @MainActor private func load() async {
        let key = requestKey
        data = nil; error = nil
        do {
            let result: CustomerWallet = try await APIClient.shared.request(.wallet(mode: mode, filter: filter, page: page))
            guard !Task.isCancelled, key == requestKey else { return }; data = result
        } catch { guard !Task.isCancelled, key == requestKey else { return }; self.error = error.localizedDescription }
    }
}

struct CashQuote: Decodable {
    let pricing: GrowthPriceQuote?
    let payment: CashPayment?
    let amountCents: Int64
    let stripeEnabled: Bool
    let mockEnabled: Bool
    let experience: Bool
    let pendingPaymentNo: String?

    var channel: String? {
        guard amountCents >= 0, stripeEnabled != mockEnabled else { return nil }
        if mockEnabled { return pendingPaymentNo == nil ? "mock" : nil }
        return experience ? nil : "stripe"
    }
}

struct CashPayment: Decodable {
    let id: Int64
    let paymentNo: String
    let status: String
    let channel: String
    let payUrl: String?
    let gardenOrderNo: String?

    var checkoutURL: URL? {
        guard channel == "stripe", status == "pending", let payUrl, let url = URL(string: payUrl),
              url.scheme == "https", url.host == "checkout.stripe.com", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443 else { return nil }
        return url
    }

    static func channelTitle(_ channel: String) -> String {
        switch channel {
        case "mock": L10n.text("模拟支付")
        case "stripe": L10n.text("Stripe 银行卡")
        case "demo_balance": L10n.text("历史模拟支付")
        default: L10n.text("历史支付")
        }
    }

    static func status(_ paymentNo: String, cancel: Bool = false) async throws -> Self {
        try await CashAPI.request("payments/checkout/status", body: ["paymentNo": paymentNo, "cancel": cancel])
    }
}

enum CashAPI {
    static func request<T: Decodable>(_ path: String, body: [String: Any]? = nil) async throws -> T {
        guard let url = URL(string: APIClient.shared.baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/" + path) else { throw APIError.invalidURL }
        var request = URLRequest(url: url)
        if let body { request.httpMethod = "POST"; request.httpBody = try JSONSerialization.data(withJSONObject: body); request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, _) = try await APIClient.shared.sessionData(for: request)
        let response = try JSONDecoder().decode(APIResponse<T>.self, from: data)
        guard response.isSuccess, let value = response.data else { throw APIError.serverError(response.code, response.message) }
        return value
    }
    static func money(_ cents: Int64) -> String { String(format: "%.2f", Double(cents) / 100) }
}
@MainActor enum CashCheckout {
    private static var active = false
    static func pay(_ kind: String, _ no: String) async throws -> PaymentCreateResult {
        guard !active else { throw APIError.serverError(409, "请先完成当前收银操作") }
        active = true; defer { active = false }
        let owner = AuthStore.shared.requestSession
        let quote: CashQuote = try await CashAPI.request("payments/checkout/quote", body:["orderType":kind,"orderNo":no])
        guard AuthStore.shared.sessionID == owner.id else { throw CancellationError() }
        if let paid = quote.payment, paid.status == "success" { return PaymentCreateResult(id: paid.id, paymentNo: paid.paymentNo, payUrl: nil) }
        guard var top = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).filter({ $0.activationState == .foregroundActive }).flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else { throw CancellationError() }
        while let next = top.presentedViewController { top = next }
        return try await withCheckedThrowingContinuation { continuation in
            var host: UIHostingController<NativeCashier>?
            var finished = false
            let complete: (Result<PaymentCreateResult, Error>) -> Void = { result in
                guard !finished else { return }; finished = true
                host?.dismiss(animated: true) { continuation.resume(with: result); host = nil }
            }
            host = UIHostingController(rootView: NativeCashier(quote: quote, kind: kind, no: no, owner: owner, finish: complete))
            host?.isModalInPresentation = true
            host?.sheetPresentationController?.detents = [.medium(), .large()]
            host?.sheetPresentationController?.prefersGrabberVisible = false
            if let host { top.present(host, animated: true) }
        }
    }
}
private struct NativeCashier: View {
    @State var quote: CashQuote; let kind: String; let no: String; let owner: AuthRequestSession
    let finish: (Result<PaymentCreateResult, Error>) -> Void
    @Environment(\.scenePhase) private var phase
    @State private var pending: CashPayment?
    @State private var selectedOffer: GrowthOffer?
    @State private var busy = false
    @State private var error: String?
    @State private var stale = false
    @State private var confirmingCancel = false

    private var offer: GrowthOffer? { selectedOffer ?? quote.pricing?.snapshot.selected }
    private var amount: Int64 { offer?.payableCents ?? quote.amountCents }
    private var pendingNo: String? { pending?.paymentNo ?? quote.pendingPaymentNo }
    private var actionTitle: String {
        if busy { return L10n.text("正在确认…") }
        if pendingNo != nil { return L10n.text("继续银行卡支付") }
        return quote.mockEnabled ? L10n.text("确认模拟支付") : L10n.text("前往 Stripe 支付")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("¥" + CashAPI.money(amount)).font(.largeTitle.bold()).monospacedDigit()
                        .contentTransition(.numericText())
                    Text(L10n.text("订单 \(no)")).font(.caption).foregroundStyle(.secondary)
                }
                if let pricing = quote.pricing, let offer, pendingNo == nil {
                    Section(L10n.text("选择优惠")) {
                        ForEach(pricing.snapshot.offers) { candidate in
                            Button {
                                AppMotion.perform(AppMotion.reveal) { selectedOffer = candidate }
                            } label: {
                                HStack {
                                    Text(GrowthAPI.label(candidate.kind))
                                    Spacer()
                                    Text("¥" + GrowthAPI.money(candidate.payableCents)).monospacedDigit()
                                    Image(systemName: candidate.id == offer.id ? "checkmark.circle.fill" : "circle")
                                }
                            }.disabled(busy || stale)
                        }
                        DisclosureGroup(L10n.text("查看优惠与成长明细")) {
                            ForEach(offer.lines) { line in
                                Text(L10n.lookup(line.name) + " · ¥" + GrowthAPI.money(line.netCents))
                                if line.discountCents > 0 { Text(L10n.text("已优惠") + " ¥" + GrowthAPI.money(line.discountCents)) }
                                if !line.eligible { Text(L10n.text("不参与优惠")).font(.caption) }
                            }
                            Text(L10n.text("预计成长值") + " +\(offer.estimatedGrowth) · " + L10n.text("完成后经过 7 天观察期入账"))
                        }
                    }
                }
                Section {
                    if quote.channel != nil || pendingNo != nil {
                        Text(L10n.lookup(quote.mockEnabled ? "仅模拟收支，不会扣款。" : "Stripe 银行卡 · 退款原路返回"))
                        Button(actionTitle) { Task { await checkout(open: true) } }
                            .accessibilityIdentifier("cashier-confirm").disabled(busy || stale)
                    } else {
                        Text(L10n.text("此订单暂未开通支付"))
                    }
                    if pendingNo != nil {
                        Button(L10n.text("重新查询")) { Task { await checkout(open: false) } }.disabled(busy)
                        Button(L10n.text("关闭本次支付"), role: .destructive) { confirmingCancel = true }.disabled(busy)
                    }
                    if let error { Text(L10n.lookup(error)).foregroundStyle(Color.stateError) }
                    if stale { Button(L10n.text("重新获取报价")) { Task { await refreshQuote() } }.disabled(busy) }
                }
            }
            .workspaceTitle(L10n.text("确认支付"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L10n.text("取消"), action: cancel).disabled(busy) } }
            .confirmationDialog(L10n.text("关闭本次支付"), isPresented: $confirmingCancel) {
                Button(L10n.text("确认关闭"), role: .destructive) { Task { await checkout(open: false, closing: true) } }
            }
        }
        .onChange(of: phase) { _, value in
            if value == .active, pendingNo != nil { Task { await checkout(open: false) } }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("AskXuanPaymentReturn"))) { _ in
            if pendingNo != nil { Task { await checkout(open: false) } }
        }
    }

    private func cancel() { finish(.failure(APIError.serverError(409, "订单已保留，可稍后继续支付"))) }

    @MainActor private func refreshQuote() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let updated: CashQuote = try await CashAPI.request("payments/checkout/quote", body: ["orderType": kind, "orderNo": no])
            guard AuthStore.shared.sessionID == owner.id else { throw CancellationError() }
            if let paid = updated.payment, paid.status == "success" { await complete(paid); return }
            quote = updated
            selectedOffer = nil
            stale = false
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    @MainActor private func complete(_ payment: CashPayment) async {
        await GrowthSync.shared.refresh()
        finish(.success(PaymentCreateResult(id: payment.id, paymentNo: payment.paymentNo, payUrl: nil)))
    }

    @MainActor private func checkout(open: Bool, closing: Bool = false) async {
        guard !busy else { return }
        guard AuthStore.shared.sessionID == owner.id else { error = "登录账户已变化，请关闭重试"; return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let result: CashPayment
            if let pendingNo {
                result = try await CashPayment.status(pendingNo, cancel: closing)
            } else {
                guard let channel = quote.channel, open else { return }
                var body: [String: Any] = ["orderType": kind, "orderNo": no, "expectedCents": amount, "channel": channel]
                if let pricing = quote.pricing, let offer {
                    let held: GrowthPriceQuote = try await CashAPI.request("payments/checkout/reserve", body: [
                        "orderType": kind, "orderNo": no, "quoteId": pricing.quoteId, "offerKind": offer.kind,
                        "couponId": offer.couponId, "expectedCents": amount
                    ])
                    guard AuthStore.shared.sessionID == owner.id, held.payableCents == amount else { throw APIError.serverError(40941, "报价已变化") }
                    body["quoteId"] = held.quoteId
                }
                result = try await CashAPI.request("payments/checkout", body: body)
            }
            guard AuthStore.shared.sessionID == owner.id else { throw CancellationError() }
            if result.status == "closed" { cancel(); return }
            if result.status == "success", result.channel == quote.channel { await complete(result); return }
            if result.status == "pending", result.channel == "stripe" {
                pending = result
                if open, let url = result.checkoutURL, await UIApplication.shared.open(url) { return }
            }
            error = "正在确认支付结果，请查看收支记录"
        } catch {
            if case APIError.serverError(let code, _) = error, [40901, 40902, 40903, 40941].contains(code) { stale = true }
            self.error = error.localizedDescription
        }
    }
}

struct NativePaymentResult: View {
    let paymentNo: String
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var auth: AuthStore
    @State private var payment: CashPayment?
    @State private var busy = false
    @State private var error: String?
    @State private var confirmingCancel = false

    var body: some View {
        List {
            Section {
                if let payment {
                    Label(L10n.lookup(["success":"支付成功", "pending":"待支付", "closed":"已关闭", "failed":"支付失败", "refunded":"已退款", "refunding":"退款中"][payment.status] ?? "等待确认"),
                          systemImage: payment.status == "success" ? "checkmark.circle.fill" : "creditcard")
                    Text(paymentNo).textSelection(.enabled).font(.caption)
                    if payment.status == "pending" {
                        if let url = payment.checkoutURL {
                            Button(L10n.text("继续银行卡支付")) { UIApplication.shared.open(url) }
                        }
                        Button(L10n.text("关闭本次支付"), role: .destructive) { confirmingCancel = true }
                    }
                    if payment.gardenOrderNo != nil { NavigationLink(L10n.text("回到问玄·十方查看供奉")) { ShifangOrders() } }
                }
                if let error { Text(error).foregroundStyle(Color.stateError) }
                if busy { ProgressView() } else { Button(L10n.text("重新查询")) { Task { await refresh() } } }
            }.disabled(busy)
            NavigationLink(L10n.text("收支记录")) { WalletView() }
        }
        .workspaceTitle(L10n.text("支付结果")).toolbar(.visible, for: .navigationBar)
        .task(id: auth.sessionID) { payment = nil; await refresh() }
        .onChange(of: phase) { _, status in
            if status == .active, payment?.status == "pending" { Task { await refresh() } }
        }
        .confirmationDialog(L10n.text("关闭本次支付"), isPresented: $confirmingCancel) {
            Button(L10n.text("确认关闭"), role: .destructive) { Task { await refresh(cancel: true) } }
        }
    }

    @MainActor private func refresh(cancel: Bool = false) async {
        guard !busy else { return }
        guard !paymentNo.isEmpty, auth.isLoggedIn else { error = L10n.text("请登录后查看支付结果"); return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            payment = try await CashPayment.status(paymentNo, cancel: cancel)
            if payment?.status == "success" { await GrowthSync.shared.refresh() }
        } catch { self.error = error.localizedDescription }
    }
}
