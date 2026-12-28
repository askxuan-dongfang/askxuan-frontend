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
        let sku: String?
        let incense: Int?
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
    var room: ShifangRoom? = nil
    var orderNumber: String? = nil
    @State private var expanded: String?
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
                        GiftForm(product: product, catalog: catalog, site: site, hall: hall, room: room)
                    }
                }
                Section(L10n.text("供奉记录")) {
                    if catalog.orders.isEmpty { Text(L10n.text("还没有问玄·十方的订单。")).foregroundStyle(.secondary) }
                    if let orderNumber, !catalog.orders.isEmpty, !catalog.orders.contains(where: { $0.orderNo == orderNumber }) {
                        Text(L10n.text("未找到该供奉记录")).foregroundStyle(.secondary)
                    }
                    ForEach(ordered(catalog.orders)) { order in
                        DisclosureGroup(isExpanded: Binding(get: { expanded == order.id },
                            set: { expanded = $0 ? order.id : nil })) {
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
        .workspaceTitle((site == nil ? L10n.text("供奉记录") : L10n.text("随喜供养")))
        .task { expanded = orderNumber; await load() }
        .refreshable { await load() }
        .confirmationDialog(L10n.lookup(action?.title ?? ""), isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil } }), presenting: action) { selected in
            Button(L10n.lookup(selected.title)) { Task { await run(selected) } }
        } message: { selected in Text(selected.order.title) }
    }

    private func ordered(_ rows: [ShifangCatalog.Order]) -> [ShifangCatalog.Order] {
        guard let orderNumber, let row = rows.first(where: { $0.orderNo == orderNumber }) else { return rows }
        return [row] + rows.filter { $0.orderNo != orderNumber }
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
            if !["cancel","failed","silence","remind"].contains(selected.key) {
                await room?.offeringChanged(site: selected.order.site,order: selected.order.orderNo)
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
    let room: ShifangRoom?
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
                Button((orderNo == nil ? L10n.text("确认订单") : L10n.text("继续支付"))) { Task { await submit() } }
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
                await room?.offeringChanged(site: site,order: orderNo)
                dismiss()
            }
        } catch { self.error = error.localizedDescription }
    }
}

struct ShifangExhibit: Decodable, Identifiable, Equatable {
    struct Details: Decodable, Equatable {
        let caption, by, name, subject: String?
    }
    struct Hall: Decodable {
        let now: Int64
        let displays: [ShifangExhibit]
    }
    let id: String
    let site, hall: Int
    let sku, title, category: String
    let expires: Int64
    let mine: Bool
    let incense: Int
    let details: Details

    var canVisit: Bool { category == "memory" && UUID(uuidString:id) != nil }
    var invitation: URL {
        ShifangAPI.origin.appending(path:"yunxiu/").appending(queryItems:[
            .init(name:"site",value:String(site)), .init(name:"tablet",value:id)
        ])
    }

    static func fetch(_ site: Int) async throws -> [Self] {
        async let wall: Hall = CashAPI.request("payments/garden/hall?site=\(site)")
        async let personal: ShifangCatalog = CashAPI.request("payments/garden")
        return try await present(site: site, wall: wall, catalog: personal)
    }

    static func present(site: Int, wall: Hall, catalog: ShifangCatalog) -> [Self] {
        // Private inscriptions never get a shareable identifier, even if the order has an old public ID.
        let personal = catalog.orders.compactMap { item -> Self? in
            guard item.site == site, item.status == "paid", (catalog.mode ?? "mock") == (item.mode ?? "mock"),
                  let end = item.expires, end > wall.now else { return nil }
            let share = item.visibility == "public" || item.visibility == "link"
            let id = (share ? item.publicId : nil) ?? "local-" + item.orderNo
            func value(_ key:String) -> String? { item.details?[key]?.strings.first }
            return Self(id:id,site:site,hall:item.hall,sku:item.sku ?? "",title:item.title,category:item.category,
                        expires:end,mine:true,incense:item.incense ?? 0,
                        details:Details(caption:value("caption"),by:value("by"),name:value("name"),subject:value("subject")))
        }
        return personal + wall.displays.filter { !$0.mine && $0.site == site && $0.expires > wall.now }
    }
}

