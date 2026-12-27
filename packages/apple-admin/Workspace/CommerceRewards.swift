import SwiftUI

private let rewardsRoot = "/admin/marketing/rewards/"
private let prizeKinds = ["physical":"实物奖品","code":"兑换码","link":"兑换券"]
private let prizeStates = ["draft":"草稿","scheduled":"未开始","open":"参与中","paused":"库存不足，已暂停","exhausted":"奖品已抽完",
                           "full":"满员待开奖","awaiting_draw":"等待开奖","drawn":"已开奖","cancelled":"已取消","awaiting_address":"待填写地址",
                           "pending":"待发货","shipped":"已发货","completed":"已完成","delivered":"已发放"]

private extension Dictionary where Key == String, Value == Any {
    func units(_ name:String) -> Int { self[name] as? Int ?? 0 }
    func longDate(_ key:String) -> String { Date(timeIntervalSince1970:Double(units(key))).formatted(date:.numeric,time:.shortened) }
    func currency(_ key:String) -> String {
        (Decimal(units(key))/100).formatted(.currency(code:"CNY").locale(Locale(identifier:"zh_CN")))
    }
    var prizeRows: [AdminRecord] { self["prizes"] as? [AdminRecord] ?? [] }
}

private struct RewardSheet: Identifiable {
    let id = UUID()
    var campaign: AdminRecord
    let inspecting: Bool
}

struct CommerceRewards: View {
    let session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var orders = false
    @State private var page = 1
    @State private var filter = ""
    @State private var rows = [AdminRecord]()
    @State private var sheet: RewardSheet?
    @State private var operation: Operation?
    @State private var busy = false
    @State private var error = ""
    @State private var notice = ""
    private var writable: Bool { session.can("platform.marketing.write") }

    var body: some View {
        List {
            Section {
                Picker(L10n.text("积分活动"),selection:Binding(get:{orders},set:{ orders = $0; filter = ""; request() })) {
                    Text(L10n.text("活动管理")).tag(false)
                    Text(L10n.text("奖品履约")).tag(true)
                }.pickerStyle(.segmented)
                if !orders && writable {
                    HStack {
                        Button(L10n.text("创建转盘")) { edit(["kind":"wheel"]) }
                        Button(L10n.text("添加抽奖商品")) { edit(["kind":"pool"]) }
                    }.buttonStyle(.bordered)
                    Text(L10n.text("转盘与奖池扣除参与积分，不收现金。平台承担奖品预算。")).font(.footnote).foregroundStyle(.secondary)
                }
                Picker(orders ? "履约状态" : "活动类型",selection:$filter) {
                    Text(L10n.text("全部")).tag("")
                    if orders {
                        ForEach(["awaiting_address","pending","shipped","completed","delivered"],id:\.self) { Text(prizeStates[$0] ?? $0).tag($0) }
                    } else {
                        Text(L10n.text("大奖池")).tag("pool")
                        Text(L10n.text("幸运转盘")).tag("wheel")
                    }
                }.onChange(of:filter) { request() }
            }
            if !error.isEmpty {
                Text(error).foregroundStyle(.red)
                Button(L10n.text("重试")) { request(page) }
            }
            if !notice.isEmpty { Text(notice).foregroundStyle(Color("Jade")) }
            ForEach(rows,id:\.identifier) { row in
                if orders { delivery(row) } else { campaign(row) }
            }
            if rows.isEmpty && !busy && error.isEmpty { ContentUnavailableView(L10n.text("暂无记录"),systemImage:"gift") }
            if page > 1 || rows.count == 20 {
                HStack {
                    Button(L10n.text("上一页")) { request(page-1) }.disabled(page == 1)
                    Spacer()
                    Text("第 \(page) 页")
                    Spacer()
                    Button(L10n.text("下一页")) { request(page+1) }.disabled(rows.count < 20)
                }.buttonStyle(.borderless)
            }
        }
        .listStyle(.inset).scrollContentBackground(.hidden)
        .disabled(busy).overlay { if busy { ProgressView() } }
        .task(id:navigation.revision) { await load() }
        .refreshable { await load() }
        .sheet(item:$sheet) { item in
            if item.inspecting {
                RewardDetails(session:session,identifier:item.campaign.identifier,changed:{ request(page) })
            } else {
                RewardEditor(session:session,original:item.campaign) { message in
                    sheet = nil
                    notice = message
                    request()
                }
            }
        }
        .sheet(item:$operation) { action in
            OperationsEditor(session:session,action:action) { _ in notice = "已处理"; request(page) }
        }
    }

