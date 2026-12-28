import SwiftUI
import UniformTypeIdentifiers

struct ResourceDeck: View {
    @ObservedObject var session: AdminSession
    let path: String
    @State private var active = 0
    @State private var linkedOrder:String?
    let parameters:[String:String]

    init(session:AdminSession,path:String,parameters:[String:String]=[:]) {
        self.session=session;self.path=path;self.parameters=parameters
        if path == "/finance/reconcile", parameters["tab"] == "report" {
            _active = State(initialValue:1)
        } else if path == "/services/overview" {
            _active=State(initialValue:parameters["kind"] == "consultations" ? 1:0)
            _linkedOrder=State(initialValue:parameters["order"])
        }
    }

    private func sectionPicker(_ resources:[Resource]) -> some View {
        Picker(L10n.text("分类"),selection:$active) {
            ForEach(resources.indices,id:\.self) { index in Text(L10n.lookup(resources[index].title)).tag(index) }
        }.labelsHidden().pickerStyle(.segmented).padding(.horizontal,16).padding(.vertical,8)
    }

    var body: some View {
        let resources = OperationsCatalog.sections(path,templeID:session.templeID).filter {
            switch $0.endpoint {
            case "/finance/records/platform/demo": return session.roles.contains("platform_super")
            case "/admin/diy/review-policy":
                return session.roles.contains("platform_super") || session.roles.contains("shop_admin")
            default: return true
            }
        }
        if resources.indices.contains(active) {
            VStack(spacing:0) {
                if resources.count > 1 && path != "/services/overview" {
                    sectionPicker(resources)
                } else if path == "/services/overview" {
                    #if os(iOS)
                    sectionPicker(resources)
                    #endif
                }
                if path == "/services/overview" {
                    TabView(selection:$active) {
                        ForEach(resources.indices,id:\.self) { i in
                            DataPanel(session:session,resource:resources[i],initial:parameters)
                                .tabItem { Text(L10n.lookup(resources[i].title)) }.tag(i)
                        }
                    }
                    #if os(iOS)
                    .tabViewStyle(.page(indexDisplayMode:.never))
                    #else
                    .tabViewStyle(.automatic)
                    #endif
                    .navigationDestination(isPresented:Binding(get:{linkedOrder != nil},set:{if !$0 { linkedOrder=nil }})) {
                        if let linkedOrder { RecordDetail(session:session,resource:resources[active],original:["id":linkedOrder]) }
                    }
                } else {
                    DataPanel(session:session,resource:resources[active],initial:parameters).id(resources[active].id)
                }
            }
        } else {
            DirectRecord(session:session,path:path)
        }
    }
}

private struct DirectRecord: View {
    @ObservedObject var session: AdminSession
    let path: String
    private var match: (Resource, String)? {
        let mapping: [(String,String)] = [
            ("/temple/detail","/temple/list"),("/master/detail","/master/list"),("/user/detail","/user/list"),
            ("/commerce/products/edit","/commerce/products"),("/commerce/materials/edit","/commerce/materials"),
            ("/commerce/services/edit","/commerce/services"),("/masters/edit","/masters"),
            ("/commerce/orders","/commerce/orders"),("/commerce/returns","/commerce/returns"),
            ("/commerce/diy-orders","/commerce/diy-orders"),("/bookings","/bookings"),("/blessing-tasks","/blessing-tasks")]
        for (prefix, source) in mapping where path == prefix || path.hasPrefix(prefix + "/") {
            let sections = OperationsCatalog.sections(source, templeID:session.templeID)
            if let resource = source == "/commerce/services" ? sections.last : sections.first {
                return (resource,String(path.dropFirst(prefix.count+1)))
            }
        }
        return nil
    }
    var body: some View {
        if let (resource, id) = match {
            if !id.isEmpty {
                RecordDetail(session:session,resource:resource,original:["id":id])
            } else if let action = OperationCatalog.create(resource,session:session) {
                NewRecord(session:session,action:action)
            } else {
                DataPanel(session:session,resource:resource)
            }
        } else {
            ContentUnavailableView(L10n.text("暂无可用内容"), systemImage:"tray")
                #if DEBUG && NATIVE_ADMIN_CHECK
                .onAppear { AdminProbe.missing.insert(path) }
                #endif
        }
    }
}

struct NewMasterView: View {
    @ObservedObject var session: AdminSession
    var body: some View {
        if session.roles.contains("platform_super") {
            NewRecord(session:session,action:OperationCatalog.newIndependentMaster)
        } else {
            ContentUnavailableView(L10n.text("当前账号无此功能权限"),systemImage:"lock")
        }
    }
}

