import SwiftUI

private enum GrowthArea: String, CaseIterable {
    case rules = "规则与预算", participation = "参与项目", learning = "学习与活动"
    case support = "客服分流", ledger = "客户账本", audit = "变更与审计", invoices = "优惠订单账单"
}

private extension Dictionary where Key == String, Value == Any {
    func amount(_ key: String) -> Int { (self[key] as? NSNumber)?.intValue ?? 0 }
    func money(_ key: String) -> String {
        (Decimal(amount(key)) / 100).formatted(.currency(code:"CNY").locale(Locale(identifier:"zh_CN")))
    }
    func rowsForGrowth(_ key: String) -> [AdminRecord] { self[key] as? [AdminRecord] ?? [] }
    func valueForGrowth(_ key: String) -> AdminRecord { self[key] as? AdminRecord ?? [:] }
    func timestamp(_ key: String, beijing: Bool = false) -> String {
        guard amount(key) > 0 else { return L10n.text("未设置") }
        let formatter = DateFormatter()
        if beijing { formatter.timeZone = TimeZone(identifier:"Asia/Shanghai") }
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from:Date(timeIntervalSince1970:Double(amount(key))))
    }
}

private enum GrowthLabels {
    static let titles = [
        "rules":"定时规则","rule_cancel":"取消定时规则","settings":"规则开关","budget":"补贴预算",
        "policy":"参与项目","adjustment":"成长纠正","draft":"待复核","approved":"已通过","rejected":"已驳回",
        "shop_sku":"商城规格","material_sku":"材料规格","material":"材料","temple_service":"寺院服务",
        "master_service":"大师服务","consultation":"即时咨询","ai_report":"现金报告",
        "profile":"完善资料","learning":"每日学习","note":"记录行动","activity":"参与活动","review":"真实评价",
        "current":"当前生效","scheduled":"待生效","historical":"历史版本","cancelled":"已取消",
        "contents":"学习内容","activities":"官方活动","attendance":"参与核验","support":"回复用户",
        "level":"等级优惠预算","coupon":"升级礼券预算","day":"每日","month":"每月","once":"一次"
    ]
    static func title(_ key: String) -> String { L10n.lookup(titles[key] ?? key) }
}

private struct GrowthEdit: Identifiable {
    let id = UUID()
    let kind: String
    let initial: AdminRecord
    init(_ kind: String, _ initial: AdminRecord = [:]) {
        self.kind = kind
        self.initial = initial
    }
}