    private func campaign(_ row:AdminRecord) -> some View {
        let pool = row.firstText("kind") == "pool"
        let draft = row.firstText("status") == "draft"
        let published = row.firstText("status") == "published"
        let phase = row.firstText("phase","status")
        let endpoint = rewardsRoot + "campaigns/" + row.identifier
        let drawing = ([phase] + row.prizeRows.map { $0.firstText("phase") }).contains { ["awaiting_draw","full"].contains($0) }
        return VStack(alignment:.leading,spacing:8) {
            LabeledContent(row.firstText("title","prizeName"),value:prizeStates[phase] ?? phase).font(.headline)
            Text("\(pool ? "大奖池" : "幸运转盘") · \(row.units("pointsCost")) 积分 · 预算 \(row.currency("budget"))")
            Text(row.longDate("startsAt") + " — " + row.longDate("endsAt")).foregroundStyle(.secondary)
            ForEach(row.prizeRows,id:\.identifier) { item in
                Text(item.firstText("name") + " · " + item.currency("value"))
                Text("参与 \(item.units("participantCount")) 人 · 中奖 \(item.units("awardedCount")) / \(item.units("quantity")) 份")
                    .font(.caption)
            }
            HStack {
                Button(L10n.text("详情")) { sheet = .init(campaign:row,inspecting:true) }
                if writable && draft {
                    Button(L10n.text("编辑")) { edit(row) }
                    Button(L10n.text("发布")) {
                        if !pool && !RewardDraft.validOdds(row.prizeRows) { error = "请先编辑并成功保存每项中奖概率，再发布活动"; return }
                        operation = Operation("发布积分活动","POST",endpoint+"/publish",initial:row,destructive:true,
                                              message:"发布后参与积分、中奖概率、规则、预算、名额与截止时间冻结。请确认兑换库存与履约预算充足。")
                    }
                }
                if writable && (draft || published) && row.units("participantCount") == 0 {
                    Button(L10n.text("取消活动"),role:.destructive) {
                        operation = Operation("取消活动","POST",endpoint+"/cancel",[.init("reason",.memo,"取消原因（至少两个字）")],
                                              initial:row,destructive:true,message:"取消后保留记录并向用户显示原因。")
                    }
                }
                if writable && published && drawing {
                    Button(L10n.text("补偿开奖")) {
                        operation = Operation("补偿开奖","POST",endpoint+"/draw",initial:row,destructive:true,
                                              message:"仅对已满员或到期的奖品开奖，其他奖品继续参与。")
                    }
                }
            }.buttonStyle(.bordered)
        }.font(.callout).padding(.vertical,6)
    }

    private func delivery(_ item:AdminRecord) -> some View {
        let state = item.firstText("status")
        return VStack(alignment:.leading,spacing:6) {
            LabeledContent(item.firstText("prizeName"),value:prizeStates[state] ?? state).font(.headline)
            Text(item.firstText("code")).textSelection(.enabled)
            Text([item.firstText("receiver"),item.firstText("mobile"),item.firstText("address")].filter { !$0.isEmpty }.joined(separator:" · "))
            if state == "pending" && writable {
                Button(L10n.text("登记发货")) {
                    operation = Operation("登记奖品发货","POST",rewardsRoot+"orders/"+item.identifier+"/ship",
                                          [.init("carrier",.text,"物流公司"),.init("trackingNo",.text,"运单号（至少三位）")],initial:item,destructive:true,
                                          message:item.firstText("prizeName") + " · " + item.firstText("code"))
                }.buttonStyle(.bordered)
            } else {
                Text([item.firstText("carrier"),item.firstText("trackingNo"),item.firstText("platform")].filter { !$0.isEmpty }.joined(separator:" · "))
            }
        }.padding(.vertical,6)
    }

