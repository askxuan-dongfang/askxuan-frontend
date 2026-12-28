import SwiftUI
import SceneKit
import UniformTypeIdentifiers

// Ten Directions has its own account-to-region assignments. The app exposes
// only the capabilities returned for this operator by opsHome.
enum GardenDirectory {
    static let groups = [
        ["运营概览", "运营概览", "在线房间"],
        ["场地与造像", "国家与地区", "寺院与场地", "殿堂", "造像", "3D 资源", "分区与维护"],
        ["祈福与供奉", "心愿与还愿", "明灯", "供奉与敬香", "追思纪念", "共建记录"],
        ["商品与订单", "商品与定价", "订单管理", "权益与到期", "退款与异常", "收入与对账"],
        ["活动与修行", "活动管理", "报名名册", "共修小组", "修行记录", "聆听时段", "修行奖励"],
        ["AI 与语音", "各殿回应", "统一风格", "试答与效果"],
        ["内容与治理", "公告与推荐", "待审心愿", "举报处理", "公开内容", "意见反馈"],
        ["基础配置", "分区主页", "多语言内容", "运营授权", "发布与回退", "操作日志", "历史归档"]
    ]
    static let jobs = ["owner":"平台超级管理员","review":"内容审核","operations":"分区运营","events":"活动管理"]
    static let catalog = ["国家与地区":"regions", "寺院与场地":"venues", "殿堂":"halls", "造像":"figures",
                          "分区与维护":"rooms", "商品与定价":"products", "聆听时段":"rooms", "修行奖励":"rewards",
                          "公告与推荐":"banners", "多语言内容":"translations", "3D 资源":"models", "发布与回退":"versions"]
    static let modes = ["待审心愿":"pending", "举报处理":"reported", "公开内容":"public", "心愿与还愿":"finished", "明灯":"lamp"]
    static let queues = ["活动管理":"events", "报名名册":"roster", "共修小组":"circles", "意见反馈":"feedback",
                         "分区主页":"site", "历史归档":"archive"].merging(modes.mapValues { _ in "posts" }) { a,_ in a }
    static let ledger = ["订单管理":"", "权益与到期":"benefits", "退款与异常":"exceptions", "收入与对账":"",
                         "供奉与敬香":"offerings", "追思纪念":""]
    static let categories = ["support":"随喜", "offering":"供品", "lamp":"长明灯", "lantern":"金灯笼",
                             "incense":"敬香", "bell":"祈福钟", "memory":"追思", "outfit":"装束", "beads":"佛珠", "wood":"木鱼"]
    static let payments = ["mock":"模拟", "stripe_test":"Stripe 测试", "stripe_live":"实收"]
    static let orderStates = ["pending":"待支付", "paid":"已支付", "expired":"已到期", "failed":"失败", "cancelled":"取消",
                              "refunded":"已退款", "refunding":"退款中"]
    static func allowed(_ job: String) -> [[String]] {
        guard jobs[job] != nil else { return [] }
        if job == "owner" { return groups }
        var allowed: Set<String> = ["运营概览"]
        if job != "review" { allowed.formUnion(["活动管理", "报名名册", "共修小组"]) }
        if job != "events" { allowed.formUnion(["待审心愿", "举报处理", "公开内容", "意见反馈"]) }
        return groups.compactMap { group in
            let pages = group.dropFirst().filter(allowed.contains)
            return pages.isEmpty ? nil : [group[0]] + pages
        }
    }
}

private extension Dictionary where Key == String, Value == Any {
    func gardenRows(_ key: String) -> [AdminRecord] { self[key] as? [AdminRecord] ?? [] }
    func number(_ key: String) -> Int { (self[key] as? NSNumber)?.intValue ?? 0 }
    func flag(_ key: String) -> Bool { (self[key] as? NSNumber)?.boolValue ?? false }
    func roomName(_ site: Int) -> String {
        gardenRows("rooms").first { $0.number("site") == site }?.firstText("title") ?? L10n.text("历史场地 ") + String(site)
    }
}

private extension AdminSession {
    func garden(_ action: String, _ fields: AdminRecord = [:]) async throws -> AdminRecord {
        guard canManageGarden else { throw AdminIssue("未获十方运营授权") }
        var payload = fields
        payload["action"] = action
        return try await object("POST", "/yunxiu/api", body: payload)
    }
}

private func cash(_ cents: Int) -> String {
    (Decimal(cents) / 100).formatted(.currency(code:"CNY").locale(Locale(identifier:"zh_CN")))
}

private func gardenDate(_ milliseconds: Int) -> String {
    guard milliseconds > 0 else { return "—" }
    return Date(timeIntervalSince1970: Double(milliseconds) / 1000).formatted(date: .abbreviated, time: .shortened)
}

struct GardenDesk: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.scenePhase) private var phase
    @State private var home = AdminRecord()
    @State private var active = "运营概览"
    @State private var site = 0
    @State private var failure = ""
    @State private var loading = false
    private var job: String { home.firstText("job") }
    private var groups: [[String]] { GardenDirectory.allowed(job) }
    private var section: [String] { groups.first { $0.dropFirst().contains(active) } ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            if !groups.isEmpty {
                HStack {
                    Menu {
                        ForEach(groups, id: \.self) { group in
                            Section(L10n.lookup(group[0])) {
                                ForEach(group.dropFirst(), id: \.self) { name in
                                    Button { active = name } label: {
                                        if active == name { Label(L10n.lookup(name),systemImage:"checkmark") }
                                        else { Text(L10n.lookup(name)) }
                                    }
                                }
                            }
                        }
                    } label: {
                        Label(L10n.lookup(section.first ?? active), systemImage: "line.3.horizontal")
                    }
                    .fixedSize()
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(L10n.lookup(GardenDirectory.jobs[job] ?? ""))
                        Text((home.flag("maintenance") ? L10n.text("维护中") : L10n.text("已发布")) + " v" + home.firstText("version"))
                    }.font(.caption).foregroundStyle(.secondary)
                }.padding(.horizontal, 16).padding(.vertical, 8)
                if section.count > 2 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(section.dropFirst(), id: \.self) { title in
                                Button(L10n.lookup(title)) { active = title }.managementTab(selected: active == title)
                            }
                        }.padding(.horizontal, 16).padding(.vertical, 8)
                    }.scrollIndicators(.hidden)
                }
                if (GardenDirectory.queues[active] != nil && active != "历史归档") || ["各殿回应","试答与效果"].contains(active) {
                    Picker(L10n.text("当前分区"), selection: $site) {
                        ForEach(home.gardenRows("rooms"), id: \.selfSite) { room in
                            Text(room.firstText("title") + (room.flag("closed") ? " · 休整" : "")).tag(room.number("site"))
                        }
                    }.padding(.horizontal).padding(.bottom, 6)
                }
                if !section.isEmpty {
                    if let key = GardenDirectory.catalog[active] {
                        GardenCatalog(session: session, page: active, key: key, changed: refresh)
                            .id(active + String(navigation.revision))
                    } else {
                        GardenWork(session: session, page: active, home: home, site: site, changed: refresh) { page, selected in
                            if let selected { site = selected }
                            active = page
                        }.id(active + "-\(site)-\(navigation.revision)")
                    }
                }
            } else if !failure.isEmpty {
                ContentUnavailableView {
                    Label(L10n.text("问玄·十方"), systemImage: "mountain.2")
                } description: { Text(failure) } actions: {
                    Button(L10n.text("重试")) { Task { await refresh() } }.buttonStyle(.borderedProminent)
                }
            } else { ProgressView() }
        }
        .task(id: navigation.revision) { await refresh() }
        .task(id: active) {
            guard ["运营概览","在线房间"].contains(active) else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                if phase == .active { await refresh() }
            }
        }
    }

    private func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let next = try await session.garden("opsHome")
            let allowed = GardenDirectory.allowed(next.firstText("job"))
            guard !allowed.isEmpty else { throw AdminIssue("未获十方运营授权") }
            let rooms = next.gardenRows("rooms")
            if home.isEmpty {
                let initial = navigation.parameters(for:"/marketing/garden")
                if let location = Int(initial["site"] ?? "") { site = location }
                if let target = initial["work"] { active = target }
            }
            if !rooms.contains(where: { $0.number("site") == site }) { site = rooms.first?.number("site") ?? 0 }
            if !allowed.contains(where: { $0.dropFirst().contains(active) }) { active = "运营概览" }
            home = next
            failure = ""
        } catch {
            if !Task.isCancelled { home = [:]; failure = error.localizedDescription }
        }
    }
}

private extension Dictionary where Key == String, Value == Any {
    var selfSite: Int { number("site") }
}

