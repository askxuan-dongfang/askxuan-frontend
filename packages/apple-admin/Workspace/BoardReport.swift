import SwiftUI
import Charts

enum BoardMetrics {
    static let periods = [7,30]
    static let actions = ["request":"提交咨询或预约","fulfilled":"预约履约完成","paid":"有效付款","ask":"收到 AI 回复","participate":"参与活动或兑换"]
    static func days(_ trend:[AdminRecord], from start:String) -> [AdminRecord] {
        guard !start.isEmpty else { return [] }
        return trend.filter { $0.firstText("date") >= start }
    }
    static func mean(_ rows:[AdminRecord], key:String) -> String {
        guard !rows.isEmpty else { return "—" }
        let total=rows.reduce(0) { $0 + ($1[key] as? Int ?? 0) }
        return String(format:"%.1f",locale:Locale(identifier:"en_US_POSIX"),Double(total)/Double(rows.count))
    }
    static func rate(_ row:AdminRecord) -> String {
        guard let denominator=row["total"] as? Int, denominator>0, let matched=row["matched"] as? Int else { return "—" }
        let fraction=Double(matched)/Double(denominator)
        return fraction.formatted(.percent.precision(.fractionLength(1))) + "（\(matched)／\(denominator)）"
    }
    static func duration(_ value:Any?) -> String {
        guard let ms=value as? NSNumber else {return "—"}
        let seconds=Int((ms.doubleValue/1000).rounded())
        return seconds < 60 ? String(seconds) + L10n.text(" 秒") : String(format:"%d:%02d", seconds/60,seconds%60)
    }
}