    private func edit(_ initial: AdminRecord) { sheet = .init(campaign:initial,inspecting:false) }
    private func request(_ n:Int = 1) { page = n; Task { await load() } }
    private func load() async {
        guard !busy else { return }
        busy = true
        error = ""
        defer { busy = false }
        do {
            let endpoint = rewardsRoot + (orders ? "orders" : "campaigns")
            let result = try await session.request("GET",endpoint,query:["page":String(page),orders ? "status":"kind":filter])
            guard let list = result as? [AdminRecord] else { throw AdminIssue("奖品列表返回格式异常") }
            rows = list
        } catch { rows = []; self.error = error.localizedDescription }
    }
}

struct RewardDraft {
    static let terms = "转盘可多次抽奖，每次消耗页面所示积分；每件抽奖商品每人限参与一次，满员或到期即开奖。不收现金。参与成功后无论是否中奖均不退回积分，失败不扣分，重复请求不重复扣分。实物奖品由平台包邮，兑换类奖品在“我的奖品”领取并按使用说明兑换。"
    static func newPrize() -> AdminRecord {
        ["id":0,"name":"","kind":"physical","image":"","value":1000,"quantity":1,"capacity":100,
         "platform":"","instructions":"","expiresAt":0,"redemptionUrl":"","stockCount":0,"probabilityBps":0]
    }
    static func odds(_ rows:[AdminRecord]) -> Int { rows.reduce(0) { $0 + $1.units("probabilityBps") } }
    static func validOdds(_ rows:[AdminRecord]) -> Bool {
        !rows.isEmpty && rows.allSatisfy { (1...10000).contains($0.units("probabilityBps")) } && odds(rows) <= 10000
    }
    static func valid(_ slots:[Int], prizes:[AdminRecord]) -> Bool {
        slots.count == 10 && slots.allSatisfy { $0 == -1 || prizes.indices.contains($0) } &&
            prizes.indices.allSatisfy(slots.contains) && slots.contains(-1) == (odds(prizes) < 10000)
    }
    static func layout(_ rows:[AdminRecord]) -> [Int] {
        let choices = Array(rows.indices) + (odds(rows) < 10000 ? [-1] : [])
        return (0..<10).map { choices[$0 % choices.count] }
    }
    static func payload(_ data:AdminRecord,prizes:[AdminRecord],slots:[Int],now:Int = Int(Date.now.timeIntervalSince1970)) throws -> AdminRecord {
        let wheel = data.firstText("kind") == "wheel"
        let ends = data.units("endsAt")
        guard !prizes.isEmpty else { throw AdminIssue("请至少添加一个奖品") }
        if wheel {
            guard validOdds(prizes),valid(slots,prizes:prizes) else { throw AdminIssue("请核对十格排布与概率。每项至少占一格，余下概率须设置谢谢参与。") }
        }
        var body = data
        var selected = [AdminRecord]()
        var capacity = 0
        var quantity = 0
        var totalCents = 0
        for prize in prizes {
            let name = prize.firstText("name").trimmingCharacters(in:.whitespacesAndNewlines)
            let type = prize.firstText("kind")
            let amount = prize.units("value"), count = prize.units("quantity")
            guard !name.isEmpty, (1...100_000_000).contains(amount), (1...(wheel ? 100000 : 1000)).contains(count) else {
                throw AdminIssue("请核对每件奖品的名称、价值和数量。")
            }
            if !wheel {
                guard (count...100000).contains(prize.units("capacity")) else { throw AdminIssue("每件奖品参与人数上限不能小于奖品数量。") }
                capacity += prize.units("capacity")
            }
            if type != "physical" {
                guard !prize.firstText("platform").isEmpty, !prize.firstText("instructions").isEmpty,
                      prize.units("expiresAt") >= ends + (wheel ? 1 : 86400) else {
                    throw AdminIssue("请填写兑换平台和兑换说明。兑换有效期应晚于活动截止，奖池还需至少保留 24 小时。")
                }
            }
            quantity += count
            totalCents += count * amount
            var item:AdminRecord = ["id":prize.units("id"),"name":name,"kind":type,"image":prize.firstText("image"),
                                   "value":amount,"quantity":count,"platform":type == "physical" ? "" : prize.firstText("platform"),
                                   "instructions":type == "physical" ? "" : prize.firstText("instructions"),
                                   "expiresAt":type == "physical" ? 0 : prize.units("expiresAt"),
                                   "redemptionUrl":type == "code" ? prize.firstText("redemptionUrl") : ""]
            let key = wheel ? "probabilityBps" : "capacity"
            item[key] = prize.units(key)
            selected.append(item)
        }
        if !wheel && prizes.count == 1 { body["title"] = selected[0].firstText("name") }
        if wheel { capacity = data.units("capacity") }
        guard (1...100000).contains(capacity), wheel || quantity <= 1000,
              (1...100_000_000).contains(data.units("pointsCost")), data.units("budget") >= totalCents,
              data.units("budget") <= 100_000_000_000, ends > data.units("startsAt"), ends > now,
              ["title","description","rules"].allSatisfy({ !body.firstText($0).trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }) else {
            throw AdminIssue("请核对活动名称、说明、规则和截止时间，预算须覆盖全部奖品。")
        }
        body["capacity"] = capacity
        body["wheelSlots"] = wheel ? slots : []
        body["prizes"] = selected
        body["prizeValue"] = prizes[0].units("value")
        body["prizeQuantity"] = quantity
        body["prizeName"] = prizes[0].firstText("name")
        return body
    }
}