private struct GardenWork: View {
    @ObservedObject var session: AdminSession
    let page: String
    let home: AdminRecord
    let site: Int
    let changed: () async -> Void
    let open: (String, Int?) -> Void
    @State private var data = AdminRecord()
    @State private var metrics = AdminRecord()
    @State private var totals = [AdminRecord]()
    @State private var search = ""
    @State private var status = ""
    @State private var filter = ""
    @State private var event = ""
    @State private var room = 0
    @State private var days = 0
    @State private var index = 1
    @State private var allFeedback = false
    @State private var busy = false
    @State private var failure = ""
    @State private var receipt = ""
    @State private var action: Operation?
    @State private var activity: EventDraft?
    @State private var staff = [AdminRecord]()
    @State private var account = ""
    @State private var job = "review"
    @State private var hall = 0
    @State private var setup = [AdminRecord]()
    @State private var question = ""
    @State private var answer = ""
    @State private var enabled = true
    @State private var voice = ""
    @State private var prompt = ""
    @State private var export = false
    @State private var report = AdminExport(data: Data())
    private var owner: Bool { home.firstText("job") == "owner" }
    private var rooms: [AdminRecord] { home.gardenRows("rooms") }
    private var zone: String { rooms.first { $0.number("site") == site }?.firstText("zone") ?? "" }
    private var queue: String? { GardenDirectory.queues[page] }
    private var rows: [AdminRecord] {
        data.gardenRows(queue ?? "posts").filter { row in
            let text = ["title","body","signature","alias","kind"].map { row.firstText($0) }.joined(separator: " ")
            return (search.isEmpty || text.localizedCaseInsensitiveContains(search)) &&
                (status.isEmpty || status == row.firstText("status")) &&
                (event.isEmpty || event == row.firstText("event")) &&
                (page != "意见反馈" || allFeedback || row.number("at") == 0)
        }
    }