struct BoardReport: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var days = 7
    @State private var selectedDate:String?
    @State private var source = ""
    @State private var report = AdminRecord()
    @State private var loading = false
    @State private var error = ""
    @State private var exporting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var boards: [AdminRecord] { report["boards"] as? [AdminRecord] ?? [] }
    private var coverage:String {report.firstText("coverageStart")}
    private var trend:[AdminRecord] {BoardMetrics.days(report["trend"] as? [AdminRecord] ?? [],from:coverage)}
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
                        ForEach(BoardMetrics.periods,id:\.self) { d in Text(L10n.text("近 \(d) 天")).tag(d) }
                    }.labelsHidden().fixedSize()
                }
                if loading { ProgressView() }
                if !error.isEmpty {
                    Text(error).foregroundStyle(.red)
                    Button(L10n.text("重试")) { Task { await load() } }
                }
                if !coverage.isEmpty {
                    Text(L10n.text("观测起始日") + " · " + coverage + " · " + L10n.text("北京时间")).font(.caption).foregroundStyle(.secondary)
                    if let usage = report["usage"] as? AdminRecord { MetricsView(record:usage).padding(.vertical,10) }
                    if !trend.isEmpty { activityChart }
                    window("复访首访日期","revisit")
                    window("复购首购日期","purchase")
                } else if !loading && error.isEmpty {
                    Text(L10n.text("等待信众端产生访问记录")).foregroundStyle(.secondary)
                }
            }
            ForEach(boards.indices,id:\.self) { index in
                let item = boards[index]
                Section(AdminDisplay.value(item["board"],"board")) {
                    boardUsage(item)
                    ForEach(["entry","revisit","repurchase","campaignRepeat","askAgain"],id:\.self) { key in
                        if let rate = item[key] as? AdminRecord, let total = rate["total"] as? Int, let matched = rate["matched"] as? Int {
                            let ratio = total > 0 ? Double(matched)/Double(total) : 0
                            VStack(spacing:6) {
                                HStack {
                                    Text(AdminDisplay.label(key))
                                    Spacer()
                                    Text(BoardMetrics.rate(rate))
                                        .monospacedDigit()
                                }
                                ProgressView(value:min(1,ratio))
                            }.padding(.vertical,5)
                        }
                    }
                    sources(item)
                    if let funnel = item["funnel"] as? [AdminRecord], !funnel.isEmpty {
                        Chart(funnel.indices,id:\.self) { i in
                            BarMark(x:.value("用户数",funnel[i]["users"] as? Int ?? 0),
                                    y:.value("操作",AdminDisplay.label(funnel[i].firstText("action"))))
                            .foregroundStyle(Color("Jade").gradient).cornerRadius(4)
                        }.frame(height:CGFloat(funnel.count)*30+34)
                        ForEach(funnel.indices.dropFirst(),id:\.self) { i in
                            let total = funnel[i-1]["users"] as? Int ?? 0
                            let count = funnel[i]["users"] as? Int ?? 0
                            LabeledContent(AdminDisplay.label(funnel[i].firstText("action")),
                                           value:BoardMetrics.rate(["matched":count,"total":total]))
                                .font(.footnote).monospacedDigit()
                        }
                    }
                }
            }
            businessSummary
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

    private var activityChart:some View {
        let rows = trend
        return VStack(alignment:.leading,spacing:8) {
            Text(L10n.text("全站日活趋势")).font(.headline)
            Chart(rows.indices,id:\.self) { i in
                let day = rows[i].firstText("date")
                ForEach(["users","visitors"],id:\.self) { field in
                    LineMark(x:.value("日期",day),y:.value("人数",rows[i][field] as? Int ?? 0))
                        .foregroundStyle(by:.value("类型",L10n.lookup(field == "users" ? "账号":"游客")))
                        .symbol(by:.value("类型",L10n.lookup(field == "users" ? "账号":"游客")))
                }
                if let selectedDate,selectedDate == day {
                    RuleMark(x:.value("选中日期",day)).foregroundStyle(.secondary)
                }
            }
            .chartXSelection(value:$selectedDate)
            .chartXAxis {
                AxisMarks(values:rows.indices.filter {$0 % max(1,(rows.count+3)/4)==0}.map {rows[$0].firstText("date")}) { value in
                    AxisValueLabel { Text(String((value.as(String.self) ?? "").suffix(5))) }
                }
            }.frame(height:210)
            if let row=rows.first(where:{ $0.firstText("date")==selectedDate }) ?? rows.last {
                Text(row.firstText("date") + " · " + L10n.text("账号") + " " + row.firstText("users") +
                     " · " + L10n.text("游客") + " " + row.firstText("visitors"))
                    .monospacedDigit().font(.footnote)
            }
        }
    }

    @ViewBuilder private func window(_ label:String,_ key:String) -> some View {
        let from = report.firstText(key+"From")
        let to = report.firstText(key+"To")
        if !from.isEmpty && !to.isEmpty {
            LabeledContent(L10n.lookup(label),value:from + " – " + to).font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func boardUsage(_ row:AdminRecord) -> some View {
        if let usage=row["usage"] as? AdminRecord,!coverage.isEmpty {
            let samples=BoardMetrics.days(row["trend"] as? [AdminRecord] ?? [], from:coverage)
            LabeledContent(L10n.text("日均活跃（账号／游客）"),
                           value:BoardMetrics.mean(samples,key:"users") + " / " + BoardMetrics.mean(samples,key:"visitors"))
            MetricsView(record:usage)
        }
        MetricsView(record:row.filter{ ["visits","keyUsers","dwellSamples"].contains($0.key) })
        LabeledContent(L10n.text("典型停留"),value:BoardMetrics.duration(row["dwellMs"]))
        if row["aiLatencyMs"] is NSNumber {
            LabeledContent(L10n.text("AI 响应时间"),value:BoardMetrics.duration(row["aiLatencyMs"]))
        }
    }

    @ViewBuilder private func sources(_ item:AdminRecord) -> some View {
        if let rows=item["placements"] as? [AdminRecord], !rows.isEmpty {
            DisclosureGroup(L10n.text("入口点击率")) {
                ForEach(rows.indices,id:\.self) { index in
                    let code=rows[index].firstText("placement")
                    let label=["home":"首页入口","banner":"首页横幅","navigation":"主导航"][code] ?? code
                    LabeledContent(L10n.lookup(label),value:BoardMetrics.rate(rows[index])).monospacedDigit()
                }
            }
        }
    }

    @ViewBuilder private var businessSummary:some View {
        if let group=report["business"] as? AdminRecord {
            Section(L10n.text("近 90 天业务记录（全端）")) {
                Text(group.firstText("from") + " – " + group.firstText("to")).font(.caption).foregroundStyle(.secondary)
                ForEach(["wish","diy","shop","ai","points"],id:\.self) { board in
                    let actions=["wish":["request","fulfilled","paid"],"ai":["ask","paid"],"points":["participate"]][board] ?? ["paid"]
                    DisclosureGroup(AdminDisplay.value(board,"board")) {
                        ForEach(actions,id:\.self) { action in
                            let row=business.first { $0.firstText("action")==action && $0.firstText("board")==board }
                            let users=row?["users"] as? Int ?? 0
                            let records=row?["records"] as? Int ?? 0
                            LabeledContent(L10n.lookup(BoardMetrics.actions[action] ?? action),value:L10n.text("\(users) 人 · \(records) 条"))
                                .monospacedDigit()
                        }
                    }
                }
                Button { exporting=true } label: {Label(L10n.text("导出业务数据"),systemImage:"square.and.arrow.up")}
                    .disabled(loading || business.isEmpty)
            }
        }
    }

    private func load() async {
        selectedDate = nil
        report = [:]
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