private struct RewardEditor: View {
    let session: AdminSession
    let original: AdminRecord
    let done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var data = AdminRecord()
    @State private var prizes = [AdminRecord]()
    @State private var slots = [Int]()
    @State private var busy = false
    @State private var failure = ""
    private var wheel: Bool { original.firstText("kind") == "wheel" }
    private var odds: Int { RewardDraft.odds(prizes) }

    var body: some View {
        NavigationStack {
            Form {
                if !data.isEmpty {
                    Section(L10n.text("活动资料")) {
                        if wheel || prizes.count > 1 { TextField(L10n.text("活动名称"),text:$data.text("title")) }
                        TextField(L10n.text("活动介绍"),text:$data.text("description"),axis:.vertical).lineLimit(2...6)
                        TextField(L10n.text("参与规则"),text:$data.text("rules"),axis:.vertical).lineLimit(3...9)
                        TextField(L10n.text("平台预算（元）"),value:$data.decimal("budget",divisor:100),format:.number.precision(.fractionLength(0...2)))
                        TextField(L10n.text("参与积分"),value:$data.whole("pointsCost"),format:.number.grouping(.never))
                        DatePicker(L10n.text("开始时间"),selection:$data.timestamp("startsAt"))
                        DatePicker(L10n.text("截止时间"),selection:$data.timestamp("endsAt"))
                    }
                    ForEach(prizes.indices,id:\.self) { i in prize(i) }
                    if wheel {
                        Button(L10n.text("添加奖品"),systemImage:"plus") {
                            prizes.append(RewardDraft.newPrize())
                            slots = RewardDraft.layout(prizes)
                        }.disabled(prizes.count >= 10)
                        Section(L10n.text("十格转盘排布")) {
                            Text("总中奖率 \(Double(odds)/100,specifier:"%.2f")% · 谢谢参与 \(Double(max(0,10000-odds))/100,specifier:"%.2f")%")
                                .foregroundStyle(odds > 10000 ? Color.red : Color("Ink"))
                            Button(L10n.text("自动排布")) { slots = RewardDraft.layout(prizes) }
                            ForEach(slots.indices,id:\.self) { i in
                                Picker("第 \(i+1) 格",selection:$slots[i]) {
                                    if odds < 10000 { Text(L10n.text("谢谢参与")).tag(-1) }
                                    ForEach(prizes.indices,id:\.self) { j in
                                        Text("\(j+1) · " + prizes[j].firstText("name")).tag(j)
                                    }
                                }
                            }
                        }
                    }
                }
                if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
            }
            .formStyle(.grouped).disabled(busy)
            .navigationTitle(wheel ? "幸运转盘" : "奖池商品")
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { dismiss() }.disabled(busy) }
                ToolbarItem(placement:.confirmationAction) { Button(L10n.text("保存草稿")) { Task { await save() } }.disabled(busy) }
            }
            .onAppear { if data.isEmpty { prepare() } }
            .onChange(of:odds < 10000) {
                if !RewardDraft.valid(slots,prizes:prizes) { slots = RewardDraft.layout(prizes) }
            }
        }.managementSheet().interactiveDismissDisabled(busy)
    }

    @ViewBuilder private func prize(_ i:Int) -> some View {
        let value = Binding<AdminRecord>(get:{ prizes.indices.contains(i) ? prizes[i] : [:] },set:{ if prizes.indices.contains(i) { prizes[i] = $0 } })
        let locked = prizes[i].units("stockCount") > 0
        let type = prizes[i].firstText("kind")
        Section("奖品 \(i+1)") {
            TextField(L10n.text("奖品名称"),text:value.text("name"))
            Picker(L10n.text("奖品类型"),selection:value.text("kind")) {
                ForEach(prizeKinds.keys.sorted(),id:\.self) { Text(prizeKinds[$0] ?? $0).tag($0) }
            }.disabled(locked)
            TextField(L10n.text("数量"),value:value.whole("quantity"),format:.number.grouping(.never))
            if wheel {
                TextField(L10n.text("中奖概率（%）"),value:value.decimal("probabilityBps",divisor:100),format:.number.precision(.fractionLength(0...2)))
            } else {
                TextField(L10n.text("参与人数上限"),value:value.whole("capacity"),format:.number.grouping(.never))
            }
            TextField(L10n.text("单份价值（元）"),value:value.decimal("value",divisor:100),format:.number.precision(.fractionLength(0...2)))
            TextField(L10n.text("奖品图片（HTTPS，可选）"),text:value.text("image")).autocorrectionDisabled()
            if type != "physical" {
                TextField(L10n.text("兑换平台"),text:value.text("platform")).disabled(locked)
                DatePicker(L10n.text("有效期至"),selection:value.timestamp("expiresAt")).disabled(locked)
                if type == "code" { TextField(L10n.text("公开兑换入口（HTTPS，可选）"),text:value.text("redemptionUrl")) }
                TextField(L10n.text("兑换说明"),text:value.text("instructions"),axis:.vertical).lineLimit(2...7)
                Text("已存 \(prizes[i].units("stockCount")) / \(prizes[i].units("quantity")) 份。保存后在详情中导入库存。").font(.footnote)
            }
            if prizes.count > 1 {
                Button(L10n.text("移除"),role:.destructive) {
                    prizes.remove(at:i)
                    slots = RewardDraft.layout(prizes)
                }.disabled(locked)
            }
        }.onChange(of:type) {
            if type != "physical" && value.wrappedValue.units("expiresAt") == 0 { value.wrappedValue["expiresAt"] = data.units("endsAt") + 86400 }
        }
    }

    private func prepare() {
        let start = Int(Date.now.timeIntervalSince1970) + 60
        data = ["id":0,"title":"","kind":wheel ? "wheel":"pool","image":"","description":"","rules":RewardDraft.terms,
                "budget":15000,"pointsCost":10,"capacity":100,"version":1,"startsAt":start,"endsAt":start + 604800]
        for key in Array(data.keys) where original[key] != nil { data[key] = original[key] }
        prizes = original.prizeRows
        if prizes.isEmpty {
            var initial = RewardDraft.newPrize()
            initial["name"] = original.firstText("prizeName")
            initial["image"] = original.firstText("image")
            initial["quantity"] = original["prizeQuantity"] ?? 1
            initial["value"] = original["prizeValue"] ?? 10000
            initial["capacity"] = original["capacity"] ?? 100
            prizes = [initial]
        }
        slots = original["wheelSlots"] as? [Int] ?? []
        if !RewardDraft.valid(slots,prizes:prizes) { slots = RewardDraft.layout(prizes) }
    }

    private func save() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let payload = try RewardDraft.payload(data,prizes:prizes,slots:slots)
            let creating = data.units("id") == 0
            let endpoint = rewardsRoot+"campaigns" + (creating ? "" : "/" + data.identifier)
            let saved = try await session.object(creating ? "POST":"PUT",endpoint,body:payload)
            data["id"] = saved["id"]
            data["version"] = saved["version"]
            let key = wheel ? "probabilityBps":"capacity"
            guard saved.prizeRows.count == prizes.count,
                  zip(saved.prizeRows,prizes).allSatisfy({ $0.0.units(key) == $0.1.units(key) }),
                  !wheel || saved["wheelSlots"] as? [Int] == slots else {
                throw AdminIssue("奖品参与人数、概率或转盘排布未保存，请核对活动服务版本。")
            }
            var queued = await session.queueEnglish("reward-campaign",saved.identifier)
            for item in saved.prizeRows {
                let ok = await session.queueEnglish("reward-prize",item.identifier)
                queued = queued && ok
            }
            done(queued ? "草稿已保存" : "草稿已保存，部分英文任务未提交，请在管理英文中重试。")
        } catch { failure = error.localizedDescription }
    }
}