    var body: some View {
        List {
            if !failure.isEmpty {
                Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                Button(L10n.text("重试")) { reload() }
            }
            if !receipt.isEmpty { Text(receipt).foregroundStyle(Color("Jade")) }
            if queue != nil { workQueue }
            else if GardenDirectory.ledger[page] != nil { ledger }
            else if ["各殿回应","统一风格","试答与效果"].contains(page) { voices }
            else if ["共建记录","运营概览"].contains(page) { overview }
            else { governance }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .overlay { if busy { ProgressView() } }
        .disabled(busy)
        .refreshable { await changed(); await read() }
        .task {
            if page == "报名名册" { status = "待确认" }
            if page == "运营概览" { days = 30 }
            if page == "追思纪念" { filter = "memory" }
            await read()
        }
        .sheet(item: $action) { operation in
            OperationsEditor(session: session, action: operation) { _ in
                receipt = operation.fixed["action"] as? String == "opsOrder" ? "已受理，请以刷新后的订单状态为准" : "已处理"
                Task { await changed(); await read() }
            }
        }
        .sheet(item: $activity) { draft in
            GardenEvent(session: session, site: site, zone: zone, home: home, initial: draft.record) {
                activity = nil
                Task { await changed(); await read() }
            }
        }
        .fileExporter(isPresented: $export, document: report, contentType: .commaSeparatedText,
                      defaultFilename: page == "报名名册" ? "十方报名名册" : "十方按项目对账") { result in
            if case .failure(let error) = result { failure = error.localizedDescription }
        }
    }

    private func reload(_ nextPage: Int = 1) {
        index = nextPage
        Task { await read() }
    }

    private func read() async {
        guard !busy else { return }
        busy = true
        failure = ""
        defer { busy = false }
        do {
            if queue != nil {
                let mode = filter.isEmpty ? GardenDirectory.modes[page] ?? "pending" : filter
                data = try await session.garden("opsRecords", ["site": page == "历史归档" ? room : site, "page": index, "mode": mode])
            } else if let state = GardenDirectory.ledger[page] {
                data = try await session.garden("opsLedger", ["room": room, "days": days, "state": status.isEmpty ? state : status,
                                                              "no": search, "category": filter, "page": index])
                totals = data.gardenRows("totals")
            } else if page == "运营概览" && owner {
                metrics = try await session.garden("opsMetrics")
                totals = try await session.garden("opsLedger", ["days": days]).gardenRows("totals")
            } else if page == "修行记录" {
                data = try await session.garden("opsMetrics")
            } else if ["运营授权","操作日志"].contains(page) {
                data = try await session.garden("opsGovern")
            } else if ["各殿回应","统一风格","试答与效果"].contains(page) {
                let info = try await session.garden("voiceInfo", ["site": site, "hall": hall])
                guard let admin = info["admin"] as? AdminRecord, let base = admin["defaults"] as? AdminRecord else {
                    throw AdminIssue("回应配置加载失败")
                }
                let settings = page == "统一风格" ? base : admin["overrides"] as? AdminRecord ?? [:]
                prompt = settings.firstText("prompt")
                voice = settings.firstText("voice")
                enabled = settings["enabled"] as? Bool ?? base.flag("enabled")
                data = base
                if page != "统一风格" { setup = try await session.garden("voiceBoard", ["site":site]).gardenRows("setup") }
                if page == "试答与效果" { metrics = try await session.garden("opsMetrics") }
            }
        } catch {
            data = [:]
            totals = []
            failure = error.localizedDescription
        }
    }

    private func perform(_ title: String, _ command: String, _ payload: AdminRecord,
                         note: Bool = false, message: String = "", initial: AdminRecord = [:]) {
        var fixed = payload
        fixed["action"] = command
        var inputs = [InputSpec]()
        if payload.firstText("change") == "extend" { inputs.append(.init("days", .integer, "补偿天数（1 至 365）")) }
        if note { inputs.append(.init(command == "opsOrder" ? "reason" : "note", .memo, "原因（1 至 150 字）")) }
        action = Operation(title, "POST", "/yunxiu/api", inputs, fixed: fixed, initial: initial, destructive: true, message: message)
    }

    private func paginate() -> some View {
        HStack {
            Button(L10n.text("上一页")) { reload(index - 1) }.disabled(index <= 1)
            Spacer()
            Text(L10n.text("第 \(index) 页")).monospacedDigit()
            Spacer()
            Button(L10n.text("下一页")) { reload(index + 1) }.disabled(!data.flag("more"))
        }.buttonStyle(.borderless)
    }
}

private extension GardenWork {
    @ViewBuilder var overview: some View {
        let online = home.gardenRows("online")
        if page == "运营概览" {
            Section {
                LabeledContent(L10n.text("当前同游"), value: "\(online.reduce(0) { $0 + $1.number("count") }) 人 · \(online.count) 房")
                ForEach([("pending","待审心愿"),("reports","举报处理"),("applications","报名名册"),("feedback","意见反馈")], id: \.0) { key, title in
                    if rooms.contains(where: { $0[key] != nil }) {
                        Button {
                            open(title, rooms.first { $0.number(key) > 0 }?.number("site"))
                        } label: {
                            HStack {
                                Text(L10n.lookup(title))
                                Spacer()
                                Text(String(rooms.reduce(0) { $0 + $1.number(key) })).monospacedDigit()
                                Image(systemName:"chevron.right").font(.caption)
                            }.frame(minHeight: 32)
                        }
                    }
                }
            }
        }
        Section(L10n.lookup(page == "运营概览" ? "分区运营" : page)) {
            ForEach(rooms, id: \.selfSite) { row in
                let code = row.number("site")
                let occupants = online.filter { $0.number("site") == code }.reduce(0) { $0 + $1.number("count") }
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(row.firstText("title")).font(.headline)
                        Spacer()
                        Text(row.flag("closed") ? "休整" : "同游 \(occupants) 人").foregroundStyle(.secondary)
                    }
                    Text("明灯 \(row.number("lights")) · 共建瓦片 \(row.number("tiles")) · 留茶 \(row.number("tea"))")
                    if page == "共建记录" {
                        Text("心愿 \(row.number("wishes")) · 已还愿 \(row.number("finished")) · 追思 \(row.number("memorials"))")
                    } else {
                        Button(L10n.text("进入分区")) {
                            open(home.firstText("job") == "events" ? "活动管理" : "待审心愿", code)
                        }.buttonStyle(.bordered)
                    }
                }.font(.callout).padding(.vertical, 5)
            }
        }
        if page == "运营概览" && owner {
            Section(L10n.text("游览与转化")) {
                Picker(L10n.text("统计期限"), selection: $days) {
                    ForEach([7,30,90], id: \.self) { Text("近 \($0) 天").tag($0) }
                }.onChange(of: days) { reload() }
                ForEach(rooms, id: \.selfSite) { row in
                    if failure.isEmpty { roomMetrics(row) }
                }
                if let stats = metrics["returns"] as? AdminRecord {
                    Text("自统计启用以来，\(stats.number("total")) 个登录账号入场，\(stats.number("again")) 个跨日复访。")
                        .foregroundStyle(.secondary).font(.footnote)
                }
            }
        }
    }

    func roomMetrics(_ room: AdminRecord) -> some View {
        let site = room.number("site")
        let format = Date.ISO8601FormatStyle().year().month().day()
        let from = Date().addingTimeInterval(-Double(days * 86400)).formatted(format)
        let counts = metrics.gardenRows("counts").filter { $0.number("site") == site && $0.firstText("day") >= from }
        let records = totals.filter { $0.number("site") == site }
        func count(_ key: String) -> Int {
            counts.filter { $0.firstText("kind") == key }.reduce(0) { $0 + $1.number("n") }
        }
        func net(_ mode: String) -> Int {
            records.filter { $0.firstText("mode") == mode }.reduce(0) { $0 + $1.number("revenue") - $1.number("returned") }
        }
        let orders = records.reduce(0) { $0 + $1.number("quantity") }
        let paid = records.reduce(0) { $0 + $1.number("paid") }
        let departures = count("departures")
        return DisclosureGroup(room.firstText("title")) {
            LabeledContent(L10n.text("入场次数"), value: String(count("visits")))
            LabeledContent(L10n.text("平均停留"), value: departures == 0 ? "—" : "\(count("staySeconds") / departures) 秒")
            LabeledContent(L10n.text("许愿 / 还愿"), value: "\(count("心愿")) / \(count("fulfilled"))")
            LabeledContent(L10n.text("AI 成功 / 失败"), value: "\(count("replies")) / \(count("errors"))")
            LabeledContent(L10n.text("付款 / 下单"), value: "\(paid) / \(orders)")
            LabeledContent(L10n.text("付款率"), value: orders == 0 ? "—" : (Double(paid) / Double(orders)).formatted(.percent.precision(.fractionLength(1))))
            LabeledContent(L10n.text("实收净额"), value: cash(net("stripe_live")))
            LabeledContent(L10n.text("模拟净额"), value: cash(net("mock")))
        }
    }

    @ViewBuilder var workQueue: some View {
        if page == "历史归档" {
            Picker(L10n.text("历史场地"), selection: $room) {
                ForEach(data.gardenRows("archive"), id: \.selfSite) { entry in Text(entry.recordTitle).tag(entry.selfSite) }
            }.onChange(of: room) { reload() }
            Text(L10n.text("仅供查询，历史场地不作为当前游客入口。")).font(.caption).foregroundStyle(.secondary)
            ForEach(["events","roster","feedback"], id: \.self) { key in
                let items = data.gardenRows(key)
                Section((["events":"活动","roster":"报名","feedback":"反馈"][key] ?? "") + " · \(items.count)") {
                    ForEach(items.indices, id: \.self) { i in
                        let item = items[i]
                        Text([item.firstText("title","body"),item.firstText("alias","start"),item.firstText("status")].filter { !$0.isEmpty }.joined(separator:" · "))
                    }
                }
            }
        } else if page == "分区主页" {
            if let config = data["site"] as? AdminRecord {
                LabeledContent(L10n.text("分区介绍"), value: config.firstText("intro"))
                LabeledContent(L10n.text("分区公告"), value: config.firstText("notice"))
                LabeledContent(L10n.text("分区状态"), value: config.flag("enabled") ? "开放" : "关闭")
            }
            Button(L10n.text("编辑分区主页")) {
                var draft = data["site"] as? AdminRecord ?? [:]
                draft["enabled"] = draft["enabled"] == nil || draft.flag("enabled")
                action = Operation("保存分区主页", "POST", "/yunxiu/api",
                                   [.init("intro",.memo,"分区介绍",optional:true), .init("notice",.memo,"分区公告",optional:true),
                                    .init("enabled",.boolean,"允许进入分区")],
                                   fixed:["action":"opsRoom","site":site], initial:draft, destructive:true,
                                   message:"保存后立即生效，允许进入分区同时受发布版配置影响。")
            }
        } else {
            Section {
                TextField(L10n.text("本页查找"), text: $search).textFieldStyle(.roundedBorder)
                if page == "活动管理" {
                    Text("按 \(zone) 当地时间显示，名额包含待确认和已确认的报名。").font(.caption)
                    Button(L10n.text("新增活动"), systemImage: "plus") { activity = EventDraft(record: [:]) }.managementTab(selected: true)
                }
                if page == "意见反馈" { Toggle(L10n.text("包含已处理"), isOn: $allFeedback) }
                if page == "心愿与还愿" {
                    Picker(L10n.text("内容类型"), selection: $filter) {
                        Text(L10n.text("已还愿")).tag("")
                        Text(L10n.text("已公开")).tag("public")
                        Text(L10n.text("待审")).tag("pending")
                    }.onChange(of: filter) { reload() }
                }
                if page == "报名名册" {
                    Picker(L10n.text("活动"), selection: $event) {
                        Text(L10n.text("全部活动")).tag("")
                        ForEach(data.gardenRows("events"), id: \.identifier) { item in
                            Text(item.recordTitle + " · " + item.firstText("start")).tag(item.identifier)
                        }
                    }
                    Picker(L10n.text("报名状态"), selection: $status) {
                        Text(L10n.text("全部状态")).tag("")
                        ForEach(["待确认","确认","驳回","取消"], id: \.self) { Text($0).tag($0) }
                    }
                    HStack {
                        Button(L10n.text("导出 CSV")) { report = AdminExport(rows: roster); export = true }
                        Button(L10n.text("打印"), systemImage: "printer") { printRoster() }
                    }.buttonStyle(.bordered).disabled(rows.isEmpty)
                }
                if queue == "posts" {
                    Text(L10n.text("仅展示主动提交审核、已公开或遭举报的同房内容。")).font(.caption).foregroundStyle(.secondary)
                }
            }
            let items = rows
            ForEach(items.indices, id: \.self) { i in queueRow(items[i]) }
            if items.isEmpty && !busy && failure.isEmpty { Text(L10n.text("当前条件下没有记录")).foregroundStyle(.secondary) }
            if index > 1 || data.flag("more") { paginate() }
        }
    }

    private var roster: [AdminRecord] {
        rows.map { ["活动": $0.firstText("title"), "时间": $0.firstText("start").replacingOccurrences(of: "T", with: " "),
                    "报名人": $0.firstText("alias"), "状态": $0.firstText("status")] }
    }

    private func printRoster() {
        let text = (["活动　时间　报名人　状态"] + roster.map { row in
            ["活动","时间","报名人","状态"].map { row.firstText($0) }.joined(separator: "　")
        }).joined(separator: "\n")
        #if os(iOS)
        let printer = UIPrintInteractionController.shared
        printer.printFormatter = UISimpleTextPrintFormatter(text: text)
        printer.present(animated: true)
        #else
        let output = NSTextView(frame: CGRect(x: 0,y: 0,width: 520,height: 800))
        output.string = text
        output.sizeToFit()
        NSPrintOperation(view: output).run()
        #endif
    }

    func queueRow(_ item: AdminRecord) -> some View {
        let subject = item.firstText("title","body","alias")
        let id = item["id"] ?? item["code"] ?? ""
        let current = item.firstText("status")
        func act(_ title: String, _ command: String, _ result: String = "", note: Bool = false) {
            perform(title, command, ["site":site,"id":id,"status":result,"open":!item.flag("open"),"paused":!item.flag("paused")],
                    note: note, message: subject + " · " + item.firstText("alias","signature","start"))
        }
        return VStack(alignment: .leading, spacing: 7) {
            Text(subject).font(.headline)
            switch page {
            case "活动管理":
                Text("\(item.firstText("start")) · 已报名 \(item.number("registered")) / \(item.number("capacity")) 人 · 待确认 \(item.number("pending")) 人")
                HStack {
                    Button(L10n.text("编辑")) { activity = EventDraft(record: item) }
                    Button(item.flag("open") ? "暂停" : "开放") { act(item.flag("open") ? "暂停报名" : "重新开放报名", "opsToggle") }
                }
            case "报名名册":
                Text(item.firstText("alias") + " · " + item.firstText("start") + " · " + current)
                if current == "待确认" {
                    HStack {
                        Button(L10n.text("确认报名")) { act("确认报名","opsRoster","确认") }
                        Button(L10n.text("驳回"), role:.destructive) { act("驳回报名","opsRoster","驳回",note:true) }
                    }
                }
            case "共修小组":
                Text("每日 \(item.firstText("minute")) · \(item.number("people")) 人 · 今日修行 \(item.number("today")) 人")
                Button(item.flag("paused") ? "恢复" : "暂停") { act(item.flag("paused") ? "恢复共修" : "暂停加入与打卡", "opsCircle") }
            case "意见反馈":
                if item.number("at") == 0 {
                    Button(L10n.text("登记处理结果")) { act("登记处理结果","opsFeedback",note:true) }
                } else {
                    Text(gardenDate(item.number("at")) + " · " + item.firstText("note"))
                }
            default:
                Text("\(item.firstText("kind")) · \(item.firstText("signature")) · \(gardenDate(item.number("created"))) · 举报 \(item.number("reports"))")
                Text("到期 \(gardenDate(item.number("expires")))")
                if item.number("finished") > 0 { Text("已还愿 · \(item.firstText("gratitude"))") }
                HStack {
                    if current == "pending" { Button(L10n.text("通过")) { act("通过并公开","opsReview","public") } }
                    if item.number("reports") > 0 { Button(L10n.text("举报不成立")) { act("举报不成立","opsReview","clear",note:true) } }
                    Button(L10n.text("下架"), role:.destructive) { act("下架内容","opsReview","hidden",note:true) }
                }
            }
        }.font(.callout).buttonStyle(.bordered).padding(.vertical, 6)
    }
}