struct NewRecord: View {
    @ObservedObject var session: AdminSession
    let action: Operation
    @State private var presented = false
    @State private var complete = false
    var body: some View {
        VStack(spacing:16) {
            if complete { Label(L10n.text("已保存"),systemImage:"checkmark.circle") }
            Button(action.title) { presented = true }.managementTab(selected:true)
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .onAppear { presented = true }
        #if DEBUG && NATIVE_ADMIN_CHECK
        .onReceive(AdminProbe.closeCreation) { presented = false }
        #endif
        .sheet(isPresented:$presented) {
            OperationsEditor(session:session,action:action) { _ in complete = true }
        }
    }
}

struct DataPanel: View {
    @ObservedObject var session: AdminSession
    let resource: Resource
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var data: Any?
    @State private var page = 1
    @State private var term = ""
    @State private var status = ""
    @State private var busy = false
    @State private var error = ""
    @State private var editor: Operation?
    @State private var exporting = false
    @State private var report = AdminExport(data:Data())
    @State private var start = Calendar.current.date(byAdding:.day,value:-29,to:Date()) ?? Date()
    @State private var end = Date()
    @State private var saved = false
    @State private var revision = 0
    @State private var filters: [String:String] = [:]
    @State private var editingFilters = false
    @State private var size = 20
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var selectedSandbox: String?
    @State private var loadedRange = [String:String]()
    private var isOnboarding: Bool { resource.endpoint == "/auth/onboarding/reviews" }
    private var isSummary: Bool { resource.endpoint == "/admin/finance/reports" }
    private var isSandbox: Bool { resource.endpoint == "/admin/finance/payout-sandbox" }
    private var isReconciliation: Bool { resource.endpoint == "/payments/reconciliation" }

    init(session:AdminSession,resource:Resource,initial:[String:String]=[:]) {
        self.session=session
        self.resource=resource
        _page=State(initialValue:Int(initial["page"] ?? "") ?? 1)
        _size=State(initialValue:Int(initial["size"] ?? "") ?? 20)
        if let value=initial["status"] ?? resource.query["status"],resource.stateChoices.contains(value) {
            _status=State(initialValue:value)
        }
        if let field=resource.searchKey,let term=initial[field] { _term=State(initialValue:term) }
        let fields = PlatformFilter.fields(resource.endpoint)
        var selected = [String:String]()
        for field in fields where resource.query[field.id] == nil {
            if let value = initial[field.id], field.options.isEmpty || field.options.contains(value) {
                selected[field.id] = value
            }
        }
        _filters = State(initialValue:selected)
        if resource.query["startTime"] != nil, let from=initial["startTime"], let to=initial["endTime"],
           from<=to, let start=PromotionChoice.time(from), let end=PromotionChoice.time(to,end:true) {
            _start=State(initialValue:start)
            _end=State(initialValue:end)
        }
    }
    private var filterFields:[PlatformFilter] { PlatformFilter.fields(resource.endpoint).filter { resource.query[$0.id] == nil } }
    private var rows: [AdminRecord] { resource.rows(data) }
    private var overview: AdminRecord { data as? AdminRecord ?? [:] }
    private var trigger: String {
        [resource.id, String(page), String(size),status, resource.searchKey == nil ? "" : term, String(revision),
         String(navigation.revision), String(start.timeIntervalSince1970), String(end.timeIntervalSince1970)].joined(separator:"|")
    }

    private var visibleRows: [AdminRecord] {
        if term.isEmpty || resource.searchKey != nil { return rows }
        return rows.filter { row in row.contains { key,value in
            AdminDisplay.visible(key) && AdminDisplay.value(value,key).localizedCaseInsensitiveContains(term)
        } }
    }

    private var hasNext: Bool {
        if let more = overview["hasMore"] as? Bool { return more }
        if let total = overview[resource.collection == "withdrawals" ? "withdrawalTotal":"total"] as? Int ?? overview["total"] as? Int {
            return page * ((overview["size"] ?? overview["pageSize"]) as? Int ?? size) < total
        }
        return rows.count == (isOnboarding ? 50:size)
    }

