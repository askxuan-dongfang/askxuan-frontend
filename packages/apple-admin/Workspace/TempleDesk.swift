import SwiftUI

struct TempleDesk: View {
    @ObservedObject var session: AdminSession
    let path: String
    @EnvironmentObject private var navigation: AdminNavigation

    static func handles(_ path: String) -> Bool {
        TempleList(rawValue: path) != nil || path.hasPrefix("/bookings/") || path.hasPrefix("/blessing-tasks/") ||
        path.hasPrefix("/masters/edit/") || ["/masters/edit","/masters/accounts","/dashboard","/settings","/team",
            "/temple-info","/temple-gallery","/report","/wallet","/onboarding","/"].contains(path)
    }

    var body: some View {
        if let list = TempleList(rawValue: path) {
            TempleQueue(session: session, kind: list, initial:navigation.parameters(for:path))
        } else {
            switch path {
            case "/dashboard", "/": TempleToday(session: session)
            case "/onboarding": TempleApplicationView(session: session)
            case "/settings", "/team": TempleSettings(session: session)
            case "/masters/accounts": TempleAccounts(session: session)
            case "/temple-info": TempleProfile(session: session)
            case "/temple-gallery": TempleGallery(session: session)
            case "/wallet": TempleWallet(session: session, initial:navigation.parameters(for:path))
            case "/report": TempleReports(session: session, initial:navigation.parameters(for:path))
            default:
                if path.hasPrefix("/masters/edit") {
                    TempleMasterEditor(session: session, id: String(path.dropFirst("/masters/edit/".count))) {
                        navigation.show("/masters")
                    }
                } else {
                    let id = String(path.split(separator: "/").last ?? "")
                    if path.hasPrefix("/blessing-tasks/") {
                        TempleBlessing(session: session, id: id)
                    } else {
                        TempleBooking(session: session, id: id)
                    }
                }
            }
        }
    }
}

struct TempleFeedback: View {
    var loading = false
    var notice = ""
    var error = ""
    var retry: (() -> Void)?

    var body: some View {
        if loading { ProgressView().controlSize(.small) }
        if !notice.isEmpty { Label(L10n.lookup(notice), systemImage: "checkmark.circle").foregroundStyle(Color("Jade")) }
        if !error.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label(L10n.lookup(error), systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                if let retry { Button(L10n.text("重新加载"), action: retry).buttonStyle(.bordered) }
            }
        }
    }
}

struct TemplePager: View {
    @Binding var page: Int
    let total: Int
    let size: Int
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        if total > size || page > 1 {
            HStack {
                Button { page -= 1 } label: { Label(L10n.text("上一页"), systemImage: "chevron.left") }
                    .disabled(page <= 1)
                Spacer()
                Text(L10n.text("第 \(page) 页 · 共 \(total) 条"))
                    .monospacedDigit().contentTransition(reduced ? .identity : .numericText())
                    .animation(reduced ? nil : .easeOut(duration: 0.18), value: page)
                Spacer()
                Button { page += 1 } label: { Label(L10n.text("下一页"), systemImage: "chevron.right") }
                    .disabled(page * size >= total)
            }.labelStyle(.iconOnly).buttonStyle(.borderless).frame(minHeight: 44)
        }
    }
}

private struct TempleSettings: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var confirm = false

    var body: some View {
        Form {
            Section(L10n.text("当前账号")) {
                LabeledContent(L10n.text("姓名"), value: session.name)
                LabeledContent(L10n.text("登录账号"), value: session.accountName)
                Button(L10n.text("我的账号")) { navigation.account = true }
            }
            Section {
                LabeledContent(L10n.text("寺院名称"), value: session.organization)
                LabeledContent(L10n.text("寺院编码"), value: session.templeID).textSelection(.enabled)
            } header: { Text(L10n.text("当前机构")) } footer: {
                Text(L10n.text("如需变更机构归属，请联系平台管理员。"))
            }
            Button(L10n.text("退出登录"), role: .destructive) { confirm = true }
        }
        .formStyle(.grouped).scrollContentBackground(.hidden)
        .confirmationDialog(L10n.text("确定退出当前寺院账号？"), isPresented: $confirm, titleVisibility: .visible) {
            Button(L10n.text("退出登录"), role: .destructive) { Task { await session.logout() } }
        }
    }
}