private struct EventDraft: Identifiable {
    let id = UUID()
    let record: AdminRecord
}

private struct GardenEvent: View {
    let session: AdminSession
    let site: Int
    let zone: String
    let home: AdminRecord
    let initial: AdminRecord
    let done: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var detail = ""
    @State private var hall = ""
    @State private var start = Date.now
    @State private var deadline = Date.now
    @State private var cutoff = false
    @State private var capacity = 30
    @State private var accepting = false
    @State private var confirm = false
    @State private var saving = false
    @State private var error = ""

    private var local: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        formatter.timeZone = TimeZone(identifier: zone)
        return formatter
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField(L10n.text("活动名称"), text: $title)
                Picker(L10n.text("殿堂"), selection: $hall) {
                    Text(L10n.text("整个分区")).tag("")
                    ForEach(home.gardenRows("halls").filter { $0.selfSite == site }, id: \.identifier) {
                        Text($0.firstText("venueTitle") + " · " + $0.firstText("title")).tag($0.identifier)
                    }
                }
                DatePicker("开始时间 · \(zone)", selection: $start)
                    .environment(\.timeZone, TimeZone(identifier: zone) ?? .current)
                Toggle(L10n.text("指定报名截止时间"), isOn: $cutoff)
                if cutoff { DatePicker(L10n.text("截止 · 本机时间"),selection:$deadline) }
                Stepper("名额 \(capacity)", value: $capacity, in: 1...5000)
                TextField(L10n.text("活动说明"), text: $detail, axis: .vertical).lineLimit(2...5)
                Toggle(L10n.text("开放报名"), isOn: $accepting)
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            .formStyle(.grouped).disabled(saving)
            .navigationTitle(initial["id"] == nil ? "新增活动" : "编辑活动")
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { dismiss() }.disabled(saving) }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("保存活动")) { if accepting { confirm = true } else { save() } }.disabled(saving)
                }
            }
            .confirmationDialog("确认按 \(zone) 当地时间开放报名？",isPresented:$confirm,titleVisibility:.visible) {
                Button(L10n.text("开放报名")) { save() }
            }
            .onAppear {
                guard !initial.isEmpty else { return }
                title = initial.firstText("title")
                detail = initial.firstText("description")
                hall = initial.firstText("hall")
                capacity = initial.number("capacity")
                accepting = initial.flag("open")
                start = local.date(from: initial.firstText("start")) ?? .now
                cutoff = initial.number("deadline") > 0
                if cutoff { deadline = Date(timeIntervalSince1970: Double(initial.number("deadline")) / 1000) }
            }
        }.managementSheet().interactiveDismissDisabled(saving)
    }

    private func save() {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, title.count <= 60, detail.count <= 300 else {
            error = "请核对活动名称和说明长度"; return
        }
        saving = true
        Task {
            var body: AdminRecord = ["site":site, "title":title, "hall":hall, "description":detail,
                                     "start":local.string(from:start), "deadline":cutoff ? Int(deadline.timeIntervalSince1970 * 1000) : 0,
                                     "capacity":capacity, "open":accepting]
            body["id"] = initial["id"]
            do {
                _ = try await session.garden("opsEvent", body)
                done()
            } catch {
                self.error = error.localizedDescription
                saving = false
            }
        }
    }
}

private extension GardenWork {
    @ViewBuilder var governance: some View {
        switch page {
        case "在线房间":
            let online = home.gardenRows("online")
            Text(L10n.text("仅显示当前连接和同游昵称。移出会结束这次连接，不封禁账号。")).font(.caption)
            if online.isEmpty { Text(L10n.text("暂无在线同游")).foregroundStyle(.secondary) }
            ForEach(online.indices, id: \.self) { i in
                let room = online[i]
                let code = room.selfSite
                Section(home.roomName(code) + " · 第 \(room.number("branch")) 房 · \(room.number("count")) 人") {
                    ForEach(room.gardenRows("connections"),id:\.identifier) { item in
                        HStack {
                            Text(item.firstText("alias") + (item.flag("guest") ? " · 访客" : " · 登录用户"))
                            Spacer()
                            Button(L10n.text("移出"),role:.destructive) {
                                perform("移出此同游连接", "opsSession", ["site":code,"id":item.number("id")],
                                        note:true, message:item.firstText("alias"))
                            }.buttonStyle(.bordered)
                        }
                    }
                }
            }
        case "修行记录":
            let rows = data.gardenRows("practice")
            Text(L10n.text("最近 365 组日期与动作统计，不展示个人修行详情。")).font(.footnote)
            ForEach(rows.indices, id: \.self) { i in
                let row = rows[i]
                LabeledContent(row.firstText("day") + " · " + row.firstText("title"),
                               value: "\(row.number("people")) 人 · \(row.number("n")) 次")
            }
            if rows.isEmpty { Text(L10n.text("暂无修行记录")).foregroundStyle(.secondary) }
        case "运营授权":
            Section {
                Text(L10n.text("仅限平台客服或具有运营读取权限的自定义平台岗位。每个账号限一个分区，重新授权将替换原分工。")).font(.footnote)
                HStack {
                    TextField(L10n.text("账号或姓名"),text:$search).textFieldStyle(.roundedBorder).onSubmit(searchStaff)
                    Button(L10n.text("搜索账号"),action:searchStaff).buttonStyle(.bordered)
                }
                Picker(L10n.text("运营人员"), selection:$account) {
                    Text(L10n.text("选择平台账号")).tag("")
                    ForEach(staff, id:\.identifier) { item in
                        Text(item.firstText("name","account") + " · " + item.firstText("roleName") + " #" + item.identifier).tag(item.identifier)
                    }
                }
                Picker(L10n.text("授权分区"), selection:$room) {
                    Text(L10n.text("请选择")).tag(0)
                    ForEach(rooms,id:\.selfSite) { item in Text(item.recordTitle).tag(item.selfSite) }
                }
                Picker(L10n.text("运营岗位"),selection:$job) {
                    ForEach(["events","review","operations"], id:\.self) { Text(GardenDirectory.jobs[$0] ?? $0).tag($0) }
                }
                Button(L10n.text("确认授权")) {
                    perform("确认授权", "opsGrant", ["account":account,"site":room,"job":job],
                            message:"#\(account) · \(home.roomName(room)) · \(GardenDirectory.jobs[job] ?? "")，原分工将被替换。")
                }.disabled(account.isEmpty || room == 0).managementTab(selected:true)
            }
            Section(L10n.text("已授权人员")) {
                let authorized = data.gardenRows("staff")
                ForEach(authorized.indices,id:\.self) { i in
                    let item = authorized[i]
                    let uid = String(item.firstText("account").split(separator:":").last ?? "")
                    HStack {
                        Text("#" + uid + " · " + home.roomName(item.selfSite) + " · " + (GardenDirectory.jobs[item.firstText("job")] ?? ""))
                        Spacer()
                        Button(L10n.text("撤销"),role:.destructive) {
                            perform("撤销授权", "opsGrant", ["account":uid,"site":item.selfSite,"job":"remove"],message:"账号 #\(uid)")
                        }
                    }
                }
            }
        case "操作日志":
            TextField(L10n.text("筛选最近 200 条操作"),text:$search).textFieldStyle(.roundedBorder)
            let audit = data.gardenRows("audit").filter { row in
                search.isEmpty || ["actor","action","subject","note"].contains { row.firstText($0).localizedCaseInsensitiveContains(search) }
            }
            ForEach(audit,id:\.identifier) { item in
                VStack(alignment:.leading,spacing:6) {
                    Text(item.firstText("action") + " · " + item.firstText("note")).font(.headline)
                    Text(gardenDate(item.number("at")) + " · " + item.firstText("actor") + " · " + item.firstText("subject"))
                    Text(item.selfSite == 0 ? "全平台" : home.roomName(item.selfSite))
                }.font(.callout).padding(.vertical,5)
            }
            if audit.isEmpty { Text(L10n.text("暂无操作记录")).foregroundStyle(.secondary) }
        default: EmptyView()
        }
    }

    func searchStaff() {
        guard !busy else { return }
        busy = true
        staff = []
        account = ""
        failure = ""
        Task {
            defer { busy = false }
            do {
                let rows = try await session.object("GET","/admin/auth/accounts", query:["keyword":search,"page":"1","size":"20"])
                staff = rows.gardenRows("list").filter { user in
                    user.firstText("status") == "enabled" && !user.flag("platformDisabled") &&
                    user.firstText("templeId","masterId").isEmpty && user.number("shopId") == 0 &&
                    !["shop_admin","platform_super","temple_admin","master","customer"].contains(user.firstText("roleCode"))
                }
            } catch { failure = error.localizedDescription }
        }
    }