private struct RewardDetails: View {
    let session: AdminSession
    let identifier: String
    let changed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var detail = AdminRecord()
    @State private var audit = [AdminRecord]()
    @State private var auditPage = 1
    @State private var busy = false
    @State private var stock: Int?
    @State private var entries = ""
    @State private var failure = ""
    private var endpoint: String { rewardsRoot+"campaigns/"+identifier }
    private var campaign: AdminRecord { detail["campaign"] as? AdminRecord ?? [:] }
    private var permitted: Bool { session.can("platform.marketing.write") }

    var body: some View {
        NavigationStack {
            List {
                if !failure.isEmpty { Text(failure).foregroundStyle(.red); Button(L10n.text("重试")) { Task { await load() } } }
                if !campaign.isEmpty {
                    Section(campaign.firstText("title","prizeName")) {
                        Text(campaign.firstText("description"))
                        Text(campaign.firstText("rules"))
                        Text(campaign.longDate("startsAt") + " — " + campaign.longDate("endsAt"))
                        Text("\(campaign.units("pointsCost")) 积分 · 预算 \(campaign.currency("budget"))")
                        if permitted { CommerceEnglish(session:session,kind:"reward-campaign",id:identifier) }
                        verification(campaign)
                    }
                    ForEach(campaign.prizeRows,id:\.identifier) { prize in
                        Section(prize.firstText("name")) {
                            Text((prizeKinds[prize.firstText("kind")] ?? "") + " · " + prize.currency("value"))
                            Text("数量 \(prize.units("quantity")) · 已发 \(prize.units("awardedCount"))")
                            if campaign.firstText("kind") == "wheel" { Text("中奖概率 \(Double(prize.units("probabilityBps"))/100, specifier:"%.2f")%") }
                            else { Text("参与 \(prize.units("participantCount")) / \(prize.units("capacity")) 人") }
                            verification(prize)
                            if prize.firstText("kind") != "physical" {
                                Text("兑换库存 \(prize.units("stockCount")) 份 · \(prize.firstText("platform"))")
                                if permitted && campaign.firstText("status") == "draft" { inventory(prize) }
                            }
                            if permitted { CommerceEnglish(session:session,kind:"reward-prize",id:prize.identifier) }
                        }
                    }
                    Section(L10n.text("中奖记录")) {
                        let winners = detail["winners"] as? [AdminRecord] ?? []
                        if winners.isEmpty { Text(L10n.text("暂无中奖记录")) }
                        ForEach(winners,id:\.identifier) { row in
                            let name = campaign.prizeRows.first { $0.units("id") == row.units("prizeId") }?.firstText("name")
                            LabeledContent(name ?? "中奖编号",value:row.firstText("code"))
                        }
                    }
                    Section(L10n.text("操作记录")) {
                        ForEach(audit,id:\.identifier) { entry in
                            VStack(alignment:.leading,spacing:5) {
                                Text(entry.firstText("action") + " · " + entry.firstText("actor"))
                                Text(entry.firstText("detail")).font(.callout)
                                Text(entry.longDate("createdAt")).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        HStack {
                            Button(L10n.text("上一页")) { auditPage -= 1; Task { await load() } }.disabled(auditPage == 1)
                            Spacer()
                            Button(L10n.text("下一页")) { auditPage += 1; Task { await load() } }.disabled(audit.count < 20)
                        }.buttonStyle(.borderless)
                    }
                }
            }.disabled(busy).overlay { if busy { ProgressView() } }.navigationTitle(L10n.text("活动详情"))
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button(L10n.text("完成")) { dismiss() }.disabled(busy) } }
                .task { await load() }
        }.managementSheet().interactiveDismissDisabled(busy || !entries.isEmpty)
    }