struct GrowthDesk: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.scenePhase) private var phase
    @State private var area = GrowthArea.rules
    @State private var busy = false
    @State private var failure = ""
    @State private var notice = ""
    @State private var dashboard = AdminRecord()
    @State private var history = AdminRecord()
    @State private var rulesPage = 1
    @State private var policies = [AdminRecord]()
    @State private var contents = [AdminRecord]()
    @State private var events = [AdminRecord]()
    @State private var bills = [AdminRecord]()
    @State private var support = [AdminRecord]()
    @State private var audit = [AdminRecord]()
    @State private var user = ""
    @State private var customer = AdminRecord()
    @State private var customerPage = 1
    @State private var editor: GrowthEdit?
    @State private var operation: Operation?

    private var provider: Bool { session.role == .temple }
    private var root: String { provider ? "/payments/growth/provider/" : "/payments/growth/admin/" }
    private var tabs: [GrowthArea] {
        provider ? [.rules,.participation,.invoices] : [.rules,.participation,.learning,.support,.ledger,.audit]
    }

    var body: some View {
        VStack(spacing:0) {
            ScrollView(.horizontal) {
                HStack(spacing:8) {
                    ForEach(tabs,id:\.rawValue) { tab in
                        let label = provider && tab == .rules ? "成长规则" : tab.rawValue
                        Button(L10n.lookup(label)) { area = tab; notice = "" }
                            .managementTab(selected:area == tab)
                            .accessibilityAddTraits(area == tab ? .isSelected : [])
                    }
                }.padding(.horizontal,16).padding(.vertical,9)
            }.scrollIndicators(.hidden).disabled(busy)
            List {
                if !failure.isEmpty {
                    Label(failure,systemImage:"exclamationmark.triangle").foregroundStyle(.red)
                    Button(L10n.text("重试")) { Task { await load() } }
                }
                if !notice.isEmpty { Text(notice).foregroundStyle(Color("Jade")) }
                switch area {
                case .rules: rules
                case .participation: participation
                case .learning: learning
                case .support: requests
                case .ledger: ledger
                case .audit: changes
                case .invoices: invoices
                }
            }
            .listStyle(.inset).scrollContentBackground(.hidden)
            .disabled(busy)
            .overlay { if busy { ProgressView() } }
            .refreshable { await load() }
        }
        .task(id:area) { await load() }
        .onChange(of:navigation.revision) { Task { await load() } }
        .task(id:phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for:.seconds(15)) } catch { return }
                if editor == nil && operation == nil && area != .ledger { await load(silent:true) }
            }
        }
        .sheet(item:$editor) { item in
            GrowthForm(session:session, edit:item) { message in
                editor = nil
                notice = L10n.lookup(message)
                Task { await load() }
            }
        }
        .sheet(item:$operation) { item in
            OperationsEditor(session:session,action:item) { _ in
                notice = L10n.text("已保存")
                Task { await load() }
            }
        }
    }

    private func load(silent: Bool = false) async {
        guard !busy else { return }
        if !silent { busy = true }
        failure = ""
        let selected = area
        defer { if !silent { busy = false } }
        do {
            if selected == .rules {
                let page = rulesPage
                let value = try await session.object("GET", root + "rules", query:["page":String(page)])
                if page == rulesPage { history = value }
            }
            if !provider && [.rules,.participation,.audit].contains(selected) {
                dashboard = try await session.object("GET", root + "dashboard")
                policies = dashboard.rowsForGrowth("policies")
            }
            switch selected {
            case .participation where provider: policies = try await collection("policies")
            case .invoices: bills = try await collection("bills")
            case .learning:
                contents = try await collection("contents")
                events = try await collection("activities")
            case .support: support = try await collection("support")
            case .audit: audit = try await collection("audit")
            case .ledger:
                if !customer.isEmpty { try await lookup(customerPage) }
            default: break
            }
        } catch {
            if !Task.isCancelled && area == selected { failure = error.localizedDescription }
        }
    }

    private func collection(_ endpoint: String) async throws -> [AdminRecord] {
        let result = try await session.request("GET", root + endpoint)
        if result is NSNull { return [] }
        guard let rows = result as? [AdminRecord] else { throw AdminIssue("成长数据不完整，请重新加载") }
        return rows
    }

    @ViewBuilder private var rules: some View {
        let releases = history.rowsForGrowth("items")
        Section(L10n.text("成长规则与历史版本")) {
            Text(L10n.text("规则按北京时间生效，已支付订单沿用确认时的快照。")).font(.footnote).foregroundStyle(.secondary)
            ForEach(releases.indices,id:\.self) { i in
                let release = releases[i]
                let version = release.firstText("version")
                let status = release.firstText("status")
                let time = release.timestamp(release.amount("effectiveAt") > 0 ? "effectiveAt" : "createdAt",beijing:true)
                DisclosureGroup(version + " · " + GrowthLabels.title(status) + " · " + time) {
                    GrowthDetails(release:release)
                    if !provider && status == "scheduled" {
                        Button(L10n.text("申请取消定时发布")) { editor = GrowthEdit("rule_cancel", ["version":version]) }
                    }
                }
            }
            if rulesPage > 1 || history["hasMore"] as? Bool == true {
                pages(rulesPage,more:history["hasMore"] as? Bool == true) { n in rulesPage = n; Task { await load() } }
            }
            if !provider, let current = releases.first(where:{ $0.firstText("version") == history.firstText("currentVersion") }) {
                Button(L10n.text("定时发布新规则"), systemImage:"calendar.badge.clock") { editor = GrowthEdit("rules",current) }
                    .managementTab(selected:true)
            }
        }
        if !provider, let settings = dashboard["settings"] as? AdminRecord {
            Section(L10n.text("成长规则")) {
                LabeledContent(L10n.text("开放成长服务"),value:AdminDisplay.value(settings["enabled"],"enabled"))
                LabeledContent(L10n.text("启用等级折扣"),value:AdminDisplay.value(settings["discountsEnabled"],"enabled"))
                Button(L10n.text("提交开关变更")) { editor = GrowthEdit("settings",settings) }
            }
            Section(L10n.text("补贴预算")) {
                let budgets = dashboard.rowsForGrowth("budgets")
                ForEach(budgets.indices,id:\.self) { i in
                    let budget = budgets[i]
                    VStack(alignment:.leading,spacing:7) {
                        LabeledContent(GrowthLabels.title(budget.firstText("kind")),value:budget.money("totalCents")).font(.headline)
                        Text(L10n.text("占用") + " " + budget.money("heldCents") + " · " + L10n.text("已用") + " " + budget.money("spentCents"))
                        Button(L10n.text("提交预算变更")) { editor = GrowthEdit("budget",budget) }.buttonStyle(.bordered)
                    }.padding(.vertical,6)
                }
            }
            Section {
                Button(L10n.text("成长纠正")) { editor = GrowthEdit("adjustment") }
                Text(L10n.text("五级规则统一生效。金额、白名单和人工补偿均需另一位管理员复核。")).font(.footnote)
            }
        }
    }

    @ViewBuilder private var participation: some View {
        Section {
            if provider {
                Text(L10n.text("只有启用且获得同意的项目参与优惠。已支付订单沿用确认时的价格。"))
            } else {
                Text(L10n.text("项目默认关闭。需明确成本、最低贡献和单件补贴上限；专业服务还需服务方同意。"))
                Button(L10n.text("新增项目"),systemImage:"plus") { editor = GrowthEdit("policy") }.managementTab(selected:true)
            }
        }
        ForEach(policies.indices,id:\.self) { i in
            let item = policies[i]
            let consent = item["consent"] as? Bool == true
            VStack(alignment:.leading,spacing:7) {
                Text(item.firstText("title") + " · " + item.firstText("itemId")).font(.headline)
                Text(GrowthLabels.title(item.firstText("itemType")) + " · " + L10n.lookup(item["enabled"] as? Bool == true ? "平台已启用" : "平台未启用"))
                Text(L10n.lookup(consent ? "已同意参与" : "尚未同意"))
                if provider {
                    let label = L10n.lookup(consent ? "停止后续参与" : "同意参与")
                    Button(label) {
                        operation = Operation(label,"POST",root+"consent",fixed:[
                            "itemType":item.firstText("itemType"),"itemId":item.firstText("itemId"),
                            "revision":item.amount("revision"),"consent":!consent
                        ],initial:item,message:"已支付订单沿用确认时的价格。")
                    }
                } else {
                    LabeledContent(L10n.text("单件补贴上限"), value:item.money("subsidyCapCents"))
                    Button(L10n.text("编辑")) { editor = GrowthEdit("policy",item) }
                }
            }.buttonStyle(.bordered).font(.callout).padding(.vertical,6)
        }
        if policies.isEmpty && !busy && failure.isEmpty { Text(L10n.text("暂无待确认的项目")) }
    }

    @ViewBuilder private var invoices: some View {
        Text(L10n.text("平台补贴不改变已确认的服务结算规则。个人成长账户与工作身份分开。")).font(.footnote)
        ForEach(bills.indices,id:\.self) { i in
            let item = bills[i]
            VStack(alignment:.leading,spacing:5) {
                LabeledContent(item.firstText("orderNo"),value:L10n.lookup(item.firstText("status") == "refunded" ? "已退款" : "已支付")).font(.headline)
                LabeledContent(L10n.text("合同金额"),value:item.money("contractGrossCents"))
                LabeledContent(L10n.text("用户实付"),value:item.money("customerPaidCents"))
                LabeledContent(L10n.text("平台补贴"),value:item.money("platformSubsidyCents"))
            }.monospacedDigit().padding(.vertical,6)
        }
        if bills.isEmpty && !busy && failure.isEmpty { Text(L10n.text("暂无优惠订单")) }
    }

    @ViewBuilder private var learning: some View {
        Section(L10n.text("学习内容")) {
            Button(L10n.text("新增内容"),systemImage:"plus") { editor = GrowthEdit("contents") }
            ForEach(contents,id:\.identifier) { item in
                VStack(alignment:.leading,spacing:5) {
                    Text(item.recordTitle).font(.headline)
                    Text(L10n.lookup(item["enabled"] as? Bool == true ? "已开放" : "未开放"))
                    Button(L10n.text("编辑")) { editor = GrowthEdit("contents",item) }.buttonStyle(.bordered)
                }
            }
        }
        Section(L10n.text("官方活动")) {
            Button(L10n.text("新增活动"),systemImage:"plus") { editor = GrowthEdit("activities") }
            ForEach(events,id:\.identifier) { item in
                VStack(alignment:.leading,spacing:6) {
                    Text("#\(item.identifier) " + item.recordTitle).font(.headline)
                    Text(item.timestamp("startsAt") + " — " + item.timestamp("endsAt"))
                    HStack {
                        Button(L10n.text("编辑")) { editor = GrowthEdit("activities",item) }
                        Button(L10n.text("参与核验")) { editor = GrowthEdit("attendance", ["id":item.amount("id")]) }
                    }.buttonStyle(.bordered)
                }
            }
        }
        Button(L10n.text("参与核验")) { editor = GrowthEdit("attendance") }
    }

    @ViewBuilder private var requests: some View {
        Text(L10n.text("先按紧急程度，再在同紧急程度下优先处理致远及以上用户。")).font(.footnote)
        if support.isEmpty && !busy && failure.isEmpty { Text(L10n.text("暂无客服诉求")) }
        ForEach(support,id:\.identifier) { item in
            VStack(alignment:.leading,spacing:6) {
                LabeledContent(item.firstText("userId") + " · L\(item.amount("level"))",
                               value:L10n.lookup(item.firstText("status") == "replied" ? "已回复" : "待处理"))
                Text(item.firstText("body")).textSelection(.enabled)
                Button(L10n.text("回复用户")) { editor = GrowthEdit("support",item) }.buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder private var ledger: some View {
        Section {
            Text(L10n.text("仅展示记账依据，不展示私人行动记录正文。")).font(.footnote)
            HStack {
                TextField(L10n.text("用户 ID"),text:$user).textFieldStyle(.roundedBorder)
                    .onSubmit { search(1) }
                    .onChange(of:user) { customer = [:] }
                Button(L10n.text("查询")) { search(1) }.buttonStyle(.bordered)
                    .disabled(user.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || user.count > 64)
            }
        }
        if customer["exists"] as? Bool == true {
            let level = customer.valueForGrowth("level")
            let events = customer.rowsForGrowth("events")
            Section(customer.firstText("userId") + " · L\(level.amount("code")) \(level.firstText("name")) · \(customer.amount("total")) 成长值") {
                ForEach(events,id:\.identifier) { event in
                    VStack(alignment:.leading, spacing:6) {
                        Text("#" + event.identifier + " · " + GrowthLabels.title(event.firstText("kind"))).font(.headline)
                        Text(event.firstText("referenceNo") + " · " + event.timestamp("createdAt") + " · " + event.firstText("state"))
                        Text("有效成长 \(event.amount("amount")) · 已记账 \(event.amount("applied"))")
                        Button(L10n.text("申请纠正此事件")) {
                            editor = GrowthEdit("adjustment",["userId":customer.firstText("userId"),"sourceEventId":event.amount("id"),"amount":0])
                        }.buttonStyle(.bordered)
                    }
                }
                pages(customerPage,more:customer["hasMore"] as? Bool == true,select:search)
            }
        } else if !customer.isEmpty { Text(L10n.text("尚无成长账本")) }
    }

    private func pages(_ page:Int,more:Bool,select:@escaping(Int)->Void) -> some View {
        HStack {
            Button(L10n.text("上一页")) { select(page-1) }.disabled(page <= 1)
            Spacer()
            Text(String(page)).monospacedDigit()
            Spacer()
            Button(L10n.text("下一页")) { select(page+1) }.disabled(!more)
        }.buttonStyle(.borderless)
    }

    private func search(_ page: Int) {
        guard !busy, !user.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty, user.count <= 64 else { return }
        busy = true
        failure = ""
        Task {
            defer { busy = false }
            do { try await lookup(page) } catch { failure = error.localizedDescription }
        }
    }

    private func lookup(_ page:Int) async throws {
        customer = [:]
        customer = try await session.object("GET", root + "account",query:["page":String(page),"userId":user.trimmingCharacters(in:.whitespacesAndNewlines)])
        customerPage = page
    }

    @ViewBuilder private var changes: some View {
        Section(L10n.text("待复核与历史变更")) {
            ForEach(dashboard.rowsForGrowth("proposals"),id:\.identifier) { item in
                let state = item.firstText("status")
                let creator = item.firstText("createdBy")
                VStack(alignment:.leading,spacing:7) {
                    LabeledContent("#" + item.identifier + " " + GrowthLabels.title(item.firstText("kind")),value:GrowthLabels.title(state)).font(.headline)
                    Text(item.firstText("reason"))
                    Text("申请人 \(creator) · 复核人 \(item.firstText("approvedBy"))").foregroundStyle(.secondary)
                    if let value = try? JSONSerialization.jsonObject(with:Data(item.firstText("payload").utf8)) as? AdminRecord {
                        DisclosureGroup(L10n.text("查看详情")) { RecordFields(data:value) }
                    }
                    if state == "draft" {
                        if creator == session.userID {
                            Text(L10n.text("配置与补偿需由另一位管理员复核")).font(.footnote)
                        } else {
                            HStack {
                                Button(L10n.text("通过复核")) { approve(item,true) }
                                Button(L10n.text("驳回"),role:.destructive) { approve(item,false) }
                            }.buttonStyle(.bordered)
                        }
                    }
                }.padding(.vertical,6)
            }
        }
        Section(L10n.text("审计记录")) {
            ForEach(audit.indices,id:\.self) { index in
                DisclosureGroup(L10n.text("记录") + " \(index + 1)") { RecordFields(data:audit[index]) }
            }
        }
    }

    private func approve(_ item:AdminRecord,_ pass:Bool) {
        let message = "\(GrowthLabels.title(item.firstText("kind"))) · #\(item.identifier)\n\(item.firstText("reason"))"
        operation = Operation(pass ? "通过复核" : "驳回", "POST", root+"approve",fixed:["id":item.amount("id"),"approve":pass],
                              destructive:true,message:message)
    }
}

private struct GrowthDetails: View {
    let release: AdminRecord
    private var config: AdminRecord { release.valueForGrowth("config") }
    var body: some View {
        Text(release.firstText("summary"))
        ForEach(config.rowsForGrowth("levels"),id:\.identifier) { item in
            VStack(alignment:.leading,spacing:4) {
                LabeledContent("L\(item.amount("code")) " + item.firstText("name"), value:"成长门槛 \(item.amount("threshold"))").font(.headline)
                Text("商品 \(Double(item.amount("goodsRateBps")) / 1000, specifier:"%.2f") 折 · 服务 \(Double(item.amount("serviceRateBps")) / 1000, specifier:"%.2f") 折")
                Text("礼券 \(item.money("couponMinimumCents")) 减 \(item.money("couponValueCents"))")
            }
        }
        let tasks = config.rowsForGrowth("tasks")
        ForEach(tasks.indices,id:\.self) { i in
            let row = tasks[i]
            LabeledContent(GrowthLabels.title(row.firstText("kind")), value:"+\(row.amount("award")) · \(GrowthLabels.title(row.firstText("period"))) \(row.amount("limit")) 次")
        }
        LabeledContent(L10n.text("周期任务月上限"),value:config.firstText("monthlyGrowthLimit"))
        LabeledContent(L10n.text("月优惠上限"),value:config.money("monthlyDiscountLimitCents"))
        LabeledContent(L10n.text("单单商品优惠上限"),value:config.money("goodsDiscountCapCents"))
        LabeledContent(L10n.text("单单服务优惠上限"),value:config.money("serviceDiscountCapCents"))
        LabeledContent(L10n.text("消费观察期"),value:"\(config.amount("observationDays")) 天")
        LabeledContent(L10n.text("礼券有效期"),value:"\(config.amount("couponDays")) 天")
        Text(L10n.text("成长值不可支付、兑换或转赠；随喜、运费、充值、押金、积分和模拟支付不计成长。折扣限已参与的商品和固定价服务，受服务方同意、预算及最低贡献约束。"))
            .font(.footnote).foregroundStyle(.secondary)
    }
}

private struct GrowthForm: View {
    let session: AdminSession
    let edit: GrowthEdit
    let completion: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = AdminRecord()
    @State private var reason = ""
    @State private var samples = [AdminRecord]()
    @State private var previewed: Data?
    @State private var saving = false
    @State private var dirty = false
    @State private var failure = ""
    @State private var confirm = false
    @State private var discard = false
    @State private var reloadRules = false
    private let root = "/payments/growth/admin/"
    private var kind: String { edit.kind }
    private var approval: Bool { ["settings","budget","policy","adjustment","rules","rule_cancel"].contains(kind) }
    private var config: AdminRecord { draft.valueForGrowth("config") }
    private var signature: Data? { try? JSONSerialization.data(withJSONObject:draft,options:[.sortedKeys]) }
    private var reviewed: Bool { previewed != nil && previewed == signature && !samples.isEmpty }
    private var reasonReady: Bool { reason.trimmingCharacters(in:.whitespacesAndNewlines).count >= 5 && reason.count <= 500 }
    private var submitTitle: String { approval ? L10n.text("提交复核") : L10n.text("保存") }

    var body: some View {
        NavigationStack {
            Form {
                if !draft.isEmpty {
                    if kind == "rules" { schedule }
                    else { fields }
                    if approval {
                        Section(L10n.text("变更理由（提交后由另一位管理员复核）")) {
                            TextField(L10n.text("请填写 5 至 500 个字"),text:$reason,axis:.vertical)
                                .lineLimit(3...6).onChange(of:reason) { dirty = true }
                        }
                    }
                }
                if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
            }
            .formStyle(.grouped)
            .disabled(saving)
            .overlay { if saving { ProgressView() } }
            .navigationTitle(GrowthLabels.title(kind))
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button(L10n.text("取消")) { if dirty { discard = true } else { dismiss() } }.disabled(saving)
                }
                ToolbarItem(placement:.confirmationAction) {
                    Button(submitTitle) { confirm = true }
                        .disabled(saving || draft.isEmpty || approval && !reasonReady || kind == "rules" && !reviewed)
                }
            }
            .onAppear { if draft.isEmpty { draft = initial() } }
            .confirmationDialog(approval ? "将提交给另一位管理员复核。" : "保存后立即生效。",isPresented:$confirm,titleVisibility:.visible) {
                Button(submitTitle) { Task { await submit() } }
            }
            .confirmationDialog(L10n.text("放弃未保存的编辑？"),isPresented:$discard,titleVisibility:.visible) {
                Button(L10n.text("放弃修改"),role:.destructive) { dismiss() }
            }
            .confirmationDialog(L10n.text("重新载入将覆盖当前草稿。"),isPresented:$reloadRules,titleVisibility:.visible) {
                Button(L10n.text("重新载入当前规则"),role:.destructive) { Task { await reload() } }
            }
        }
        .managementSheet()
        .interactiveDismissDisabled(dirty || saving)
    }

    private func initial() -> AdminRecord {
        var row = edit.initial
        let now = Int(Date.now.timeIntervalSince1970)
        switch kind {
        case "rules":
            return ["version":"","baseVersion":row.firstText("version"),"effectiveAt":(now/60+60)*60,
                    "summary":"","config":row.valueForGrowth("config")]
        case "adjustment": if row.isEmpty { row = ["userId":"","sourceEventId":0,"amount":0] }
        case "policy":
            if row.isEmpty { row = ["itemType":"shop_sku","itemId":"","title":"","ownerType":"","ownerId":"",
                                     "enabled":false,"consent":false,"costCents":0,"minimumContributionCents":0,
                                     "subsidyCapCents":0,"revision":0] }
        case "contents":
            if row.isEmpty { row = ["id":0,"title":"","kind":"article","body":"","mediaUrl":"","durationSeconds":0,"enabled":false,"revision":0] }
        case "activities":
            if row.isEmpty { row = ["id":0,"title":"","description":"","startsAt":now,"endsAt":now+3600,"enabled":false] }
        case "attendance": return ["id":row.amount("id"),"userId":"","evidence":""]
        case "support": return ["id":row.amount("id"),"reply":row.firstText("reply"),"urgency":row.amount("urgency")]
        case "budget": return ["kind":row.firstText("kind"),"totalCents":row.amount("totalCents"),"revision":row.amount("revision")]
        default: break
        }
        return row
    }

    @ViewBuilder private var fields: some View {
        switch kind {
        case "settings":
            Toggle(L10n.text("开放成长服务"),isOn:toggle("enabled"))
            Toggle(L10n.text("启用等级折扣"),isOn:toggle("discountsEnabled"))
        case "budget":
            let existing = edit.initial
            Section(GrowthLabels.title(existing.firstText("kind"))) {
                LabeledContent(L10n.text("占用"),value:existing.money("heldCents"))
                LabeledContent(L10n.text("已用"),value:existing.money("spentCents"))
                number("预算总额（分）","totalCents")
                Text(L10n.text("预算默认为零，金额不能低于已用和占用之和。")).font(.footnote)
            }
        case "adjustment":
            TextField(L10n.text("用户 ID"),text:text("userId"))
            number("撤销来源事件 ID（补偿时填 0）","sourceEventId")
            number("补偿成长值（撤销时填 0，每次最多 200）","amount")
        case "policy":
            Section(L10n.text("参与项目")) {
                Picker(L10n.text("项目类型"),selection:text("itemType")) {
                    ForEach(["shop_sku","material_sku","material","temple_service","master_service","consultation","ai_report"],id:\.self) {
                        Text(GrowthLabels.title($0)).tag($0)
                    }
                }.disabled(draft.amount("revision") > 0)
                TextField(L10n.text("项目编号"),text:text("itemId")).disabled(draft.amount("revision") > 0)
                Text(L10n.text("规格填写 ID；服务填写机构或大师编码:服务编码；咨询填写大师编码；报告填写产品编码。"))
                    .font(.footnote).foregroundStyle(.secondary)
                number("单件成本（分）","costCents")
                number("单件最低贡献（分）","minimumContributionCents")
                number("单件补贴上限（分）","subsidyCapCents")
                Toggle(L10n.text("启用项目"),isOn:toggle("enabled"))
            }
        case "contents":
            TextField(L10n.text("标题"),text:text("title"))
            Picker(L10n.text("内容类型"),selection:text("kind")) {
                Text(L10n.text("文章")).tag("article")
                Text(L10n.text("音视频")).tag("media")
            }
            Section(L10n.text("正文")) {
                TextEditor(text:text("body")).frame(minHeight:180)
                if draft.firstText("kind") == "media" {
                    TextField(L10n.text("媒体地址（HTTPS）"),text:text("mediaUrl"))
                    number("时长（秒）","durationSeconds")
                } else { Text(L10n.text("文章正文需 100 至 60000 个字")).font(.footnote).foregroundStyle(.secondary) }
            }
            Toggle(L10n.text("开放学习"),isOn:toggle("enabled"))
        case "activities":
            TextField(L10n.text("活动标题"),text:text("title"))
            TextField(L10n.text("活动说明"),text:text("description"),axis:.vertical).lineLimit(3...8)
            DatePicker(L10n.text("开始时间"),selection:date("startsAt"))
            DatePicker(L10n.text("结束时间"),selection:date("endsAt"))
            Toggle(L10n.text("开放登记"),isOn:toggle("enabled"))
        case "attendance":
            number("活动 ID","id")
            TextField(L10n.text("用户 ID"),text:text("userId"))
            TextField(L10n.text("核验依据"),text:text("evidence"),axis:.vertical).lineLimit(3...8)
            Text(L10n.text("仅可核验已登记且已开始的活动；重复核验不重复奖励。")).font(.footnote)
        case "support":
            Text(edit.initial.firstText("body"))
            Picker(L10n.text("紧急程度"),selection:integer("urgency")) {
                Text(L10n.text("一般")).tag(0)
                Text(L10n.text("优先")).tag(1)
                Text(L10n.text("紧急")).tag(2)
            }
            TextField(L10n.text("回复用户"),text:text("reply"),axis:.vertical).lineLimit(4...12)
        case "rule_cancel":
            LabeledContent(L10n.text("申请取消定时发布"),value:draft.firstText("version"))
        default: EmptyView()
        }
    }

    @ViewBuilder private var schedule: some View {
        Section {
            LabeledContent(L10n.text("编辑基于版本"),value:draft.firstText("baseVersion"))
            Button(L10n.text("重新载入当前规则")) { reloadRules = true }
            TextField(L10n.text("新版本编号"),text:text("version"),prompt:Text("growth-20261227"))
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
            DatePicker(L10n.text("生效时间（北京时间）"),selection:date("effectiveAt"))
                .environment(\.timeZone, TimeZone(identifier:"Asia/Shanghai") ?? .current)
            TextField(L10n.text("面向用户的变更说明"),text:text("summary"),axis:.vertical).lineLimit(3...6)
            Text(L10n.text("先预览样例，再提交复核。只有另一位管理员通过后，规则才会在设定时间生效。复核时须距生效至少一分钟，逾期请重新申请。"))
                .font(.footnote).foregroundStyle(.secondary)
        }
        let levels = config.rowsForGrowth("levels")
        ForEach(levels.indices,id:\.self) { i in
            let level = levels[i]
            DisclosureGroup("L\(level.amount("code")) " + level.firstText("name")) {
                number("成长门槛","threshold",inside:"levels",at:i)
                number("商品倍率（万分比）","goodsRateBps",inside:"levels",at:i)
                number("服务倍率（万分比）","serviceRateBps",inside:"levels",at:i)
                number("礼券门槛（分）","couponMinimumCents",inside:"levels",at:i)
                number("礼券面额（分）","couponValueCents",inside:"levels",at:i)
            }.disabled(level.amount("code") == 1)
        }
        Section(L10n.text("任务与优惠上限")) {
            let tasks = config.rowsForGrowth("tasks")
            ForEach(tasks.indices,id:\.self) { i in
                let row = tasks[i]
                DisclosureGroup(GrowthLabels.title(row.firstText("kind")) + " · " + GrowthLabels.title(row.firstText("period"))) {
                    number("单次成长值","award",inside:"tasks",at:i)
                    number("周期次数","limit",inside:"tasks",at:i).disabled(row.firstText("period") != "month")
                }
            }
            number("周期任务月上限","monthlyGrowthLimit",inside:"config")
            number("月优惠上限（分，最高 30000）","monthlyDiscountLimitCents",inside:"config")
            number("单单商品优惠上限（分）","goodsDiscountCapCents",inside:"config")
            number("单单服务优惠上限（分）","serviceDiscountCapCents",inside:"config")
            Text(L10n.text("本规则系列保持七天观察期、礼券发放后有效三十天及北京时间边界不变。开关、项目参与和预算仍单独复核。"))
                .font(.footnote)
        }
        Section {
            Button(L10n.text("预览五档核算")) { Task { await preview() } }.managementTab(selected:true)
            if !samples.isEmpty {
                Text(L10n.text("样例按商品 200 元、服务 100 元和不参与费用 30 元核算，仅供核对规则。")).font(.footnote)
                if !reviewed { Text(L10n.text("草稿已变化，请重新预览")).foregroundStyle(.orange) }
                ForEach(samples.indices,id:\.self) { i in
                    let item = samples[i]
                    let before = item.valueForGrowth("beforeLevel").amount("code")
                    let after = item.valueForGrowth("afterLevel").amount("code")
                    VStack(alignment:.leading) {
                        LabeledContent("成长值 \(item.amount("total"))",value:"L\(before) → L\(after)")
                        LabeledContent(L10n.text("应付"),value:item.valueForGrowth("before").money("payableCents") + " → " + item.valueForGrowth("after").money("payableCents"))
                    }
                }
            }
        }
    }

    private func text(_ key:String) -> Binding<String> {
        Binding(get:{ draft.firstText(key) },set:{ draft[key] = $0; dirty = true })
    }

    private func date(_ key:String) -> Binding<Date> {
        Binding(get:{ Date(timeIntervalSince1970:Double(draft.amount(key))) },set:{ draft[key] = Int($0.timeIntervalSince1970) / 60 * 60; dirty = true })
    }

    private func toggle(_ key:String) -> Binding<Bool> {
        Binding(get:{ draft[key] as? Bool == true },set:{ draft[key] = $0; dirty = true })
    }

    private func integer(_ key:String, inside:String = "", at index:Int? = nil) -> Binding<Int> {
        Binding(get: {
            guard !inside.isEmpty else { return draft.amount(key) }
            if let index { return config.rowsForGrowth(inside)[index].amount(key) }
            return config.amount(key)
        }, set: { next in
            dirty = true
            guard !inside.isEmpty else { draft[key] = next; return }
            var value = config
            if let index {
                var entries = value.rowsForGrowth(inside)
                entries[index][key] = next
                value[inside] = entries
            } else { value[key] = next }
            draft["config"] = value
        })
    }

    private func number(_ label:String,_ key:String,inside:String = "",at index:Int? = nil) -> some View {
        LabeledContent(L10n.lookup(label)) {
            TextField(L10n.lookup(label),value:integer(key,inside:inside,at:index),format:.number.grouping(.never))
                .labelsHidden()
                .multilineTextAlignment(.trailing).monospacedDigit().frame(minWidth:84)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
        }
    }

    private func validate() throws {
        func length(_ key:String,_ limits:ClosedRange<Int>) -> Bool {
            limits.contains(draft.firstText(key).trimmingCharacters(in:.whitespacesAndNewlines).count)
        }
        switch kind {
        case "rules":
            guard draft.firstText("version").range(of:"^growth-[a-zA-Z0-9][a-zA-Z0-9._-]{0,23}$",options:.regularExpression) != nil,
                  length("summary",5...500) else { throw AdminIssue("请填写有效的新版本编号和 5 至 500 字变更说明。") }
            guard Double(draft.amount("effectiveAt")) > Date.now.timeIntervalSince1970 + 60 else { throw AdminIssue("复核时距生效时间至少一分钟。") }
            let levels = config.rowsForGrowth("levels")
            guard levels.count == 5, levels.allSatisfy({
                (0...10_000_000).contains($0.amount("threshold")) && (5000...10000).contains($0.amount("goodsRateBps")) &&
                (5000...10000).contains($0.amount("serviceRateBps")) && (0...10000).contains($0.amount("couponValueCents")) &&
                (0...100_000_000).contains($0.amount("couponMinimumCents"))
            }) else { throw AdminIssue("请核对五档门槛、折扣与礼券设置。") }
            guard config.rowsForGrowth("tasks").allSatisfy({
                (1...200).contains($0.amount("award")) && (1...($0.firstText("period") == "month" ? 31 : 1)).contains($0.amount("limit"))
            }), (1...10000).contains(config.amount("monthlyGrowthLimit")),
                  (0...30000).contains(config.amount("monthlyDiscountLimitCents")),
                  (0...100_000_000).contains(config.amount("goodsDiscountCapCents")),
                  (0...100_000_000).contains(config.amount("serviceDiscountCapCents")) else {
                throw AdminIssue("请核对单次成长值、周期次数和优惠上限。")
            }
        case "budget":
            let minimum = edit.initial.amount("heldCents") + edit.initial.amount("spentCents")
            guard draft.amount("totalCents") >= minimum, draft.amount("totalCents") <= 100_000_000 else {
                throw AdminIssue("预算总额不能低于已用和占用之和，最高 100000000 分。")
            }
        case "adjustment":
            let source = draft.amount("sourceEventId"), amount = draft.amount("amount")
            guard length("userId",1...64), (source > 0 && amount == 0) || (source == 0 && (1...200).contains(amount)) else {
                throw AdminIssue("请填写用户 ID，并选择撤销一笔来源事件或补偿 1 至 200 成长值。")
            }
        case "policy":
            guard length("itemId",1...128), ["costCents","minimumContributionCents","subsidyCapCents"].allSatisfy({ (0...100_000_000).contains(draft.amount($0)) }) else {
                throw AdminIssue("请填写项目编号和有效的成本、最低贡献与补贴上限。")
            }
        case "contents":
            guard length("title",1...120), length("body",(draft.firstText("kind") == "article" ? 100 : 0)...60000) else { throw AdminIssue("请核对标题及正文长度。") }
            if draft.firstText("kind") == "media" {
                guard let url = URL(string:draft.firstText("mediaUrl")), url.scheme == "https", url.host != nil,
                      (60...7200).contains(draft.amount("durationSeconds")) else { throw AdminIssue("请输入 HTTPS 媒体地址和 60 至 7200 秒的时长。") }
            }
        case "activities":
            guard length("title",1...120), length("description",1...2000), draft.amount("endsAt") > draft.amount("startsAt") else { throw AdminIssue("请核对活动信息及起止时间。") }
        case "attendance":
            guard draft.amount("id") > 0, length("userId",1...64), length("evidence",1...255) else { throw AdminIssue("请填写活动 ID、用户 ID 和核验依据。") }
        case "support":
            guard length("reply",1...2000) else { throw AdminIssue("回复需 1 至 2000 字。") }
        default: break
        }
    }

    private func reload() async {
        saving = true
        defer { saving = false }
        do {
            let history = try await session.object("GET", root + "rules",query:["page":"1"])
            guard let live = history.rowsForGrowth("items").first(where:{ $0.firstText("version") == history.firstText("currentVersion") }) else {
                throw AdminIssue("暂未获取当前规则")
            }
            draft["baseVersion"] = live.firstText("version")
            draft["config"] = live.valueForGrowth("config")
            previewed = nil
            samples = []
            failure = ""
        } catch { failure = error.localizedDescription }
    }

    private func preview() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do {
            try validate()
            let before = signature
            let result = try await session.object("POST",root+"rules/preview",body:["rule":draft])
            guard before == signature else { return }
            samples = result.rowsForGrowth("samples")
            guard !samples.isEmpty else { throw AdminIssue("未收到规则核算样例。") }
            previewed = before
            failure = ""
        } catch { failure = error.localizedDescription }
    }

    private func submit() async {
        guard !saving, !approval || reasonReady, kind != "rules" || reviewed else { return }
        saving = true
        defer { saving = false }
        do {
            try validate()
            var body = draft
            if approval { body = ["kind":kind,"payload":draft,"reason":reason.trimmingCharacters(in:.whitespacesAndNewlines)] }
            if kind == "contents" { body = ["content":draft] }
            if kind == "activities" { body = ["activity":draft] }
            _ = try await session.request("POST",root + (approval ? "proposal" : kind),body:body)
            completion(approval ? "已提交，等待另一位管理员复核" : "已保存")
        } catch { failure = error.localizedDescription }
    }
}