private struct TempleToday: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var blocks: [String:AdminRecord] = [:]
    @State private var errors: [String:String] = [:]
    @State private var busy = false
    private let links = ["/fulfillment","/exceptions","/reviews","/bookings","/services","/masters","/schedules","/report"]
    private var shortcuts: [AdminMenuItem] {
        let accessible = session.groups.flatMap(\.items)
        return links.compactMap { path in accessible.first(where: { $0.path == path }) }
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image("Brand").resizable().scaledToFit().frame(width: 46, height: 46)
                    Text(session.organization).font(.custom("AskXuanSerif-Semibold", size: 22, relativeTo: .title2))
                    Spacer()
                    if busy { ProgressView().controlSize(.small) }
                }.padding(.vertical, 6)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 12)], spacing: 12) {
                    metric("待确认预约", blocks["pending"]?.firstText("total"), "/bookings", filter: "pending")
                    metric("待分配加持", blocks["blessings"]?.firstText("total"), "/blessing-tasks", filter: "dispatched")
                    metric("在册法师", blocks["masters"]?.firstText("total"), "/masters")
                    let stats = blocks["report"]?["revenueStats"] as? AdminRecord
                    metric("有效预约", stats?.firstText("bookingCount"), "/report")
                    metric("寺院服务费与随喜", AdminDisplay.value(stats?["templeCents"],"templeCents"), "/report")
                }.padding(.vertical, 8)
                if !errors.isEmpty {
                    TempleFeedback(error: errors.keys.sorted().map { L10n.lookup($0) + " · " + (errors[$0] ?? "") }.joined(separator: "\n")) {
                        navigation.revision += 1
                    }
                }
            }
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 10)], spacing: 10) {
                    ForEach(shortcuts) { item in
                        Button { navigation.show(item.path) } label: {
                            Label(item.title, systemImage: item.glyph).frame(maxWidth: .infinity, minHeight: 34)
                        }.managementTab(selected: false).foregroundStyle(Color("Jade"))
                    }
                }.padding(.vertical, 6)
            }
            group("pending", "待确认预约", "/bookings")
            group("blessings", "待分配加持", "/blessing-tasks")
            group("recent", "最近预约", "/bookings")
        }
        .scrollContentBackground(.hidden)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: blocks.count)
        .task(id: navigation.revision) { await load() }
        .refreshable { await load() }
    }

    @ViewBuilder private func metric(_ label: String, _ raw: String?, _ path: String, filter: String = "") -> some View {
        if session.canOpen(path) {
            NavigationLink {
                if let list = TempleList(rawValue: path) {
                    TempleQueue(session: session, kind: list, filter: filter).navigationTitle(L10n.lookup(label))
                } else {
                    TempleReports(session: session).navigationTitle(L10n.text("经营统计"))
                }
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.lookup(label)).font(.callout).foregroundStyle(.secondary)
                    Text((raw ?? "").isEmpty ? "—" : raw ?? "").font(.title3.weight(.semibold))
                        .foregroundStyle(Color("Jade")).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(reduced ? .identity : .numericText())
                }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    .background(Color("Jade").opacity(0.075), in: RoundedRectangle(cornerRadius: 14))
            }.buttonStyle(.plain)
        }
    }

    @ViewBuilder private func group(_ key: String, _ title: String, _ path: String) -> some View {
        if let rows = blocks[key]?["list"] as? [AdminRecord] {
            Section(L10n.lookup(title)) {
                if rows.isEmpty { Text(L10n.text("暂无记录")).foregroundStyle(.secondary) }
                ForEach(rows, id: \.identifier) { row in
                    NavigationLink(value: path + "/" + row.identifier) { TempleOrderRow(row: row) }
                }
            }
        }
    }

    private func load() async {
        busy = true
        defer { if !Task.isCancelled { busy = false } }
        errors = [:]
        let requests = [("pending", "待确认预约", "/bookings", TempleList.bookings.endpoint, "pending", "6"),
                        ("blessings", "待分配加持", "/blessing-tasks", TempleList.blessings.endpoint, "dispatched", "5"),
                        ("recent", "最近预约", "/bookings", TempleList.bookings.endpoint, "", "6"),
                        ("masters", "在册法师", "/masters", TempleList.masters.endpoint, "", "1"),
                        ("report", "经营报表", "/report", "/admin/bookings/report", "", "")]
        for (key, label, path, endpoint, state, size) in requests where session.canOpen(path) {
            var query = path == "/blessing-tasks" ? [:] : ["templeId": session.templeID]
            if !size.isEmpty { query["page"] = "1"; query["size"] = size }
            if !state.isEmpty { query["status"] = state }
            do {
                let value = try await session.object("GET", endpoint, query: query)
                try Task.checkCancellation()
                if key == "report" { _ = try TempleReportData(value, settlements: false) }
                else { _ = try TempleContract.list(value) }
                blocks[key] = value
            } catch {
                if Task.isCancelled { return }
                blocks[key] = nil
                errors[label] = error.localizedDescription
            }
        }
    }
}