    var body: some View {
        VStack(spacing:0) {
            controls
            if resource.endpoint == "/admin/platform/temple-exceptions" {
                NavigationLink { OriginalOrderHistory(session:session) } label: {
                    Label(L10n.text("查询已移出待办的原单"),systemImage:"clock.arrow.circlepath")
                }.frame(maxWidth:.infinity,alignment:.trailing).padding(.horizontal,16)
            }
            if !filters.isEmpty {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(filterFields) { field in
                            if let value=filters[field.id] {
                                Button { filters[field.id]=nil;page=1;revision += 1 } label: {
                                    Label(L10n.lookup(field.label)+" · "+AdminDisplay.value(value,"type"),systemImage:"xmark.circle")
                                }.managementTab(selected:false)
                            }
                        }
                        Button(L10n.text("清空筛选")) { filters.removeAll();page=1;revision += 1 }
                    }.padding(.horizontal,16).padding(.bottom,8)
                }.scrollIndicators(.hidden)
            }
            if resource.query["startTime"] != nil { dateControls }
            if isReconciliation && session.canOpen("/commerce/returns") {
                Button(L10n.text("退货退款管理")) { navigation.show("/commerce/returns") }
                    .buttonStyle(.borderless).padding(.bottom,8)
            }
            if data == nil && busy {
                ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity)
            } else if !error.isEmpty && data == nil {
                ContentUnavailableView {
                    Label(L10n.text("暂时无法加载"),systemImage:"exclamationmark.triangle")
                } description: { Text(error) } actions: {
                    Button(L10n.text("重新加载")) { revision += 1 }.managementTab(selected:true)
                }
            } else {
                records.refreshable { await load() }
            }
            if resource.pages && (hasNext || page > 1) {
                HStack(spacing:24) {
                    Button(L10n.text("上一页")) { page -= 1 }.disabled(page <= 1 || busy)
                    let label=Text(L10n.text("第 \(page) 页")).monospacedDigit()
                        .contentTransition(reduced ? .identity : .numericText())
                    if isReconciliation || isOnboarding || resource.endpoint.hasPrefix("/ai/admin/agent/") { label }
                    else {
                        Menu {
                            Picker(L10n.text("每页条数"),selection:$size) {
                                ForEach([10,20,50,100],id:\.self) { Text(String($0)).tag($0) }
                            }
                        } label: { label }
                        .onChange(of:size) { _,_ in page=1 }
                    }
                    Button(L10n.text("下一页")) { page += 1 }.disabled(!hasNext || busy)
                }.padding(12)
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .animation(reduced ? nil : .easeOut(duration:0.16), value:page)
        .animation(reduced ? nil : .easeOut(duration:0.16), value:status)
        .navigationDestination(isPresented:Binding(get:{ selectedSandbox != nil },set:{ if !$0 { selectedSandbox=nil } })) {
            if let id=selectedSandbox {
                RecordDetail(session:session,resource:resource,original:["id":id]) { revision += 1 }
            }
        }
        .overlay(alignment:.top) { if busy && data != nil { ProgressView().controlSize(.small) } }
        .task(id:trigger) {
            if !term.isEmpty && resource.searchKey != nil {
                try? await Task.sleep(for:.milliseconds(280))
                if Task.isCancelled { return }
            }
            await load()
        }
        .sheet(isPresented:$editingFilters) {
            PlatformFilters(session:session,fields:filterFields,current:filters) { values in
                filters=values;page=1;revision += 1
            }
        }
        .sheet(item:$editor) { action in
            OperationsEditor(session:session,action:action) { response in
                saved = true
                revision += 1
                if isSandbox, let id=(response as? AdminRecord)?["id"] as? String, !id.isEmpty {
                    selectedSandbox = id
                }
            }
        }
        .fileExporter(isPresented:$exporting,document:report,contentType:.commaSeparatedText,
                      defaultFilename:resource.title + "-\(page).csv") { result in
            if case .failure(let e) = result { error = e.localizedDescription }
        }
    }

    private var dateControls: some View {
        ViewThatFits(in:.horizontal) {
            HStack { dateFields }
            VStack { dateFields }
        }
        .environment(\.timeZone,TimeZone(identifier:"Asia/Shanghai")!)
        .padding(.horizontal,16).padding(.bottom,10)
    }

    @ViewBuilder private var dateFields:some View {
        HStack {
            DatePicker(L10n.text("起始日期"),selection:$start,in:...end,displayedComponents:.date).labelsHidden()
            Text("–")
            DatePicker(L10n.text("结束日期"),selection:$end,in:start...,displayedComponents:.date).labelsHidden()
        }
        Menu {
            Button(L10n.text("本月")) { chooseMonth(0) }
            Button(L10n.text("上月")) { chooseMonth(-1) }
            Button(L10n.text("近 30 天")) {
                start=Date(timeIntervalSinceNow:-29*86400)
                end=Date()
            }
        } label: {
            Label(L10n.text("选择月份"),systemImage:"calendar")
        }.labelStyle(.iconOnly).accessibilityIdentifier("finance.month")
    }

    private func chooseMonth(_ offset:Int) {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=TimeZone(identifier:"Asia/Shanghai")!
        guard let day=calendar.date(byAdding:.month,value:offset,to:.now),
              let range=calendar.dateInterval(of:.month,for:day) else { return }
        start=range.start
        end=min(Date(),range.end.addingTimeInterval(-1))
    }

