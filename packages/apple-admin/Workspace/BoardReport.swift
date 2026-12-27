import SwiftUI
import Charts

struct BoardReport: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var days = 30
    @State private var source = ""
    @State private var report = AdminRecord()
    @State private var loading = false
    @State private var error = ""
    @State private var exporting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var boards: [AdminRecord] { report["boards"] as? [AdminRecord] ?? [] }
    private var business: [AdminRecord] { (report["business"] as? AdminRecord)?["rows"] as? [AdminRecord] ?? [] }

    var body: some View {
        List {
            Section {
                HStack {
                    Picker(L10n.text("客户端"),selection:$source) {
                        Text(L10n.text("全部")).tag("")
                        Text("H5").tag("h5")
                        Text("iOS").tag("ios")
                    }.labelsHidden().pickerStyle(.segmented)
                    Picker(L10n.text("统计区间"),selection:$days) {
                        ForEach([7,30,90],id:\.self) { d in Text(L10n.text("近 \(d) 天")).tag(d) }
                    }.labelsHidden().fixedSize()
                }
                if loading { ProgressView() }
                if !error.isEmpty {
                    Text(error).foregroundStyle(.red)
                    Button(L10n.text("重试")) { Task { await load() } }
                }
                if let usage = report["usage"] as? AdminRecord { MetricsView(record:usage).padding(.vertical,10) }
                if let trend = report["trend"] as? [AdminRecord], !trend.isEmpty {
                    MetricsView(record:["trend":trend])
                }
                if !business.isEmpty {
                    Button { exporting = true } label: { Label(L10n.text("导出业务数据"),systemImage:"square.and.arrow.up") }
                }
            }
            ForEach(boards.indices,id:\.self) { index in
                let item = boards[index]
                Section(AdminDisplay.value(item["board"],"board")) {
                    MetricsView(record:item).padding(.vertical,8)
                    if let usage = item["usage"] as? AdminRecord { MetricsView(record:usage) }
                    ForEach(["entry","revisit","repurchase","campaignRepeat","askAgain"],id:\.self) { key in
                        if let rate = item[key] as? AdminRecord, let total = rate["total"] as? Int, let matched = rate["matched"] as? Int {
                            let ratio = total > 0 ? Double(matched)/Double(total) : 0
                            VStack(spacing:6) {
                                HStack {
                                    Text(AdminDisplay.label(key))
                                    Spacer()
                                    Text(total == 0 ? "—" : ratio.formatted(.percent.precision(.fractionLength(1))))
                                        .monospacedDigit()
                                }
                                ProgressView(value:min(1,ratio))
                            }.padding(.vertical,5)
                        }
                    }
                    if let funnel = item["funnel"] as? [AdminRecord], !funnel.isEmpty {
                        Chart(funnel.indices,id:\.self) { i in
                            BarMark(x:.value("用户数",funnel[i]["users"] as? Int ?? 0),
                                    y:.value("操作",AdminDisplay.label(funnel[i].firstText("action"))))
                            .foregroundStyle(Color("Jade").gradient).cornerRadius(4)
                        }.frame(height:CGFloat(funnel.count)*30+34)
                    }
                }
            }
            if !loading && error.isEmpty && boards.isEmpty {
                ContentUnavailableView(L10n.text("暂无记录"),systemImage:"chart.xyaxis.line")
            }
        }
        .scrollContentBackground(.hidden)
        .task(id:"\(days):\(source):\(navigation.revision)") { await load() }
        .refreshable { await load() }
        .fileExporter(isPresented:$exporting,document:AdminExport(rows:business),contentType:.commaSeparatedText,defaultFilename:"经营分析.csv") { result in
            if case .failure(let failure) = result { error = failure.localizedDescription }
        }
    }

    private func load() async {
        loading = true
        error = ""
        defer { if !Task.isCancelled { loading = false } }
        do {
            let data = try await session.object("GET","/admin/users/analytics/boards",query:["days":String(days),"client":source])
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration:0.18)) { report = data }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}

struct ProviderServices: View {
    @ObservedObject var session: AdminSession
    let id:String
    @State private var names:[AdminRecord] = []
    @State private var prices:[String:String] = [:]
    @State private var selected = Set<String>()
    @State private var busy = false
    @State private var loaded = false
    @State private var message = ""
    @State private var error = ""
    @State private var confirm = false
    private var endpoint:String { "/admin/platform/masters/"+id+"/service-tags" }

    var body: some View {
        Form {
            if busy { ProgressView() }
            if !message.isEmpty { Text(message).foregroundStyle(Color("Jade")) }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            if loaded {
                ForEach(names.indices,id:\.self) { i in
                    let code = names[i].firstText("code","serviceCode")
                    let label = names[i].firstText("name","serviceName","code")
                    Toggle(label,isOn:Binding(get:{ selected.contains(code) },set:{ enabled in
                        if enabled { selected.insert(code) } else { selected.remove(code) }
                    }))
                    if selected.contains(code) {
                        TextField(L10n.text("服务价格"),text:Binding(get:{prices[code] ?? ""},set:{prices[code]=$0}))
                    }
                }
                Button(L10n.text("保存服务标签")) { confirm = true }.managementTab(selected:true)
            }
        }
        .disabled(busy)
        .formStyle(.grouped)
        .navigationTitle(L10n.text("服务与定价"))
        .task {
            busy = true
            defer { busy = false }
            do {
                let catalog = try await session.object("GET","/service-types")
                let current = try await session.object("GET",endpoint)
                names = catalog["list"] as? [AdminRecord] ?? []
                for row in current["list"] as? [AdminRecord] ?? [] {
                    let code = row.firstText("serviceCode")
                    if row.firstText("status") != "disabled" { selected.insert(code) }
                    prices[code] = row.firstText("price")
                }
                loaded = !names.isEmpty
                if !loaded { error = L10n.text("服务目录暂时不可用") }
            } catch { self.error = error.localizedDescription }
        }
        .confirmationDialog(L10n.text("将按本次选择覆盖服务配置，确认保存？"),isPresented:$confirm,titleVisibility:.visible) {
            Button(L10n.text("保存")) { Task { await save() } }
        }
    }

    private func save() async {
        busy = true
        message = ""
        error = ""
        defer { busy = false }
        do {
            let tags: [AdminRecord] = try selected.sorted().map { code in
                guard let price = Double(prices[code] ?? ""), price.isFinite, price >= 0 else { throw AdminIssue("请填写每项服务的有效价格") }
                return ["serviceCode":code,"price":price]
            }
            _ = try await session.request("PUT",endpoint,body:["tags":tags])
            message = L10n.text("已保存")
        } catch { self.error = error.localizedDescription }
    }
}