    @ViewBuilder var ledger: some View {
        Section {
            Picker(L10n.text("订单分区"), selection:$room) {
                Text(L10n.text("全部分区")).tag(0)
                ForEach(rooms,id:\.selfSite) { Text($0.recordTitle).tag($0.selfSite) }
            }.onChange(of:room) { reload() }
            Picker(L10n.text("统计期间"),selection:$days) {
                Text(L10n.text("全部日期")).tag(0)
                ForEach([7,30,90,365],id:\.self) { Text("近 \($0) 天").tag($0) }
            }.onChange(of:days) { reload() }
            if page != "追思纪念" {
                Picker(L10n.text("项目类型"),selection:$filter) {
                    Text(L10n.text("全部项目")).tag("")
                    ForEach(GardenDirectory.categories.keys.sorted(),id:\.self) { Text(GardenDirectory.categories[$0] ?? $0).tag($0) }
                }.onChange(of:filter) { reload() }
            }
            if page != "收入与对账" {
                Picker(L10n.text("订单状态"),selection:$status) {
                    Text(L10n.text("全部状态")).tag("")
                    ForEach(GardenDirectory.orderStates.keys.sorted(),id:\.self) { Text(GardenDirectory.orderStates[$0] ?? $0).tag($0) }
                }.onChange(of:status) { reload() }
            }
            HStack {
                TextField(L10n.text("订单号或支付单号"),text:$search).textFieldStyle(.roundedBorder).onSubmit { reload() }
                Button(L10n.text("查询")) { reload() }.buttonStyle(.bordered)
            }
        }
        if page == "收入与对账" {
            Section(L10n.text("按订单创建日统计，仅计成功退款")) {
                ForEach(["stripe_live", "stripe_test", "mock"],id:\.self) { mode in
                    let group = totals.filter { $0.firstText("mode") == mode }
                    let revenue = group.reduce(0) { $0 + $1.number("revenue") }
                    let refunded = group.reduce(0) { $0 + $1.number("returned") }
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent((GardenDirectory.payments[mode] ?? mode) + "净额", value: cash(revenue - refunded)).font(.headline)
                        Text("收款 \(cash(revenue)) · 退款 \(cash(refunded))").foregroundStyle(.secondary)
                    }
                }
                Button(L10n.text("导出核对表")) {
                    let lines: [AdminRecord] = totals.map { item in
                        ["来源":GardenDirectory.payments[item.firstText("mode")] ?? "—", "场地":place(item),
                         "商品":item.firstText("sku"), "订单":item.number("quantity"), "已支付":item.number("paid"),
                         "收款分":item.number("revenue"), "退款分":item.number("returned")]
                    }
                    report = AdminExport(rows: lines)
                    export = true
                }.disabled(totals.isEmpty)
                NavigationLink(L10n.text("支付流水"), value: "/finance/payments")
            }
            ForEach(totals.indices,id:\.self) { i in
                let row = totals[i]
                VStack(alignment:.leading,spacing:5) {
                    Text(place(row) + " · " + row.firstText("sku")).font(.headline)
                    Text("\(GardenDirectory.payments[row.firstText("mode")] ?? "—") · 付款 / 下单 \(row.number("paid")) / \(row.number("quantity"))")
                    Text("收款 \(cash(row.number("revenue"))) · 退款 \(cash(row.number("returned")))")
                }.font(.callout)
            }
        } else {
            let items = data.gardenRows("items")
            Text("当前渠道为\(GardenDirectory.payments[data.firstText("mode")] ?? "未开放")。仅展示订单与权益字段。")
                .font(.footnote).foregroundStyle(.secondary)
            ForEach(items.indices,id:\.self) { i in orderRow(items[i]) }
            if items.isEmpty && failure.isEmpty { Text(L10n.text("暂无匹配记录")).foregroundStyle(.secondary) }
            if index > 1 || data.flag("more") { paginate() }
        }
    }

    func place(_ record: AdminRecord) -> String {
        if let hall = home.gardenRows("halls").first(where: { $0.selfSite == record.selfSite && $0.number("slot") == record.number("hall") }) {
            return hall.firstText("venueTitle") + " · " + hall.firstText("title")
        }
        return home.roomName(record.selfSite) + " · 殿位 \(record.number("hall") + 1)"
    }

    func orderRow(_ item: AdminRecord) -> some View {
        let source = item.firstText("mode")
        let paid = item.firstText("state") == "paid"
        let title = item.firstText("title")
        let mode = GardenDirectory.payments[source] ?? source
        let amount = cash(item.number("cents"))
        let no = item.firstText("no")
        func change(_ operation: String, _ name: String) {
            perform(name, "opsOrder", ["change":operation,"no":no,"cents":item.number("cents"),"site":item.selfSite],
                    note:true, message:"\(mode) · \(no) · \(title) · \(amount)")
        }
        return VStack(alignment:.leading,spacing:7) {
            LabeledContent(title, value:amount).font(.headline)
            Text(place(item) + " · " + item.firstText("created"))
            Text(no).textSelection(.enabled).monospacedDigit()
            Text(mode + " · " + (GardenDirectory.orderStates[item.firstText("state")] ?? item.firstText("state")))
            if !item.firstText("expires").isEmpty {
                Text("到期 " + item.firstText("expires") + " · " + (["public":"公开","link":"持链接可见"][item.firstText("visibility")] ?? "仅本人"))
            }
            if !item.firstText("refund").isEmpty {
                Text("退款记录 " + item.firstText("refund"))
            } else if paid && !source.isEmpty && source == data.firstText("mode") {
                HStack {
                    if !item.firstText("expires").isEmpty { Button(L10n.text("补偿延期")) { change("extend","补偿延期") } }
                    if item.firstText("visibility") != "private" { Button(L10n.text("停止展示")) { change("hide","停止展示") } }
                    Button(L10n.text("申请退款"),role:.destructive) { change("refund","申请全额退款") }
                }.buttonStyle(.bordered)
            }
        }.font(.callout).padding(.vertical,6)
    }

    @ViewBuilder var voices: some View {
        Section {
            NavigationLink(L10n.text("模型与接入"),value:"/ai/connections/models")
            Text(home.flag("modelsReady") ? "语音引擎就绪，模型服务以试答为准。" : "语音引擎未就绪。").font(.footnote)
            if page != "统一风格" {
                Picker(L10n.text("殿堂"), selection:$hall) {
                    ForEach(setup.indices,id:\.self) { i in
                        let row = setup[i]
                        let mode = row.firstText("mode") == "closed" ? "关闭" : (row.flag("custom") ? "独立配置" : "继承全局")
                        Text(row.firstText("place") + " · " + row.firstText("name") + " · " + mode).tag(row.number("hall"))
                    }
                }.onChange(of:hall) { answer = ""; reload() }
            }
        }
        if failure.isEmpty && !data.isEmpty {
            if page == "试答与效果" {
                let counts = metrics.gardenRows("counts").filter { $0.selfSite == site }
                let n = counts.filter { $0.firstText("kind") == "replies" }.reduce(0) { $0 + $1.number("n") }
                let errors = counts.filter { $0.firstText("kind") == "errors" }.reduce(0) { $0 + $1.number("n") }
                let time = counts.filter { $0.firstText("kind") == "replyMs" }.reduce(0) { $0 + $1.number("n") }
                Section(L10n.text("试答与效果")) {
                    Text("成功 \(n) · 失败 \(errors) · 平均耗时 " + (n == 0 ? "—" : "\(time / n) ms"))
                    TextField(L10n.text("模拟提问，请勿包含个人资料"),text:$question,axis:.vertical).lineLimit(3...6)
                    Text(L10n.text("调用平台调试模型，可能消耗额度，记录留在平台调试历史。仅测试文字效果。"))
                        .font(.footnote).foregroundStyle(.secondary)
                    Button(L10n.text("开始试答")) { trial() }
                        .disabled(question.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || question.count > 180)
                    if !answer.isEmpty { Text(answer).textSelection(.enabled) }
                }
            } else {
                let global = page == "统一风格"
                let voices = ["温和女声","清亮女声","柔和女声","沉静女声","沉稳男声","清朗男声","温和男声","浑厚男声"]
                Section(L10n.text("语气与回应风格")) {
                    Toggle(L10n.text("允许回应"),isOn:$enabled)
                    Picker(L10n.text("音色"),selection:$voice) {
                        Text(global ? "随角色" : "继承全局").tag("")
                        ForEach(voices.indices,id:\.self) { i in Text(voices[i]).tag(String(i+45)) }
                    }
                    TextField(global ? "使用系统默认风格" : "留空继承全局",text:$prompt,axis:.vertical).lineLimit(4...10)
                    if !global && !data.firstText("prompt").isEmpty { Text(data.firstText("prompt")).font(.footnote).foregroundStyle(.secondary) }
                    Button(L10n.text("保存设置")) { saveVoice(reset:false) }.disabled(prompt.count > 500)
                    if !global { Button(L10n.text("恢复继承")) { saveVoice(reset:true) } }
                }
            }
        }
    }

    func saveVoice(reset: Bool) {
        let global = page == "统一风格"
        perform(reset ? "恢复继承" : "保存回应设置","setVoice",
                ["site":site,"hall":hall,"voice":voice,"prompt":prompt,"enabled":enabled,"global":global,"reset":reset],
                message:global ? "更新全局回应风格，已有独立配置仍然保留。" : "设置对新对话生效。")
    }

    func trial() {
        guard !busy else { return }
        busy = true
        answer = ""
        Task {
            do {
                let result = try await session.garden("opsTrial", ["site":site,"hall":hall,"question":question])
                answer = result.firstText("text")
                busy = false
                await read()
            } catch {
                busy = false
                failure = error.localizedDescription
            }
        }
    }
}