struct TempleOrderRow: View {
    let row: AdminRecord
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            EntryRow(record: row)
            let details = [row.firstText("id"), row.firstText("timeSlot"), row.firstText("diyOrderNo")].filter { !$0.isEmpty }
            if !details.isEmpty {
                Text(details.joined(separator: " · ")).font(.callout).foregroundStyle(.secondary).monospacedDigit()
            }
            if let count = row["receiptCount"] as? Int {
                HStack {
                    Text(L10n.text("\(count) 份回执"))
                    if (row["needsRevision"] as? Int ?? 0) > 0 {
                        Label(L10n.text("需要补充回执"), systemImage: "exclamationmark.circle").foregroundStyle(.orange)
                    }
                }.font(.callout)
                if let latest = row["latest"] as? String, !latest.isEmpty { Text(latest).lineLimit(2) }
            }
        }.padding(.bottom, 5)
    }
}

private struct TempleQueue: View {
    @ObservedObject var session: AdminSession
    let kind: TempleList
    @State var filter: String = ""
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @State private var page = 1
    @State private var size = 20
    @State private var rating = 0
    @State private var search = ""
    @State private var term = ""
    @State private var source = ""
    @State private var sourceKind = "booking"
    @State private var data: AdminRecord = [:]
    @State private var busy = false
    @State private var error = ""
    @State private var refresh = 0
    @State private var showHistory = false
    @State private var editMaster: MasterTarget?
    @State private var change: Operation?
    private struct MasterTarget: Identifiable { let id: String }

    init(session:AdminSession,kind:TempleList,filter:String="",initial:[String:String]=[:]) {
        self.session=session;self.kind=kind
        let value=initial[kind == .journeys ? "filter":"status"] ?? filter
        _filter=State(initialValue:kind.filters.contains(value) ? value:"")
        _page=State(initialValue:Int(initial["page"] ?? "") ?? 1)
        if !kind.fixedSize { _size=State(initialValue:Int(initial["size"] ?? "") ?? 20) }
        if kind == .journeys, let q=initial["q"], q.unicodeScalars.count <= 60 {
            _term=State(initialValue:q)
            _search=State(initialValue:q)
        }
        if kind == .reviews { _rating = State(initialValue:Int(initial["rating"] ?? "") ?? 0) }
        if kind == .exceptions, let source=initial["sourceId"],
           let type=initial["sourceKind"], TempleContract.exceptionKey(type, source) != nil {
            _sourceKind = State(initialValue:type)
            _source = State(initialValue:source)
        }
    }

