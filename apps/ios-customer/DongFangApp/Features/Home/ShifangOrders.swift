import SwiftUI

struct ShifangCatalog: Decodable {
    struct Product: Decodable, Identifiable {
        var id: String { sku }
        let sku, title, category: String
        let amountCents: Int64
        let days: Int
    }
    struct Order: Decodable, Identifiable {
        var id: String { orderNo }
        let orderNo, title, status, category: String
        let mode, visibility, publicId: String?
        let equipped, reminders: Bool?
        let amountCents: Int64
        let expires: Int64?
        let site, hall: Int
        let details: [String: NativeSearchValue]?
        var active: Bool { status == "paid" && (expires == nil || expires == 0 || Double(expires!) > Date().timeIntervalSince1970) }
        var state: String {
            L10n.lookup(["pending":"待确认","paid":"已支付","refunded":"已退款","failed":"支付失败","cancelled":"已取消","expired":"已到期"][status] ?? status)
        }
    }
    let mode: String?
    let version: Int?
    let products: [Product]
    let orders: [Order]
    let limits: [String: [String]]?
    var modeTitle: String { mode == "mock" ? "模拟收支 · 不会扣款" : mode == "stripe_test" ? "测试支付" : "Stripe 银行卡" }
}

struct ShifangOrders: View {
    var site: Int?
    var hall: Int = 0
    var venue: String?
    var directoryVersion: Int = 0
    @State private var catalog: ShifangCatalog?
    @State private var picked: ShifangCatalog.Product?
    @State private var action: OrderAction?
    @State private var busy = false
    @State private var error: String?
    private struct OrderAction {
        let order: ShifangCatalog.Order
        let title, key: String
    }

    var body: some View {
        List {
            if let error {
                Section {
                    Text(error).foregroundStyle(Color.stateError)
                    Button(L10n.text("重新加载")) { Task { await load() } }
                }
            }
            if busy { ProgressView() }
            if let catalog {
                if let site {
                    Section(L10n.lookup(catalog.modeTitle)) {
                        if let version = catalog.version, version > 1, directoryVersion != version {
                            Text(L10n.text("目录已更新，请重新进入问玄·十方。"))
                        } else {
                            ForEach(catalog.products.filter { allowed($0, catalog: catalog) }) { product in
                                Button { picked = product } label: {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(L10n.lookup(product.title))
                                            if product.days > 0 { Text(L10n.text("\(product.days) 天")).font(.caption).foregroundStyle(.secondary) }
                                        }
                                        Spacer()
                                        Text("¥" + CashAPI.money(product.amountCents)).monospacedDigit()
                                    }
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    .sheet(item: $picked, onDismiss: { Task { await load() } }) { product in
                        GiftForm(product: product, catalog: catalog, site: site, hall: hall)
                    }
                }
                Section(L10n.text("供奉记录")) {
                    if catalog.orders.isEmpty { Text(L10n.text("还没有问玄·十方的订单。")).foregroundStyle(.secondary) }
                    ForEach(catalog.orders) { order in
                        DisclosureGroup {
                            Text(order.orderNo).textSelection(.enabled).font(.caption)
                            if let caption = order.details?["caption"]?.strings.first { Text(caption) }
                            if let name = order.details?["name"]?.strings.first { Text(name) }
                            if let expiry = order.expires, expiry > 0 {
                                Text(Date(timeIntervalSince1970: Double(expiry)), style: .date).font(.caption)
                            }
                            if (order.mode ?? "mock") == (catalog.mode ?? "mock") { controls(order) }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L10n.lookup(order.title))
                                Text((order.mode == "mock" ? "模拟 " : "") + "¥" + CashAPI.money(order.amountCents) + " · " + order.state)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .workspaceTitle(L10n.lookup(site == nil ? "供奉记录" : "随喜供养"))
        .task { await load() }
        .refreshable { await load() }
        .confirmationDialog(L10n.lookup(action?.title ?? ""), isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil } }), presenting: action) { selected in
            Button(L10n.lookup(selected.title)) { Task { await run(selected) } }
        } message: { selected in Text(selected.order.title) }
    }

    private func allowed(_ product: ShifangCatalog.Product, catalog: ShifangCatalog) -> Bool {
        guard let limits = catalog.limits?[product.sku], !limits.isEmpty else { return true }
        return limits.contains(venue ?? "")
    }

    @ViewBuilder private func controls(_ order: ShifangCatalog.Order) -> some View {
        if order.status == "pending" {
            Button(L10n.text("继续支付")) { Task { await run(.init(order: order, title: "", key: "pay")) } }.disabled(busy)
            command(order, "取消订单", "cancel")
            if order.mode == "mock" { command(order, "模拟支付失败", "failed") }
        }
        if order.active {
            if ["outfit","wood","beads"].contains(order.category) {
                if order.equipped == true { command(order, "卸下", "remove") }
                else { command(order, "使用", "equip") }
            } else if order.category != "support" {
                if order.visibility != "private" { command(order, "设为私密", "hide") }
                if order.visibility != "public" { command(order, "公开展示", "publish") }
                if order.category == "memory" {
                    if order.visibility != "link" { command(order, "仅链接可见", "link") }
                    if order.details?["died"] != nil {
                        if order.reminders == true { command(order, "关闭提醒", "silence") }
                        else { command(order, "开启提醒", "remind") }
                    }
                }
            }
            if order.mode == "mock" { command(order, "整单模拟退款", "refund") }
        }
    }

    private func command(_ order: ShifangCatalog.Order, _ title: String, _ key: String) -> some View {
        Button(L10n.lookup(title)) { action = .init(order: order, title: title, key: key) }.disabled(busy)
    }

    private func run(_ selected: OrderAction) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            if selected.key == "pay" {
                _ = try await CashCheckout.pay("garden_order", selected.order.orderNo)
            } else {
                let _: NativeSearchValue = try await CashAPI.request("payments/garden/orders/action",
                    body: ["orderNo": selected.order.orderNo, "action": selected.key])
            }
            catalog = try await CashAPI.request("payments/garden")
        } catch { self.error = error.localizedDescription }
    }

    private func load() async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do { catalog = try await CashAPI.request("payments/garden") }
        catch { self.error = error.localizedDescription }
    }
}