private struct CatalogSelection: Identifiable {
    let id = UUID()
    let index: Int?
    let maintenance: Bool
}

private struct GardenCatalog: View {
    let session: AdminSession
    let page: String
    let key: String
    let changed: () async -> Void
    @State private var directory = AdminRecord()
    @State private var search = ""
    @State private var scope = ""
    @State private var selection: CatalogSelection?
    @State private var operation: Operation?
    @State private var importing = false
    @State private var busy = false
    @State private var failure = ""
    @State private var notice = ""

    private var config: AdminRecord { directory["config"] as? AdminRecord ?? [:] }
    private var rows: [AdminRecord] { (directory[key] as? [AdminRecord]) ?? config.gardenRows(key) }

    var body: some View {
        List {
            if !failure.isEmpty {
                Text(failure).foregroundStyle(.red)
                Button(L10n.text("重试")) { Task { await load() } }
            }
            if !notice.isEmpty { Text(notice).foregroundStyle(Color("Jade")) }
            if !config.isEmpty {
                Section {
                    HStack {
                        TextField("搜索" + page, text:$search).textFieldStyle(.roundedBorder)
                        if !["models","versions","rooms","rewards"].contains(key) {
                            Button(L10n.text("新增"),systemImage:"plus") { selection = .init(index:nil,maintenance:false) }.managementTab(selected:true)
                        }
                    }
                    if ["figures","halls"].contains(key) {
                        Picker(L10n.text("场地"),selection:$scope) {
                            Text(L10n.text("全部寺院")).tag("")
                            ForEach(config.gardenRows("venues"),id:\.identifier) { item in Text(item.recordTitle).tag(item.identifier) }
                        }
                    }
                    if key == "models" {
                        Button(L10n.text("上传 STL"), systemImage:"square.and.arrow.up") { importing = true }
                        Text(L10n.text("单个二进制 STL 不超过 1.5 MB，Y 轴朝上。上传后请绑定造像并发布。")).font(.footnote)
                    }
                    if page == "分区与维护" {
                        Button(L10n.text("全站维护")) { selection = .init(index:nil,maintenance:true) }
                        Text(L10n.text("要暂停某处场地，请到寺院与场地调整。原有订单及祈愿仍按分区归档。")).font(.footnote)
                    }
                    if key == "halls" { Text(L10n.text("新殿堂发布前须绑定造像。排序最前的启用造像为主尊。")).font(.footnote) }
                    if key == "rewards" { Text(L10n.text("已获得的装备与连续日数不受设置变更影响。")).font(.footnote) }
                    if directory.flag("dirty") {
                        Text(L10n.text("有未发布草稿")).font(.callout)
                        HStack {
                            Button(L10n.text("放弃草稿"),role:.destructive) { versionChange("discard") }
                            Spacer()
                            Button(L10n.text("发布变更")) { versionChange("publishVersion") }
                        }.buttonStyle(.bordered)
                    }
                }
                let list = rows
                let visible = list.indices.filter { matches(list[$0]) }
                ForEach(visible,id:\.self) { i in
                    let row = list[i]
                    HStack {
                        VStack(alignment:.leading,spacing:5) {
                            Text(key == "versions" ? "v\(row.number("id")) · \(row.firstText("note"))" : row.firstText("title"))
                                .font(.headline)
                            Text(caption(row)).font(.callout).foregroundStyle(.secondary)
                            if row["enabled"] != nil && !row.flag("enabled") { Text(L10n.text("停用")).foregroundStyle(.orange) }
                        }
                        Spacer()
                        if key == "versions" {
                            let current = row.number("id") == directory.number("version")
                            Button(current ? "当前版本" : "恢复为草稿") { versionChange("restoreVersion", id:row.number("id")) }
                                .disabled(current)
                        } else {
                            Button(key == "models" ? "预览" : "编辑") { selection = .init(index:i,maintenance:false) }
                        }
                    }.buttonStyle(.bordered).padding(.vertical,6)
                }
                if visible.isEmpty { Text(L10n.text("没有匹配的内容")).foregroundStyle(.secondary) }
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .disabled(busy)
        .overlay { if busy { ProgressView() } }
        .refreshable { await load() }
        .task { await load() }
        .sheet(item:$operation) { op in
            OperationsEditor(session:session,action:op) { _ in
                notice = op.fixed.firstText("action") == "publishVersion" ? "已发布，新访问使用此版本" : "草稿已更新"
                Task { await load(); await changed() }
            }
        }
        .sheet(item:$selection) { edit in
            GardenCatalogEditor(session:session,page:page,key:key,directory:directory,edit:edit,scope:scope) {
                selection = nil
                notice = "草稿已保存"
                Task { await load() }
            }
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[UTType(filenameExtension:"stl") ?? .data]) { result in
            Task { await upload(result) }
        }
    }

    private func lookup(_ name: String, _ id: String) -> AdminRecord {
        config.gardenRows(name).first { $0.identifier == id } ?? [:]
    }

    private func caption(_ row: AdminRecord) -> String {
        switch key {
        case "regions": return row.firstText("country") + " · " + row.firstText("zone")
        case "venues": return lookup("regions",row.firstText("region")).recordTitle + " · " + row.firstText("city") + " · " + row.firstText("tradition")
        case "halls": return lookup("venues",row.firstText("venue")).recordTitle + " · 殿位 \(row.number("slot") + 1)"
        case "figures":
            let hall = lookup("halls",row.firstText("hall"))
            let model = directory.gardenRows("models").first { $0.identifier == row.firstText("model") }
            return lookup("venues",hall.firstText("venue")).recordTitle + " · " + hall.recordTitle + " · " + (model?.recordTitle ?? "未绑定")
        case "products":
            let names = (row["venues"] as? [String] ?? []).map { lookup("venues",$0).recordTitle }.joined(separator:"、")
            let term = row.number("days") > 0 ? "\(row.number("days")) 天" : "单次或长期"
            return [GardenDirectory.categories[row.firstText("category")] ?? "",cash(row.number("amountCents")),term,names.isEmpty ? "全部寺院" : names].joined(separator:" · ")
        case "rooms": return page == "聆听时段" ? "整点 \(row.number("minutes")) 分钟 · 节庆 \(row.number("festival")) 分钟" : lookup("regions",row.firstText("region")).recordTitle + " · 每房 \(row.number("capacity")) 人"
        case "banners": return gardenDate(row.number("start")) + " 至 " + gardenDate(row.number("end"))
        case "rewards": return "连续 \(row.number("days")) 天"
        case "translations":
            let target = row.firstText("target")
            return (GardenCatalogEditor.languages[row.firstText("lang")] ?? "") + " · " +
                (["regions","venues","halls","figures","banners"].map { lookup($0,target).recordTitle }.first { !$0.isEmpty } ?? target)
        case "models": return row["asset"] == nil ? "上传模型 · \((row.number("bytes") + 1023) / 1024) KB" : "内置造像 · " + row.identifier
        case "versions": return gardenDate(row.number("at")) + " · " + row.firstText("actor")
        default: return ""
        }
    }

    private func matches(_ row: AdminRecord) -> Bool {
        let venue = key == "figures" ? lookup("halls",row.firstText("hall")).firstText("venue") : row.firstText("venue")
        if !scope.isEmpty && venue != scope { return false }
        return search.isEmpty || [row.firstText("title"),row.firstText("note"),row.firstText("sku"),caption(row)]
            .contains { $0.localizedCaseInsensitiveContains(search) }
    }

    private func versionChange(_ action: String, id: Int? = nil) {
        var fields: AdminRecord = ["action":action,"stamp":directory.firstText("stamp")]
        fields["id"] = id
        let prompt = ["discard":"放弃全部未发布的目录修改", "publishVersion":"发布整份目录、价格及运营配置",
                      "restoreVersion":"恢复为草稿会覆盖当前草稿，发布后生效"]
        operation = Operation(action == "publishVersion" ? "发布变更" : action == "discard" ? "放弃草稿" : "恢复为草稿",
                              "POST", "/yunxiu/api", action == "publishVersion" ? [.init("note",.memo,"发布说明（1 至 150 字）")] : [],
                              fixed:fields, destructive:true, message:prompt[action] ?? "")
    }

    private func load() async {
        busy = true
        defer { busy = false }
        do {
            failure = ""
            directory = try await session.garden("directory")
            if config.isEmpty { throw AdminIssue("目录数据不完整") }
        } catch { failure = error.localizedDescription }
    }

    private func upload(_ result: Result<URL,Error>) async {
        busy = true
        defer { busy = false }
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard url.pathExtension.lowercased() == "stl", let size = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,
                  size <= 1_500_000 else { throw AdminIssue("仅支持 1.5 MB 以内的二进制 STL") }
            let bytes = try Data(contentsOf:url)
            _ = try GardenMesh.stl(bytes)
            _ = try await session.garden("uploadModel", ["file":bytes.base64EncodedString(),"title":String(url.lastPathComponent.prefix(60))])
            notice = "已加入资源库，请在造像中绑定"
            await load()
        } catch {
            if (error as? CocoaError)?.code != .userCancelled { failure = error.localizedDescription }
        }
    }
}

private struct GardenCatalogEditor: View {
    let session: AdminSession
    let page: String
    let key: String
    let directory: AdminRecord
    let edit: CatalogSelection
    let scope: String
    let done: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = AdminRecord()
    @State private var dirty = false
    @State private var confirm = false
    @State private var busy = false
    @State private var error = ""
    private var config: AdminRecord { directory["config"] as? AdminRecord ?? [:] }
    private var models: [AdminRecord] { directory.gardenRows("models") }
    private var currentModel: AdminRecord? {
        if key == "models" { return draft }
        if key == "figures" { return models.first { $0.identifier == draft.firstText("model") } }
        return nil
    }
    static let languages = ["zh-TW":"繁体中文","en":"英语","ja":"日语","ko":"韩语","vi":"越南语",
                            "th":"泰语","hi":"印地语","id":"印尼语","ms":"马来语","tl":"菲律宾语"]
    private let terms = ["offering","lamp","incense","lantern","memory"]
    private let prototypes = ["释迦牟尼佛","观世音菩萨","药师佛","知行师父","地藏菩萨","文财神","药师佛","阿弥陀佛",
                              "说法佛","明觉长老","弥勒佛","文殊菩萨","半跏思惟菩萨","行走佛","涅槃佛","千手观音","毗卢遮那佛"]