    private var query: [String:String] {
        kind.query(temple: session.templeID, page: page, size: size, filter: filter, rating: rating, search: term)
    }
    private var rows: [AdminRecord] { data["list"] as? [AdminRecord] ?? [] }
    private var total: Int { data["total"] as? Int ?? rows.count }
    private var historyKey: String? { TempleContract.exceptionKey(sourceKind, source) }
    private let titles = ["revision":"待补充","receipt":"待信众确认","archive":"回执档案","normal":"正常","hidden":"已隐藏",
                          "confirmed":"待执行","in_progress":"执行中"]
    private func label(_ status: String) -> String {
        L10n.lookup(titles[status] ?? AdminDisplay.values[status] ?? status)
    }

    var body: some View {
        VStack(spacing: 0) {
            controls.padding(.horizontal, 16).padding(.vertical, 8)
            List {
                TempleFeedback(loading: busy, error: error) { refresh += 1 }
                if kind == .exceptions { historyLookup }
                if !busy && error.isEmpty && rows.isEmpty {
                    ContentUnavailableView(L10n.text("暂无记录"), systemImage: "tray")
                }
                ForEach(rows, id: \.identifier) { row in
                    switch kind {
                    case .masters: masterRow(row)
                    case .reviews: TempleReview(session: session, row: row) { refresh += 1 }
                    case .exceptions: TempleExceptionRow(session: session, row: row) { refresh += 1 }
                    default:
                        let root = kind == .blessings ? "/blessing-tasks/" : "/bookings/"
                        NavigationLink(value: root + row.identifier) { TempleOrderRow(row: row) }
                    }
                }
            }.scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await load() }
            TemplePager(page: $page, total: total, size: size).padding(.horizontal, 16).disabled(busy)
        }
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: filter)
        .task(id: [String(navigation.revision),String(refresh),String(page),String(size),filter,String(rating),term]) {
            data = [:]
            await load()
            if kind == .journeys {
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(30)) } catch { return }
                    if phase == .active { await load(silent: true) }
                }
            }
        }
        .sheet(item: $editMaster) { target in
            NavigationStack {
                TempleMasterEditor(session: session, id: target.id) {
                    editMaster = nil
                    refresh += 1
                }
            }.managementSheet()
        }
        .sheet(item: $change) { operation in
            OperationsEditor(session: session, action: operation) { _ in refresh += 1 }
        }
    }

    @ViewBuilder private var controls: some View {
        if kind == .journeys {
            HStack {
                TextField(L10n.text("搜索服务或大师"), text: $search).textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("temple.journeys.search")
                    .onSubmit { applySearch() }
                Button(L10n.text("搜索")) { applySearch() }.managementTab(selected: true)
                    .disabled(search.unicodeScalars.count > 60)
                NavigationLink(value: "/bookings") {
                    Label(L10n.text("预约订单"), systemImage: "calendar").labelStyle(.iconOnly)
                }
            }
            if search.unicodeScalars.count > 60 { Text(L10n.text("搜索词最多 60 字")).foregroundStyle(.red) }
        }
        if kind == .masters {
            HStack {
                if session.canOpen("/masters/accounts"), session.roles.contains("temple_admin") {
                    NavigationLink(L10n.text("账号分配"), value: "/masters/accounts")
                }
                Spacer()
                if session.can("temple.people.write") {
                    Button { editMaster = MasterTarget(id: "") } label: {
                        Label(L10n.text("新增法师"), systemImage: "plus")
                    }.managementTab(selected: true).accessibilityIdentifier("temple.master.new")
                }
            }
        }
        if !kind.filters.isEmpty {
            HStack {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach([""] + kind.filters, id: \.self) { value in
                            let countKey = value == "in_progress" ? "executing" : value
                            let count = (data["counts"] as? AdminRecord)?[countKey] as? Int
                            Button {
                                page = 1
                                filter = value
                            } label: {
                                HStack {
                                    Text(value.isEmpty ? L10n.text("全部") : label(value))
                                    if let count { Text("\(count)").monospacedDigit() }
                                }.frame(minHeight: 30)
                            }.managementTab(selected: filter == value)
                                .accessibilityAddTraits(filter == value ? .isSelected : [])
                        }
                    }.padding(.vertical, 5)
                }.scrollIndicators(.hidden)
                if kind == .reviews {
                    Picker(L10n.text("评分"), selection: $rating) {
                        Text(L10n.text("全部评分")).tag(0)
                        ForEach(1...5, id: \.self) { n in Text(L10n.text("\(n) 星")).tag(n) }
                    }.labelsHidden().fixedSize().onChange(of: rating) { _, _ in page = 1 }
                }
                if !kind.fixedSize {
                    Menu {
                        Picker(L10n.text("每页条数"), selection: $size) {
                            ForEach([10,20,50,100], id: \.self) { Text("\($0)").tag($0) }
                        }
                    } label: {
                        Label(L10n.text("每页条数"), systemImage: "list.number").labelStyle(.iconOnly)
                    }.fixedSize().onChange(of: size) { _, _ in page = 1 }
                }
            }
        }
    }

    private var historyLookup: some View {
        Section {
            Picker(L10n.text("原单类型"), selection: $sourceKind) {
                Text(L10n.text("预约服务")).tag("booking")
                Text(L10n.text("加持任务")).tag("blessing")
            }.pickerStyle(.segmented)
            TextField(L10n.text("预约单号或任务编号"), text: $source)
                .textFieldStyle(.roundedBorder).autocorrectionDisabled()
            Button(L10n.text("查询历史跟进")) { showHistory = true }.disabled(historyKey == nil)
        } footer: { Text(L10n.text("跟进说明会留在历史记录中。取消订单、退款和履约需在原单处理。")) }
        .sheet(isPresented: $showHistory) {
            if let historyKey {
                TempleNotes(session: session, id: historyKey) { refresh += 1 }
            }
        }
    }

    private func masterRow(_ row: AdminRecord) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                EntryRow(record: row)
                Text(L10n.lookup(row.firstText("authStatus"))).font(.caption)
            }
            Text([row.firstText("position"), row.firstText("sect"), AdminDisplay.value(row["specialties"], "specialties")]
                .filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(.secondary)
            HStack {
                Text(AdminDisplay.value(row["shelfStatus"], "shelfStatus")).font(.caption)
                Spacer()
                if session.can("temple.people.write") {
                    Button(L10n.text("编辑")) { editMaster = MasterTarget(id: row.identifier) }
                    CommerceEnglish(session: session, kind: "master", id: TempleContract.segment(row.identifier))
                    let active = row.firstText("shelfStatus") == "on_shelf"
                    Button(L10n.lookup(active ? "下架" : "上架")) {
                        let target = TempleList.masters.endpoint + "/" + TempleContract.segment(row.identifier) + "/status"
                        change = Operation(active ? "下架法师":"上架法师", "PUT", target,
                                           fixed: ["status": active ? "off_shelf":"on_shelf"], initial: row, destructive: true)
                    }
                }
            }.buttonStyle(.borderless).frame(minHeight: 44)
        }
    }

    private func applySearch() {
        let input = search.trimmingCharacters(in:.whitespacesAndNewlines)
        guard input.unicodeScalars.count <= 60 else {
            error = L10n.text("搜索条件最多 60 字")
            return
        }
        error = ""
        if page == 1 && term == input { refresh += 1 }
        page = 1
        term = input
    }

    private func load(silent: Bool = false) async {
        let requested = query
        if !silent { busy = true }
        defer { if !Task.isCancelled && requested == query { busy = false } }
        do {
            let result = try await session.object("GET", kind.endpoint, query: requested)
            try Task.checkCancellation()
            guard requested == query else { return }
            _ = try TempleContract.list(result)
            data = result
            error = ""
        } catch {
            if !Task.isCancelled && requested == query { self.error = error.localizedDescription }
        }
    }
}