private struct GiftForm: View {
    let product: ShifangCatalog.Product
    let catalog: ShifangCatalog
    let site, hall: Int
    @Environment(\.dismiss) private var dismiss
    @State private var caption = ""
    @State private var signature = ""
    @State private var name = ""
    @State private var born = ""
    @State private var died = ""
    @State private var subject = "person"
    @State private var remind = false
    @State private var visibility = "private"
    @State private var key = UUID()
    @State private var orderNo: String?
    @State private var error: String?
    @State private var busy = false
    private var memory: Bool { product.category == "memory" }
    private var publicOption: Bool { ["lamp","lantern","incense","offering","bell","memory"].contains(product.category) }
    private var fields: [String] { [caption, signature, name, born, died, subject, String(remind), visibility] }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(L10n.lookup(product.title)).font(AppTypography.section)
                    Text("¥" + CashAPI.money(product.amountCents)).font(.title.bold()).monospacedDigit()
                    Text(L10n.lookup(catalog.modeTitle)).font(.caption)
                    Text(L10n.text("仅用于线上体验，不代表线下寺院服务或祈愿结果。")).font(.footnote)
                }
                if memory {
                    Section {
                        Picker(L10n.text("追思对象"), selection: $subject) {
                            Text(L10n.text("亲人")).tag("person")
                            Text(L10n.text("爱宠")).tag("pet")
                        }
                        TextField(L10n.text("名字"), text: $name)
                        TextField(L10n.text("出生日期 YYYY-MM-DD"), text: $born)
                        TextField(L10n.text("离世日期 YYYY-MM-DD"), text: $died)
                        if !died.isEmpty { Toggle(L10n.text("纪念日提醒"), isOn: $remind) }
                    }.disabled(orderNo != nil || busy)
                }
                if publicOption {
                    Section {
                        TextField(L10n.text("回向或留言"), text: $caption, axis: .vertical)
                        TextField(L10n.text("署名（选填）"), text: $signature)
                        Picker(L10n.text("可见范围"), selection: $visibility) {
                            Text(L10n.text("仅自己")).tag("private")
                            if memory { Text(L10n.text("仅链接可见")).tag("link") }
                            Text(L10n.text("公开展示")).tag("public")
                        }
                    }.disabled(orderNo != nil || busy)
                }
                if let error { Text(error).foregroundStyle(Color.stateError) }
                Button(L10n.lookup(orderNo == nil ? "确认订单" : "继续支付")) { Task { await submit() } }
                    .disabled(busy || caption.count > 120 || signature.count > 24 || (memory && (name.isEmpty || name.count > 32)))
            }
            .workspaceTitle(L10n.text("随喜供养"))
            .toolbar { Button(L10n.text("关闭")) { dismiss() }.disabled(busy) }
            .onChange(of: fields) { key = UUID() }
            .interactiveDismissDisabled(busy)
        }
    }

    private func submit() async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            if orderNo == nil {
                struct Created: Decodable { let orderNo: String }
                var details: [String: Any] = ["visibility": visibility, "caption": caption, "by": signature]
                if memory {
                    details.merge(["subject": subject, "name": name, "born": born, "died": died, "remind": !died.isEmpty && remind]) { _, new in new }
                }
                let result: Created = try await CashAPI.request("payments/garden/orders", body: [
                    "sku": product.sku, "site": site, "hall": hall, "requestId": key.uuidString.lowercased(),
                    "details": details, "version": catalog.version ?? 0
                ])
                orderNo = result.orderNo
            }
            if let orderNo {
                _ = try await CashCheckout.pay("garden_order", orderNo)
                dismiss()
            }
        } catch { self.error = error.localizedDescription }
    }
}