    var body: some View {
        NavigationStack {
            Form {
                if !draft.isEmpty {
                    if let model = currentModel {
                        GardenMesh(session:session, model:model, pose:draft)
                            .frame(minHeight:300).id(model.identifier)
                    }
                    if edit.maintenance {
                        Toggle(L10n.text("暂停十方游览和新下单"), isOn: toggle("maintenance"))
                        memo("message","维护提示")
                    } else if key != "models" {
                        TextField(L10n.text("名称"),text:text("title"))
                        if draft["enabled"] != nil { Toggle(L10n.text("启用"),isOn:toggle("enabled")) }
                        if draft["sort"] != nil && !["rewards","translations","products"].contains(key) {
                            TextField(L10n.text("排序"),value:integer("sort"),format:.number.grouping(.never))
                        }
                        editor
                    }
                    if !error.isEmpty { Text(error).foregroundStyle(.red) }
                }
            }
            .disabled(busy)
            .formStyle(.grouped)
            .navigationTitle(edit.maintenance ? "全站维护" : key == "models" ? "模型预览" : (edit.index == nil ? "新增" : "编辑") + page)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button(key == "models" ? "关闭" : "取消") { if dirty { confirm = true } else { dismiss() } }.disabled(busy)
                }
                if key != "models" {
                    ToolbarItem(placement:.confirmationAction) {
                        Button(L10n.text("保存草稿")) { Task { await save() } }.disabled(busy)
                    }
                }
            }
            .onAppear { if draft.isEmpty { draft = initial() } }
            .confirmationDialog(L10n.text("还没有保存这次编辑，离开将放弃修改。"),isPresented:$confirm,titleVisibility:.visible) {
                Button(L10n.text("放弃修改"),role:.destructive) { dismiss() }
            }
        }.managementSheet().interactiveDismissDisabled(dirty || busy)
    }

    @ViewBuilder private var editor: some View {
        switch key {
        case "regions":
            TextField(L10n.text("国家或地区"),text:text("country"))
            TextField(L10n.text("时区"),text:text("zone"))
            numberedPicker("style","建筑风格",["中式","日式","韩式","泰式","越式","印度式","爪哇式"])
        case "venues":
            options("region","所属地区",config.gardenRows("regions"))
                .disabled(edit.index != nil && config.gardenRows("halls").contains { $0.firstText("venue") == draft.identifier })
            TextField(L10n.text("城市"),text:text("city"))
            TextField(L10n.text("信仰与宗派"),text:text("tradition"))
            memo("intro","介绍")
            memo("notice","公告")
        case "halls":
            options("venue","场地",config.gardenRows("venues")).disabled(edit.index != nil)
        case "figures":
            options("hall","殿堂",config.gardenRows("halls"))
            numberedPicker("role","角色原型",prototypes)
            options("model","造像模型",models)
            memo("note","文化介绍")
            TextField(L10n.text("回应主题"),text:text("focus"))
            Section(L10n.text("造像位置")) {
                ForEach([("x","左右"),("y","高度"),("z","前后"),("yaw","旋转"),("scale","缩放")],id:\.0) { field, title in
                    let value = Binding<Double>(get:{ (draft[field] as? NSNumber)?.doubleValue ?? 0 }, set:{ draft[field] = $0; dirty = true })
                    let bounds: ClosedRange<Double> = field == "yaw" ? -180...180 : field == "scale" ? 0.3...1.6 : field == "y" ? -0.5...1 : -1...1
                    VStack(alignment:.leading) {
                        LabeledContent(title, value:value.wrappedValue.formatted(.number.precision(.fractionLength(2))))
                        Slider(value:value, in:bounds).accessibilityLabel(title)
                    }
                }
            }
        case "products":
            TextField(L10n.text("商品编号"),text:text("sku")).disabled(edit.index != nil)
            Picker(L10n.text("类型"),selection:text("category")) {
                ForEach(GardenDirectory.categories.keys.sorted(),id:\.self) { value in
                    Text(GardenDirectory.categories[value] ?? value).tag(value).disabled(["beads","wood","outfit"].contains(value))
                }
            }.disabled(edit.index != nil)
            TextField(L10n.text("价格（分）"),value:integer("amountCents"),format:.number.grouping(.never))
            if terms.contains(draft.firstText("category")) {
                TextField(L10n.text("有效天数"),value:integer("days"),format:.number.grouping(.never))
            }
            Section(L10n.text("适用场地 · 不选即全部")) {
                ForEach(config.gardenRows("venues"),id:\.identifier) { venue in
                    Toggle(venue.recordTitle,isOn:Binding(get:{ (draft["venues"] as? [String] ?? []).contains(venue.identifier) },set:{ include in
                        var codes = draft["venues"] as? [String] ?? []
                        if include { codes.append(venue.identifier) } else { codes.removeAll { $0 == venue.identifier } }
                        draft["venues"] = codes
                        dirty = true
                    }))
                }
            }
        case "rooms":
            if page == "分区与维护" {
                Stepper("每房人数 \(draft.number("capacity"))",value:integer("capacity"),in:1...20)
            } else {
                Picker(L10n.text("聆听内容"),selection:text("chant")) {
                    Text(L10n.text("心经节选")).tag("sutra")
                    Text(L10n.text("平安祈愿文")).tag("blessing")
                }
                Stepper("整点 \(draft.number("minutes")) 分钟",value:integer("minutes"),in:1...60)
                Stepper("节庆 \(draft.number("festival")) 分钟",value:integer("festival"),in:1...60)
            }
        case "banners":
            options("venue","场地",config.gardenRows("venues"),all:true)
            memo("text","推荐内容")
            DatePicker(L10n.text("起始时间"),selection:date("start"))
            DatePicker(L10n.text("结束时间"),selection:date("end"))
        case "translations":
            let targets = ["regions","venues","halls","figures","banners"].flatMap { config.gardenRows($0) }
            options("target","内容",targets)
            Picker(L10n.text("语言"),selection:text("lang")) {
                ForEach(Self.languages.keys.sorted(),id:\.self) { Text(Self.languages[$0] ?? $0).tag($0) }
            }
            ForEach([("city","城市"),("tradition","宗派"),("intro","寺院介绍"),("notice","寺院公告"),
                     ("note","文化介绍"),("focus","主题"),("text","推荐内容")], id:\.0) { field, title in
                memo(field,title)
            }
        default: EmptyView()
        }
    }

    private func initial() -> AdminRecord {
        if edit.maintenance { return ["maintenance":config.flag("maintenance"),"message":config.firstText("message")] }
        if let index = edit.index { return (key == "models" ? models : config.gardenRows(key))[index] }
        let region = config.gardenRows("regions").first?.identifier ?? ""
        let venue = scope.isEmpty ? config.gardenRows("venues").first?.identifier ?? "" : scope
        var values: AdminRecord = ["id":UUID().uuidString.replacingOccurrences(of:"-",with:""),"title":"","enabled":true,
                                   "sort":config.gardenRows(key).count * 10]
        let now = Int(Date().timeIntervalSince1970 * 1000)
        var defaults: AdminRecord = [:]
        switch key {
        case "regions": defaults = ["country":"","zone":"Asia/Shanghai","style":0]
        case "venues": defaults = ["region":region,"city":"","tradition":"","intro":"","notice":""]
        case "halls": defaults = ["venue":venue]
        case "figures":
            let hall = config.gardenRows("halls").first { scope.isEmpty || $0.firstText("venue") == scope }
            defaults = ["hall":hall?.identifier ?? "","role":0,"model":"lingyin","note":"","focus":"","x":0,"y":0,"z":0,"yaw":0,"scale":1]
        case "products": defaults = ["sku":"","amountCents":100,"days":7,"category":"offering","venues":[String]()]
        case "banners": defaults = ["venue":"","text":"","start":now,"end":now+604800000]
        case "translations": defaults = ["lang":"en","target":region]
        default: break
        }
        values.merge(defaults) { _, new in new }
        return values
    }

    private func text(_ key: String) -> Binding<String> {
        Binding(get:{ draft.firstText(key) },set:{ draft[key] = $0; dirty = true })
    }
    private func integer(_ key: String) -> Binding<Int> {
        Binding(get:{ draft.number(key) },set:{ draft[key] = $0; dirty = true })
    }
    private func toggle(_ key: String) -> Binding<Bool> {
        Binding(get:{ draft.flag(key) },set:{ draft[key] = $0; dirty = true })
    }
    private func date(_ key: String) -> Binding<Date> {
        Binding(get:{ Date(timeIntervalSince1970:Double(draft.number(key))/1000) },set:{ draft[key] = Int($0.timeIntervalSince1970*1000); dirty = true })
    }
    private func memo(_ key: String,_ title: String) -> some View {
        TextField(title,text:text(key),axis:.vertical).lineLimit(2...5)
    }
    private func numberedPicker(_ key: String,_ title: String,_ items: [String]) -> some View {
        Picker(title,selection:integer(key)) {
            ForEach(items.indices,id:\.self) { i in Text(items[i]).tag(i) }
        }
    }
    private func options(_ key: String,_ title: String,_ entries: [AdminRecord],all: Bool = false) -> some View {
        Picker(title,selection:text(key)) {
            if all { Text(L10n.text("全部地区")).tag("") }
            ForEach(entries,id:\.identifier) { item in Text(item.recordTitle + " · " + item.identifier.prefix(8)).tag(item.identifier) }
        }
    }

    private func save() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let result = try Self.updated(config:config, key:key, draft:draft, index:edit.index, maintenance:edit.maintenance)
            _ = try await session.garden("saveDraft", ["stamp":directory.firstText("stamp"),"config":result])
            done()
        } catch { self.error = error.localizedDescription }
    }

    // New halls share a venue's overflow rooms, without reassigning any of
    // the original paid slots in sites 21–28.
    static func updated(config: AdminRecord, key: String, draft: AdminRecord, index: Int?, maintenance: Bool) throws -> AdminRecord {
        var config = config
        if maintenance { config.merge(draft) { _, new in new }; return config }
        var draft = draft
        var entries = config.gardenRows(key)
        guard !draft.firstText("title").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { throw AdminIssue("请填写名称") }
        if key == "figures" && draft.firstText("hall").isEmpty { throw AdminIssue("请先选择已创建的殿堂") }
        if key == "halls" && index == nil {
            let name = draft.firstText("venue")
            guard let venue = config.gardenRows("venues").first(where:{ $0.identifier == name }) else { throw AdminIssue("请选择场地") }
            let prior = entries.filter { $0.firstText("venue") == name && $0.selfSite >= 29 }
            var site = prior.last?.selfSite ?? 0
            if site == 0 || entries.filter({ $0.selfSite == site }).count == 6 {
                var rooms = config.gardenRows("rooms")
                site = 21 + rooms.count
                rooms.append(["site":site,"region":venue.firstText("region"),"title":venue.recordTitle + " · \(1 + prior.count / 6)",
                              "capacity":20,"enabled":true,"minutes":5,"festival":20,"chant":"sutra"])
                config["rooms"] = rooms
            }
            draft["site"] = site
            draft["slot"] = entries.filter { $0.selfSite == site }.count
        }
        if key == "products" && !["offering","lamp","lantern","memory","incense"].contains(draft.firstText("category")) {
            draft["days"] = 0
        }
        if let index { entries[index] = draft } else { entries.append(draft) }
        config[key] = entries
        return config
    }
}