    @ViewBuilder private func verification(_ row:AdminRecord) -> some View {
        if row.units("drawnAt") > 0 { LabeledContent(L10n.text("开奖时间"),value:row.longDate("drawnAt")) }
        if !row.firstText("announcement").isEmpty { Text(row.firstText("announcement")) }
        if !row.firstText("poolDigest").isEmpty { Text(row.firstText("poolDigest")).font(.caption.monospaced()).textSelection(.enabled) }
        if !row.firstText("algorithm").isEmpty { LabeledContent(L10n.text("开奖算法"),value:row.firstText("algorithm")) }
    }

    @ViewBuilder private func inventory(_ prize:AdminRecord) -> some View {
        if stock == prize.units("id") {
            Text(L10n.text("每行一个兑换码或专属 HTTPS 链接。导入后不再显示原文。")).font(.footnote)
            TextEditor(text:$entries).frame(minHeight:120).autocorrectionDisabled().privacySensitive()
            HStack {
                Button(L10n.text("取消")) { entries = ""; stock = nil }
                Spacer()
                Button(L10n.text("确认导入")) { Task { await saveStock(prize) } }.disabled(entries.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }.buttonStyle(.bordered)
        } else if stock == nil {
            Button(L10n.text("导入库存")) { stock = prize.units("id") }
        }
    }

    private func saveStock(_ prize:AdminRecord) async {
        let items = entries.split(whereSeparator:\.isNewline).map { $0.trimmingCharacters(in:.whitespaces) }.filter { !$0.isEmpty }
        guard !items.isEmpty, !busy else { return }
        busy = true
        do {
            _ = try await session.request("POST",endpoint+"/stock",body:["prizeId":prize.units("id"),"items":items])
            stock = nil
            entries = ""
            changed()
            await load()
        } catch { failure = error.localizedDescription; busy = false }
    }

    private func load() async {
        busy = true
        failure = ""
        defer { busy = false }
        do {
            detail = try await session.object("GET",endpoint)
            audit = try await session.request("GET",endpoint+"/audit",query:["page":String(auditPage)]) as? [AdminRecord] ?? []
        } catch { failure = error.localizedDescription }
    }
}