    private var controls: some View {
        HStack(spacing:12) {
            if resource.pages || !rows.isEmpty {
                HStack {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    let prompt = isReconciliation ? L10n.text("订单号或支付单号") :
                        (resource.searchKey == nil ? L10n.text("筛选当前页") : L10n.text("搜索"))
                    TextField(prompt,text:$term)
                        .accessibilityIdentifier("list.search")
                        .textFieldStyle(.plain).onChange(of:term) { _,_ in page = 1 }
                        .onSubmit { revision += 1 }
                    if !term.isEmpty {
                        Button { term = "" } label: { Image(systemName:"xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel(L10n.text("清空搜索"))
                    }
                }
                .padding(.horizontal,10).frame(minHeight:40)
                .background(Color("Jade").opacity(0.07),in:RoundedRectangle(cornerRadius:10))
            } else { Spacer() }
            if !filterFields.isEmpty {
                Button { editingFilters=true } label: {
                    Label(L10n.text("更多筛选"),systemImage:filters.isEmpty ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }.labelStyle(.iconOnly)
            }
            if !resource.stateChoices.isEmpty {
                Menu {
                    Picker(L10n.text("状态"),selection:$status) {
                        Text(L10n.text("全部")).tag("")
                        ForEach(resource.stateChoices,id:\.self) { Text(AdminDisplay.value($0,"status")).tag($0) }
                    }
                } label: {
                    Label(status.isEmpty ? L10n.text("状态") : AdminDisplay.value(status,"status"),systemImage:"line.3.horizontal.decrease")
                }
                .onChange(of:status) { _,_ in page = 1 }
            }
            if isSummary && !overview.isEmpty {
                Button {
                    let summary = overview.merging(loadedRange) { _,value in value }
                    report = AdminExport(rows:[summary])
                    exporting = true
                } label: { Label(L10n.text("导出汇总"),systemImage:"square.and.arrow.up") }
                .disabled(busy || !error.isEmpty)
            } else if !visibleRows.isEmpty {
                Button {
                    report = AdminExport(rows:visibleRows)
                    exporting = true
                } label: { Label(L10n.text("导出当前页"),systemImage:"square.and.arrow.up") }
                    .labelStyle(.iconOnly).disabled(busy || !error.isEmpty)
            }
            if let create = OperationCatalog.create(resource,session:session),resource.endpoint != "/admin/diy/review-policy" {
                Button { editor = create } label: { Label(create.title,systemImage:"plus") }
                    .labelStyle(.iconOnly).managementTab(selected:true).accessibilityIdentifier("create.record")
            }
        }
        .controlSize(.large).padding(.horizontal,16).padding(.vertical,8)
    }

    private var records: some View {
        let entries = visibleRows
        let metadata = overview.filter { !["page","list","items","records","total","size","pageSize","hasMore",resource.collection ?? ""].contains($0.key) }
        return List {
            if isSandbox {
                Label(L10n.text("模拟流程使用虚拟收款对象，不发生真实转账。"),systemImage:"testtube.2")
                    .font(.footnote).foregroundStyle(.secondary)
            } else if resource.endpoint == "/admin/finance/withdrawals" {
                Label(L10n.text("审核通过仅更新状态，不会实际打款。"),systemImage:"info.circle")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if !error.isEmpty {
                Section {
                    Text(error).foregroundStyle(.red)
                    Button(L10n.text("重新加载")) { revision += 1 }
                }
            }
            if saved { Label(L10n.text("已保存"),systemImage:"checkmark.circle").foregroundStyle(Color("Jade")) }
            if resource.endpoint == "/admin/temples/info" {
                Button { navigation.account = true } label: { Label(session.accountName,systemImage:"person.crop.circle") }
            }
            if !metadata.isEmpty && !isSandbox {
                if let overview = metadata["summary"] as? AdminRecord { Section { MetricsView(record:overview) } }
                if metadata.contains(where: { $0.value is NSNumber }) && !resource.pages && resource.endpoint != "/admin/diy/review-policy" {
                    Section { MetricsView(record:metadata).padding(.vertical,8) }
                }
                if resource.endpoint == "/admin/diy/review-policy" {
                    LabeledContent(L10n.text("模拟订单自动审核"),value:AdminDisplay.value(metadata["enabled"],"enabled"))
                    Text(L10n.text("仅作用于开启后创建并完成模拟支付的新订单。真实订单仍由人工审核。"))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let policy = OperationCatalog.create(resource,session:session), resource.endpoint == "/admin/diy/review-policy" {
                    Button(policy.title) {
                        var action = policy
                        action.initial = metadata
                        editor = action
                    }
                }
                if !resource.pages || rows.isEmpty {
                    Section {
                        if !resource.pages, resource.rows(data).isEmpty {
                            ForEach(OperationCatalog.actions(resource,row:overview,session:session)) { action in
                                Button(action.title) { editor = action }
                            }
                        }
                        let numeric = Set(metadata.keys.filter { metadata[$0] is NSNumber && !resource.pages })
                        RecordFields(data:metadata,excluding:numeric.union(["summary","salesTrend","trend"]))
                    }
                }
            }
            if entries.isEmpty && (metadata.isEmpty || !term.isEmpty || isSandbox) && !busy && error.isEmpty {
                ContentUnavailableView(L10n.text("暂无记录"),systemImage:"tray")
            }
            if !entries.isEmpty {
                Section {
                    ForEach(entries.indices,id:\.self) { index in
                        let row = entries[index]
                        NavigationLink {
                            RecordDetail(session:session,resource:resource,original:row) { revision += 1 }
                        } label: { EntryRow(record:row) }
                        .accessibilityIdentifier("record." + row.identifier)
                        .disabled(busy || !error.isEmpty)
                    }
                } header: {
                    if let total = overview[resource.collection == "withdrawals" ? "withdrawalTotal":"total"] as? Int ?? overview["total"] as? Int { Text(L10n.text("共 \(total) 条")) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color("Paper"))
    }

    private func load() async {
        busy = true
        defer { if !Task.isCancelled { busy = false } }
        error = ""
        var source = resource
        if status.isEmpty && !source.stateChoices.isEmpty { source.query["status"] = nil }
        if resource.query["startTime"] != nil {
            let formatter = PromotionChoice.dateParser()
            formatter.dateFormat = "yyyy-MM-dd"
            source.query["startTime"] = formatter.string(from:start)
            source.query["endTime"] = formatter.string(from:end)
        }
        do {
            let value = try await source.fetch(session,page:page,term:term,status:status,filters:filters,size:size)
            guard !Task.isCancelled else { return }
            if isSummary {
                guard let object=value as? AdminRecord,
                      ["totalIncome","totalSettlement","totalWithdrawal","orderCount"].allSatisfy({object[$0] is NSNumber}) else {
                    throw AdminIssue("报表数据不完整，请重新加载")
                }
                loadedRange = source.query
            }
            data = value
        } catch {
            if !Task.isCancelled {
                data = nil
                self.error = error.localizedDescription
            }
        }
    }
}

struct RecordDetail: View {
    @ObservedObject var session: AdminSession
    let resource: Resource
    let original: AdminRecord
    var changed: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var navigation:AdminNavigation
    @EnvironmentObject private var draft:AgentDraft
    @State private var full: AdminRecord?
    @State private var related: AdminRecord = [:]
    @State private var editor: Operation?
    @State private var error = ""
    @State private var loading = false
    @State private var revision = 0
    @State private var exporting = false
    @State private var export = AdminExport(data:Data())
    @State private var filename = ""
    @State private var sending = false
    @State private var importing = false
    @State private var progressFiles = [String]()
    @State private var note = ""
    @State private var updateID = UUID().uuidString
    @State private var confirmReceipt = false
    private var row: AdminRecord { full ?? original }
    private var key: String { original.identifier.addingPercentEncoding(withAllowedCharacters:.alphanumerics) ?? "" }
    private var source: String { resource.endpoint }
    private var isSandbox:Bool { source == "/admin/finance/payout-sandbox" }
    private var order:Bool { source == "/admin/orders" || source == "/admin/diy/orders" }
    private var excludeFields:Set<String> {
        if isSandbox { return ["events","record"] }
        if order { return ["items","logistics","designSnapshot","pricingSnapshot","blessingTask"] }
        return []
    }
    private var booking: Bool { source == "/admin/bookings" || source == "/bookings/journeys" }

    #if os(macOS)
    private struct FieldStyle: LabeledContentStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(alignment:.firstTextBaseline,spacing:18) {
                configuration.label.foregroundStyle(.secondary)
                Spacer(minLength:8)
                configuration.content
            }
        }
    }
    #endif

    @ViewBuilder private func details<Actions:View, Information:View>(
        @ViewBuilder _ actions: () -> Actions, @ViewBuilder information: () -> Information
    ) -> some View {
        #if os(macOS)
        // The controls and attachments change as details arrive. Keeping this
        // document outside the table prevents re-entry into AppKit's row delegate.
        let controls = actions()
        let fields = information()
        GeometryReader { proxy in
            let wide = proxy.size.width > 740
            let layout = wide ? AnyLayout(HStackLayout(alignment:.top,spacing:24)) : AnyLayout(VStackLayout(alignment:.leading,spacing:18))
            ScrollView {
                layout {
                    VStack(alignment:.leading,spacing:14) { controls }
                        .controlSize(.large)
                        .frame(maxWidth:.infinity,alignment:.leading)
                        .padding(20)
                        .background(.background,in:RoundedRectangle(cornerRadius:18))
                        .frame(width:wide ? 254 : nil)
                    VStack(alignment:.leading,spacing:14) { fields }
                        .labeledContentStyle(FieldStyle())
                        .frame(maxWidth:.infinity,alignment:.leading)
                        .padding(20)
                        .background(.background,in:RoundedRectangle(cornerRadius:18))
                }
                .frame(maxWidth:1040)
                .padding(24)
                .frame(maxWidth:.infinity)
            }
        }
        #else
        List { actions(); information() }
        #endif
    }

    var body: some View {
        details {
            if loading { ProgressView() }
            if !error.isEmpty {
                Text(error).foregroundStyle(.red).textSelection(.enabled)
                Button(L10n.text("重新加载")) { revision += 1 }.disabled(loading)
            }
            Section {
                EntryRow(record:row)
                if !loading && error.isEmpty && (!resource.detail || full != nil) {
                    let actions = OperationCatalog.actions(resource,row:row,session:session)
                    ForEach(actions) { action in
                        Button(action.title,role:action.destructive ? .destructive : nil) { editor = action }
                    }
                }
                if session.role == .platform, session.roles.contains("platform_super"),
                   let full, !loading, !key.isEmpty, source == "/admin/platform/temples" || source == "/admin/platform/masters" {
                    ProviderLinks(session:session, kind:source.hasSuffix("/masters") ? "master":"temple",
                                  id:key, record:full) { changed(); revision += 1 }
                }
                if source == "/admin/platform/beliefs" && OperationCatalog.canEdit(resource,session) {
                    CommerceEnglish(session:session,kind:source.hasSuffix("beliefs") ? "belief":"intention",id:original.identifier)
                }
                if ["/admin/platform/temples","/admin/platform/masters"].contains(source) && !key.isEmpty {
                    if session.canOpen("/settings/account") {
                        Button(L10n.text("查看关联账号")) {
                            navigation.show("/settings/account",parameters:[source.hasSuffix("temples") ? "templeId":"masterId":original.identifier])
                        }
                    }
                    if source.hasSuffix("temples") && session.canOpen("/temple/review") {
                        Button(L10n.text("查看本寺审核记录")) { navigation.show("/temple/review",parameters:["templeCode":original.identifier]) }
                    }
                }
                if source == "/admin/platform/temples" && OperationCatalog.canEdit(resource,session) {
                    CommerceEnglish(session:session,kind:"temple",id:original.identifier)
                }
                if source == "/admin/platform/masters" && OperationCatalog.canEdit(resource,session) {
                    CommerceEnglish(session:session,kind:"master",id:original.identifier)
                    NavigationLink(L10n.text("服务与定价")) { ProviderServices(session:session,id:key) }
                }
                if booking && row.firstText("masterId").isEmpty &&
                    ["success","refunding","refunded"].contains(row.firstText("paymentStatus")) {
                    NavigationLink(L10n.text("预约沟通")) { BookingConversation(session:session,booking:key) }
                }
                if source == "/admin/orders/returns", let orderID = row["orderId"] as? Int,
                   session.canOpen("/commerce/orders/" + String(orderID)) {
                    NavigationLink(L10n.text("查看原订单"),value:"/commerce/orders/" + String(orderID))
                }
                if order, let logistics = row["logistics"] as? AdminRecord,
                   !logistics.firstText("trackingNo").isEmpty, session.canOpen("/commerce/logistics") {
                    Button(L10n.text("查询物流")) {
                        navigation.show("/commerce/logistics",parameters:["tab":"tracking","trackingNo":logistics.firstText("trackingNo")])
                    }
                }
                if order,let no = row["orderNo"] as? String, !no.isEmpty, session.canOpen("/finance/payments") {
                    Button(L10n.text("查看支付与退款")) { navigation.show("/finance/payments",parameters:["no":no]) }
                }
                if isSandbox, let attempt=row["attempt"] as? Int {
                    LabeledContent(L10n.text("模拟次数"),value:String(attempt))
                    if row.firstText("status") == "unknown" {
                        Label(L10n.text("模拟结果未知，请先查单确认再决定是否重试。"),systemImage:"exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(.orange)
                    } else {
                        Text(L10n.text("仅使用虚拟收款对象。此流程不会发生真实转账。"))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if source == "/auth/onboarding/reviews", row.firstText("status") == "submitted",
                   let profile=row["profile"] as? AdminRecord,
                   (profile["traditionCodes"] as? [String] ?? []).isEmpty {
                    Label(L10n.text("当前申请缺少标准宗派或信俗，请退回补充。"),systemImage:"exclamationmark.triangle")
                        .font(.footnote).foregroundStyle(.orange)
                }
                if source == "/ai/admin/agent/feedback" {
                    if !row.firstText("debugId").isEmpty {
                        NavigationLink(L10n.text("查看试答")) {
                            RecordDetail(session:session,resource:Resource("试答记录","/ai/admin/agent/debug",detail:true),original:["id":row.firstText("debugId")])
                        }
                    } else if let run=row["runId"] as? Int,run>0 {
                        NavigationLink(L10n.text("查看工具轨迹")) {
                            DataPanel(session:session,resource:Resource("工具轨迹","/ai/admin/agent/runs/"+String(run)+"/tools",pages:false))
                        }
                    }
                    Button(L10n.text("去复测")) {
                        Task {
                            if draft.workspace.isEmpty { await draft.load(session) }
                            let code=row.firstText("skillCode")
                            guard draft.enabled.contains(code) else {error=L10n.text("请先启用对应技能");return}
                            draft.select(code,mode:draft.workspace.firstText("runtimeMode")=="harness" ? "harness":"classic")
                            draft.question=""
                            navigation.show("/ai/debug")
                        }
                    }.disabled(draft.locked)
                }
                if source == "/admin/files/backups" {
                    Button(L10n.text("下载备份")) { Task { await downloadBackup() } }
                }
                if source == "/ai/admin/knowledge-bases" {
                    NavigationLink(L10n.text("知识库文档")) { KnowledgeDocuments(session:session,id:key) }
                }
            }
        } information: {
            if order && full != nil { OrderContents(session:session,row:row,diy:source=="/admin/diy/orders") }
            if isSandbox, let events = row["events"] as? [AdminRecord] {
                SandboxTimeline(events:events)
            }
            if ["/admin/platform/community/posts","/admin/audit/reports","/admin/orders/returns",
                "/admin/platform/masters/audits","/admin/platform/temples/audits"].contains(source) {
                ModerationMedia(session:session,record:row)
            }
            if booking && row.firstText("status") == "in_progress" {
                Section(L10n.text("服务记录与回执")) {
                    TextField(L10n.text("填写服务进度或回执说明"),text:$note,axis:.vertical).lineLimit(3...8)
                    Button { importing = true } label: { Label(L10n.text("添加凭证"),systemImage:"paperclip") }
                    if !progressFiles.isEmpty { Text(L10n.text("已上传 \(progressFiles.count) 个附件")) }
                    Button(L10n.text("发布进度")) { Task { await publish(false) } }.disabled(note.isEmpty || sending)
                    Button(L10n.text("提交服务回执")) { confirmReceipt = true }.disabled(note.isEmpty || sending)
                }
            }
            if !related.isEmpty {
                Section(L10n.text("关联记录")) { RecordFields(data:related) }
            }
            if !attachments.isEmpty {
                Section(L10n.text("凭证与附件")) {
                    ForEach(attachments.indices,id:\.self) { index in
                        let item = attachments[index]
                        Button { Task { await fetchFile(item) } } label: {
                            Label(item.name,systemImage:"arrow.down.doc")
                        }
                    }
                }
            }
            Section(L10n.text("详细信息")) { RecordFields(data:row,excluding:excludeFields) }
        }
        .scrollContentBackground(.hidden).background(Color("Paper"))
        .navigationTitle(L10n.lookup(resource.title))
        .task(id:revision) { await load() }
        .refreshable { await load() }
        .sheet(item:$editor) { action in
            OperationsEditor(session:session,action:action) { reply in
                if action.title == L10n.text("检索测试") { related = ["result":reply]; return }
                changed()
                if action.method == "DELETE" || !resource.detail { dismiss() }
                else { revision += 1 }
            }
        }
        .fileExporter(isPresented:$exporting,document:export,contentType:.data,defaultFilename:filename) { result in
            if case .failure(let e) = result { error = e.localizedDescription }
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.image,.movie,.pdf]) { selection in
            Task {
                sending = true
                defer { sending = false }
                do {
                    let response = try await session.uploadFile(selection.get(), endpoint:"/bookings/\(key)/receipt-files")
                    let id = response.firstText("id")
                    guard !id.isEmpty else { throw AdminIssue("未能读取附件编号") }
                    progressFiles.append(id)
                } catch { self.error = error.localizedDescription }
            }
        }
        .confirmationDialog(L10n.text("确认提交服务回执？"),isPresented:$confirmReceipt,titleVisibility:.visible) {
            Button(L10n.text("提交")) { Task { await publish(true) } }
        }
    }

    private func load() async {
        loading = true
        error = ""
        defer { loading = false }
        do {
            if resource.detail && !key.isEmpty {
                let detail = try await session.object("GET",source+"/"+key)
                if isSandbox {
                    guard let record=detail["record"] as? AdminRecord, record.identifier==original.identifier,
                          let events=detail["events"] as? [AdminRecord],record["simulated"] as? Bool == true else {
                        throw AdminIssue("模拟记录格式不完整，请重新加载")
                    }
                    full=record.merging(["events":events]) { _,new in new }
                } else if source == "/admin/platform/temples" {
                    guard let temple = detail["temple"] as? AdminRecord, !temple.firstText("name").isEmpty else {
                        throw AdminIssue("寺院详情数据结构不完整")
                    }
                    full = original.merging(temple) { _,latest in latest }
                    related = detail.filter { $0.key != "temple" }
                } else if source == "/admin/users",let profile=detail["user"] as? AdminRecord {
                    full = original.merging(profile) { _,latest in latest }.merging(detail.filter{$0.key != "user"}) { _,latest in latest }
                } else {
                    full = original.merging(detail) { _,latest in latest }
                }
            }
            if booking || source == "/admin/platform/service-orders/bookings" {
                let prefix = booking ? "/bookings/" : source+"/"
                related = try await session.object("GET",prefix+key+"/fulfillment")
            } else if source == "/ai/admin/agent/runs" {
                related = try await session.object("GET",source+"/"+key+"/tools")
            } else if source.hasSuffix("exceptions") {
                related = try await session.object("GET",source+"/"+key)
            } else if source == "/auth/onboarding/reviews" {
                related = try await session.object("GET","/auth/onboarding/history",query:["id":original.identifier])
            } else if source == "/admin/users" {
                related = ["boards":try await session.request("GET","/admin/users/analytics/user/"+key)]
            }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func publish(_ receipt:Bool) async {
        sending = true
        defer { sending = false }
        var body: AdminRecord = ["fileIds":progressFiles]
        if receipt { body["summary"] = note } else { body["content"] = note; body["id"] = updateID }
        do {
            _ = try await session.request("POST","/bookings/\(key)/"+(receipt ? "receipts" : "progress/update"),body:body)
            note = ""
            progressFiles = []
            updateID = UUID().uuidString
            changed()
            revision += 1
        } catch { self.error = error.localizedDescription }
    }

    private struct Download {
        let path: String
        let name: String
    }

    private var attachments: [Download] {
        var files = [Download]()
        if source == "/auth/onboarding/reviews", let profile = row["profile"] as? AdminRecord {
            for (i,id) in (profile["evidenceIds"] as? [String] ?? []).enumerated() {
                if let escaped = id.addingPercentEncoding(withAllowedCharacters:.alphanumerics) {
                    files.append(Download(path:"/auth/onboarding/evidence?id="+escaped,name:"证明材料-\(i+1)"))
                }
            }
        }
        for kind in ["receipts","records"] {
            for item in related[kind] as? [AdminRecord] ?? [] {
                for file in item["files"] as? [AdminRecord] ?? [] {
                    if let escaped = file.identifier.addingPercentEncoding(withAllowedCharacters:.alphanumerics) {
                        files.append(Download(path:"/bookings/\(key)/receipt-files/"+escaped,name:file.firstText("name","id")))
                    }
                }
            }
        }
        return files
    }

    private func fetchFile(_ item:Download) async {
        do {
            let bytes = try await session.attachment(item.path)
            export = AdminExport(data:bytes)
            filename = (item.name as NSString).lastPathComponent
            exporting = true
        } catch { self.error = error.localizedDescription }
    }

    private func downloadBackup() async {
        let file = row.firstText("filename")
        guard !file.isEmpty, let escaped = file.addingPercentEncoding(withAllowedCharacters:.alphanumerics) else { return }
        do {
            let result = try await session.object("GET","/admin/files/backups/"+escaped+"/download")
            guard let url = URL(string:result.firstText("url"),relativeTo:session.origin),
                  url.scheme == "https", url.user == nil, url.password == nil else { throw AdminIssue("无效下载地址") }
            let (data,response) = try await URLSession.shared.data(from:url)
            guard (response as? HTTPURLResponse)?.statusCode == 200, response.mimeType != "application/json" else { throw AdminIssue("下载失败") }
            export = AdminExport(data:data)
            filename = (file as NSString).lastPathComponent
            exporting = true
        } catch { self.error = error.localizedDescription }
    }
}


private struct SandboxTimeline: View {
    let events:[AdminRecord]
    @Environment(\.accessibilityReduceMotion) private var reduced
    private func title(_ event:AdminRecord) -> String {
        switch event.firstText("stage") {
        case "processing": return L10n.text("模拟处理中")
        case "result": return L10n.text("模拟回执")
        default:
            return L10n.lookup(["approve":"模拟审核通过","reject":"模拟驳回","resolve":"模拟查单确认",
                                "retry":"重试模拟打款","submit":"提交模拟打款"][event.firstText("action")] ?? "创建模拟记录")
        }
    }
    var body: some View {
        Section(L10n.text("模拟事件记录")) {
            ForEach(events,id:\.identifier) { row in
                VStack(alignment:.leading,spacing:6) {
                    Label(title(row),systemImage:"clock.arrow.circlepath").font(.headline)
                    let state = ["fromStatus","toStatus"].map { AdminDisplay.value(row[$0],$0) }.filter { !$0.isEmpty }
                    Text(state.joined(separator:" → "))
                    Text(row.firstText("createdAt") + " · v" + row.firstText("version") + " · #" + row.firstText("actorId"))
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }.padding(.vertical,5)
            }
        }.animation(reduced ? nil : .easeOut(duration:0.2),value:events.count)
    }
}

private struct OrderContents: View {
    let session:AdminSession
    let row:AdminRecord
    let diy:Bool
    private var items:[AdminRecord] { row["items"] as? [AdminRecord] ?? [] }
    var body:some View {
        if let shipping=row["logistics"] as? AdminRecord,!shipping.firstText("trackingNo").isEmpty {
            Section(L10n.text("物流信息")) {
                RecordFields(data:shipping,excluding:["id","orderId"])
            }
        }
        if diy, row.firstText("status") == "pending_review" {
            let paid=row.firstText("paymentStatus") == "success"
            Label(L10n.lookup(paid ? "请核对款式、用料与金额。审核通过后开始制作，驳回将发起退款。" : "尚未付款，无需审核。"),
                  systemImage:"info.circle").font(.footnote).foregroundStyle(.secondary)
        }
        if diy, let raw = row["designSnapshot"] as? String, !raw.isEmpty {
            OrderBraceletPreview(raw:raw)
        }
        Section(L10n.lookup(diy ? "材料明细":"商品明细")) {
            if items.isEmpty { Text(L10n.text("暂无明细")).foregroundStyle(.secondary) }
            ForEach(items.indices,id:\.self) { i in
                line(items[i])
            }
        }
        if diy,let task=row["blessingTask"] as? AdminRecord,!task.firstText("taskNo").isEmpty {
            Section(L10n.text("加持任务")) {
                RecordFields(data:task,excluding:["certificateUrls"])
            }
            ModerationMedia(session:session,record:task)
        }
    }

    private func line(_ item:AdminRecord) -> some View {
        let price = (item["unitPrice"] ?? item["price"]) as? NSNumber
        let quantity=item["quantity"] as? Int ?? 0
        let variant=[item.firstText("spec","skuSpec"),item.firstText("subtype")].filter { !$0.isEmpty }
        return HStack(alignment:.top,spacing:10) {
            if let image=CommerceImageInput.image(item.firstText("image"),origin:session.origin) {
                TemplePicture(url:image,title:"商品图片",height:64).frame(width:64)
            }
            VStack(alignment:.leading,spacing:5) {
                Text(item.firstText("productName","materialName","name","materialId")).font(.headline)
                if !variant.isEmpty { Text(variant.joined(separator:" · ")).font(.caption).foregroundStyle(.secondary) }
                Text(AdminDisplay.value(price,"unitPrice") + " × \(quantity)").monospacedDigit()
            }
            Spacer(minLength:5)
            if let price {
                Text((price.decimalValue * Decimal(quantity)).formatted(.currency(code:"CNY").locale(Locale(identifier:"zh_CN"))))
                    .font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.72)
            }
        }.padding(.vertical,5)
    }
}