private struct GardenMesh: View {
    let session: AdminSession
    let model: AdminRecord
    let pose: AdminRecord
    @State private var scene: SCNScene?
    @State private var camera = SCNNode()
    @State private var object = SCNNode()
    @State private var error = ""
    @State private var viewID = UUID()
    private var parameters: [Float] {
        ["x","y","z","yaw","scale"].map { (pose[$0] as? NSNumber)?.floatValue ?? ($0 == "scale" ? 1 : 0) }
    }

    var body: some View {
        VStack {
            if let scene {
                SceneView(scene:scene, pointOfView:camera, options:[.allowsCameraControl,.autoenablesDefaultLighting],
                          antialiasingMode:.multisampling4X)
                    .id(viewID).frame(minHeight:270)
                    .accessibilityLabel(model.recordTitle).clipShape(RoundedRectangle(cornerRadius:12))
                Button(L10n.text("恢复视角")) { reset(); viewID = UUID() }.buttonStyle(.bordered)
            } else if !error.isEmpty {
                Text(error).foregroundStyle(.red)
                Button(L10n.text("重试")) { Task { await load() } }
            } else { ProgressView() }
        }
        .task(id:model.identifier) { await load() }
        .onChange(of:parameters) { place() }
    }

    private func reset() {
        camera.simdPosition = [0,0.12,2.6]
        camera.look(at:SCNVector3Zero)
    }

    private func place() {
        let p = parameters
        object.simdPosition = [p[0],p[1],p[2]]
        object.simdEulerAngles = [0,p[3] * .pi / 180,0]
        object.simdScale = SIMD3<Float>(repeating:p[4])
    }

    private func load() async {
        error = ""
        do {
            let geometry: SCNGeometry
            if model["asset"] != nil {
                guard let local = ShifangSculpture.mesh(model.identifier) else { throw AdminIssue("内置造像数据未找到，请检查资源") }
                geometry = local
            } else {
                let response = try await session.garden("model",["id":model.identifier])
                guard let data = Data(base64Encoded:response.firstText("file")) else { throw AdminIssue("模型预览加载失败") }
                geometry = try Self.stl(data)
            }
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.isDoubleSided = true
            material.metalness.contents = 0.36
            material.roughness.contents = 0.53
            #if os(iOS)
            material.diffuse.contents = UIColor(red:0.78,green:0.60,blue:0.32,alpha:1)
            #else
            material.diffuse.contents = NSColor(red:0.78,green:0.60,blue:0.32,alpha:1)
            #endif
            geometry.materials = [material]
            let view = SCNScene()
            object.geometry = geometry
            camera.camera = SCNCamera()
            camera.camera?.fieldOfView = 36
            camera.camera?.zNear = 0.01
            view.rootNode.addChildNode(object)
            view.rootNode.addChildNode(camera)
            place()
            reset()
            scene = view
        } catch { self.error = error.localizedDescription }
    }

    static func stl(_ bytes: Data) throws -> SCNGeometry {
        let issue = AdminIssue("请检查二进制 STL 文件")
        guard bytes.count >= 134 && bytes.count <= 1_500_000 else { throw issue }
        let faces = bytes.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset:80, as:UInt32.self))) }
        guard 84 + faces * 50 == bytes.count else { throw issue }
        var vertices = [SIMD3<Float>]()
        vertices.reserveCapacity(faces * 3)
        var low = SIMD3<Float>(repeating: .infinity)
        var high = SIMD3<Float>(repeating: -.infinity)
        try bytes.withUnsafeBytes { raw in
            for face in 0..<faces {
                for corner in 0...2 {
                    let base = 96 + face * 50 + corner * 12
                    var point = SIMD3<Float>.zero
                    for i in 0..<3 {
                        let word = raw.loadUnaligned(fromByteOffset:base + i*4, as:UInt32.self)
                        let value = Float(bitPattern:UInt32(littleEndian:word))
                        guard value.isFinite && abs(value) < 1e7 else { throw issue }
                        point[i] = value
                    }
                    low = simd_min(low,point)
                    high = simd_max(high,point)
                    vertices.append(point)
                }
            }
        }
        let height = high.y - low.y
        guard height > 1e-6 else { throw issue }
        let center = (high + low) / 2
        var normals = [SCNVector3]()
        for i in stride(from:0,to:vertices.count,by:3) {
            let n = simd_cross(vertices[i+1] - vertices[i],vertices[i+2] - vertices[i])
            let normal = simd_length_squared(n) > 0 ? simd_normalize(n) : SIMD3<Float>(0,1,0)
            normals.append(contentsOf:Array(repeating: SCNVector3(normal), count:3))
        }
        let points = vertices.map { SCNVector3(($0 - center) / height) }
        let element = SCNGeometryElement(indices: (0..<points.count).map { UInt32($0) }, primitiveType:.triangles)
        return SCNGeometry(sources:[SCNGeometrySource(vertices:points),SCNGeometrySource(normals:normals)],elements:[element])
    }
}