struct ShifangWall: View {
    let place: ShifangPlace
    @ObservedObject var room: ShifangRoom
    var tablet: String? = nil
    @ObservedObject private var auth = AuthStore.shared
    @State private var rows: [ShifangExhibit] = []
    @State private var selection = 0
    @State private var busy = false
    @State private var error: String?
    @State private var message: String?
    @State private var memorial: ShifangExhibit?

    private var visible: [ShifangExhibit] {
        rows.filter { item in
            switch selection {
            case 0: return item.hall == place.hall && item.category != "memory"
            case 1: return item.category == "memory"
            default: return item.mine
            }
        }
    }
    var body: some View {
        List {
            Picker(L10n.text("供奉陈列"),selection:$selection) {
                Text(L10n.text("本殿")).tag(0)
                Text(L10n.text("追思墙")).tag(1)
                Text(L10n.text("我的")).tag(2)
            }.pickerStyle(.segmented)
            if let error {
                Text(error).foregroundStyle(Color.stateError)
                Button(L10n.text("重新加载")) { Task { await load() } }
            }
            if let message { Text(message).foregroundStyle(Color.accentDefault) }
            if busy { ProgressView() }
            if visible.isEmpty && !busy && error == nil {
                ContentUnavailableView(L10n.text("暂无陈列"),systemImage:"lamp.table")
            }
            ForEach(visible) { row in
                VStack(alignment:.leading,spacing:8) {
                    Label(row.details.name ?? L10n.lookup(row.title),systemImage:row.category == "memory" ? "flower":"flame")
                        .font(.headline)
                    if let caption = row.details.caption, !caption.isEmpty { Text(caption) }
                    if let by = row.details.by, !by.isEmpty { Text(by).foregroundStyle(.secondary) }
                    HStack {
                        if row.mine { Text(L10n.text("我的")) }
                        if row.category == "memory" { Text(L10n.text("上香 \(row.incense) 次")) }
                        Spacer()
                        Text(Date(timeIntervalSince1970:Double(row.expires)),style:.date)
                        Text(L10n.text("到期"))
                    }.font(.caption).foregroundStyle(.secondary)
                    if row.canVisit {
                        HStack {
                            Button(L10n.text("上一炷香")) { memorial = row }
                            if row.mine {
                                ShareLink(item:row.invitation) { Label(L10n.text("邀请亲友"),systemImage:"square.and.arrow.up") }
                            }
                        }.buttonStyle(.bordered).disabled(busy)
                    }
                }.padding(.vertical,6)
            }
        }
        .workspaceTitle(L10n.text("供奉陈列"))
        .task(id:auth.sessionID) { rows = []; await load() }
        .refreshable { await load() }
        .confirmationDialog(memorial?.details.name ?? L10n.text("追思"),isPresented:Binding(
            get:{ memorial != nil },set:{ if !$0 { memorial = nil } }
        ),titleVisibility:.visible,presenting:memorial) { item in
            Button(L10n.text("上一炷香")) { Task { await incense(item) } }
        } message: { _ in Text(L10n.text("每人每天可上一炷香。")) }
    }

    private func load() async {
        guard auth.isLoggedIn else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            var rows = try await ShifangExhibit.fetch(place.site)
            if let tablet {
                let invited: ShifangExhibit = try await CashAPI.request("payments/garden/visit", body: ["id": tablet, "action": "visit"])
                guard invited.site == place.site, invited.canVisit else {
                    throw APIError.serverError(404, "未找到该供奉记录")
                }
                rows.removeAll { $0.id == invited.id }
                rows.insert(invited, at: 0)
                selection = 1
            }
            try Task.checkCancellation()
            self.rows = rows
        } catch { if !Task.isCancelled { rows = []; self.error = error.localizedDescription } }
    }
    private func incense(_ item:ShifangExhibit) async {
        guard item.canVisit, auth.isLoggedIn, !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let updated:ShifangExhibit = try await CashAPI.request("payments/garden/visit",body:["id":item.id,"action":"incense"])
            if let index = rows.firstIndex(where:{ $0.id == updated.id }) { rows[index] = updated }
            message = L10n.text("今日已上香")
            await room.loadExhibits(site:place.site)
        } catch { self.error = error.localizedDescription }
    }
}
