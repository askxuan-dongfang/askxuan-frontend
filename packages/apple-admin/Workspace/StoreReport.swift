import SwiftUI
import Charts
import UniformTypeIdentifiers

struct StoreReport: View {
    @ObservedObject var session:AdminSession
    let path:String
    @EnvironmentObject private var navigation:AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var report:AdminRecord = [:]
    @State private var extra:AdminRecord = [:]
    @State private var recent = [AdminRecord]()
    @State private var errors = [String]()
    @State private var loading = false
    @State private var from = Date(timeIntervalSinceNow:-29*86400)
    @State private var to = Date()
    @State private var volume = false
    @State private var exporting = false
    @State private var export = AdminExport(data:Data())
    @State private var reload = 0
    private var dashboard:Bool { path != "/commerce/reports" }
    private var activity:[AdminRecord] { report["trend"] as? [AdminRecord] ?? [] }
    private var top:[AdminRecord] { report["topProducts"] as? [AdminRecord] ?? [] }
    private var dates:[String:String] {
        let f=PromotionChoice.dateParser()
        f.dateFormat="yyyy-MM-dd"
        return ["startTime":f.string(from:from),"endTime":f.string(from:to)]
    }
    private let tasks=[("pendingShip","待发货","/commerce/orders"),("pendingReview","手串待审核","/commerce/diy-orders"),
                       ("pendingCount","积分待发货","/commerce/points-orders"),("productCount","商品","/commerce/products")]
    private func number(_ key:String) -> String {
        AdminDisplay.value(report[key] ?? extra[key],key)
    }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                if !dashboard {
                    HStack {
                        DatePicker(L10n.text("起始日期"),selection:$from,in:...to,displayedComponents:.date).labelsHidden()
                        Text("–").foregroundStyle(.secondary)
                        DatePicker(L10n.text("结束日期"),selection:$to,in:from...,displayedComponents:.date).labelsHidden()
                        Spacer()
                        Button {
                            export=AdminExport(rows:activity)
                            exporting=true
                        } label: { Label(L10n.text("导出"),systemImage:"square.and.arrow.up").labelStyle(.iconOnly) }
                        .disabled(activity.isEmpty || loading)
                    }
                    .environment(\.timeZone,TimeZone(identifier:"Asia/Shanghai")!)
                }
                if !errors.isEmpty {
                    ForEach(errors.indices,id:\.self) { Text(errors[$0]).foregroundStyle(.red) }
                    Button(L10n.text("重新加载")) { reload += 1 }
                }
                if loading { ProgressView() }
                if dashboard {
                    Text(L10n.text("待办事项")).font(.headline)
                    LazyVGrid(columns:[.init(.adaptive(minimum:150),spacing:14,alignment:.leading)],spacing:12) {
                        ForEach(tasks,id:\.0) { key,label,route in
                            if session.canOpen(route) {
                                Button {
                                    switch key {
                                    case "pendingShip": navigation.filter("paid",at:route)
                                    case "pendingReview": navigation.filter("pending_review",at:route)
                                    case "pendingCount": navigation.filter("pending",at:route)
                                    default: navigation.show(route)
                                    }
                                } label: {
                                    VStack(alignment:.leading,spacing:6) {
                                        Label(L10n.lookup(label),systemImage:"chevron.forward").font(.callout)
                                        Text(number(key).isEmpty ? "—" : number(key))
                                            .font(.title2.weight(.semibold)).monospacedDigit().contentTransition(reduced ? .identity : .numericText())
                                    }.frame(maxWidth:.infinity,alignment:.leading).padding(14)
                                        .background(Color("Jade").opacity(0.08),in:RoundedRectangle(cornerRadius:16))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                if !report.isEmpty {
                    HStack {
                        Text(L10n.text("经营概览")).font(.headline)
                        Spacer()
                        if dashboard && session.canOpen("/commerce/reports") {
                            Button(L10n.text("数据报表")) { navigation.show("/commerce/reports") }.managementTab(selected:false).foregroundStyle(Color("Jade"))
                        }
                    }
                    MetricsView(record:report.filter { ["totalSales","totalOrders","avgOrderValue","refundRate","todaySales","todayOrders"].contains($0.key) })
                }
                if !activity.isEmpty {
                    Picker(L10n.text("趋势"),selection:$volume) {
                        Text(L10n.text("销售额")).tag(false)
                        Text(L10n.text("订单数")).tag(true)
                    }.pickerStyle(.segmented).labelsHidden()
                    Chart(Array(activity.enumerated()),id:\.offset) { _,day in
                        let date=day.firstText("date")
                        let metric=(day[volume ? "orders":"sales"] as? NSNumber)?.doubleValue ?? 0
                        BarMark(x:.value("日期",date),y:.value("数值",metric))
                            .foregroundStyle(Color("Jade").gradient).cornerRadius(4)
                            .accessibilityLabel(date).accessibilityValue(String(metric))
                    }.chartXAxis { AxisMarks(values:.automatic(desiredCount:5)) }
                    .frame(height:194).animation(reduced ? nil:.snappy,value:volume)
                }
                if !top.isEmpty {
                    Text(L10n.text("热销商品")).font(.headline)
                    ForEach(top.indices,id:\.self) { index in
                        let item=top[index]
                        HStack {
                            Text(String(index+1)).monospacedDigit().foregroundStyle(.secondary)
                            Text(item.firstText("productName"))
                            Spacer()
                            VStack(alignment:.trailing) {
                                Text(AdminDisplay.value(item["sales"],"totalSales"))
                                Text(L10n.text("\(item.firstText("orderCount")) 单")).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Divider()
                    }
                }
                if dashboard && !recent.isEmpty {
                    Text(L10n.text("最近订单")).font(.headline)
                    ForEach(recent,id:\.identifier) { row in
                        NavigationLink(value:"/commerce/orders/"+row.identifier) { EntryRow(record:row) }.buttonStyle(.plain)
                        Divider()
                    }
                }
            }.frame(maxWidth:1000,alignment:.leading).padding(20).frame(maxWidth:.infinity)
        }.refreshable { await load() }
        .task(id:[String(navigation.revision),String(reload),dates["startTime"]!,dates["endTime"]!]) { await load() }
        .fileExporter(isPresented:$exporting,document:export,contentType:.commaSeparatedText,defaultFilename:"商城销售趋势.csv") { result in
            if case .failure(let e)=result { errors.append(e.localizedDescription) }
        }
    }

    private func load() async {
        loading=true
        defer { if !Task.isCancelled { loading=false } }
        errors=[]
        if session.can("platform.orders.read") {
            do {
                var source=try await session.object("GET","/admin/orders/report",query:dashboard ? [:]:dates)
                try Task.checkCancellation()
                let n=(source["totalOrders"] as? NSNumber)?.doubleValue ?? 0
                let sales=(source["totalSales"] as? NSNumber)?.doubleValue ?? 0
                source["avgOrderValue"]=n > 0 ? sales/n : 0
                report=source
            } catch { if !Task.isCancelled { report=[:]; errors.append(error.localizedDescription) } }
        }
        if !dashboard { return }
        let tasks:[(String,String,String,[String:String])] = [
            ("orders","recent","/admin/orders",["page":"1","size":"5"]),
            ("products","productCount","/admin/products",["page":"1","size":"1"]),
            ("diy","pendingReview","/admin/diy/orders",["page":"1","size":"1","status":"pending_review"]),
            ("points","pendingCount","/admin/points/report",[:])]
        for (scope,key,endpoint,query) in tasks where session.can("platform."+scope+".read") {
            if Task.isCancelled { return }
            do {
                let data=try await session.object("GET",endpoint,query:query)
                try Task.checkCancellation()
                if key=="recent" { recent=data["list"] as? [AdminRecord] ?? [] }
                else { extra[key]=data[key] ?? data["total"] }
            } catch {
                if Task.isCancelled { return }
                if key=="recent" { recent=[] } else { extra[key]=nil }
                errors.append(AdminDisplay.label(key)+" · "+error.localizedDescription)
            }
        }
    }
}

struct LogisticsDesk:View {
    @ObservedObject var session:AdminSession
    @State private var tab=0
    @State private var tracking=""
    @State private var record:AdminRecord=[:]
    @State private var error=""
    @State private var loading=false
    @State private var submitted=""
    let initial:[String:String]
    init(session:AdminSession,initial:[String:String] = [:]) {
        self.session = session
        self.initial = initial
        _tab = State(initialValue: ["freight":1,"tracking":2][initial["tab"] ?? ""] ?? 0)
        _tracking = State(initialValue:initial["trackingNo"] ?? "")
    }
    var body:some View {
        let sections=OperationsCatalog.sections("/commerce/logistics",templeID:"")
        VStack(spacing:0) {
            Picker(L10n.text("物流管理"),selection:$tab) {
                Text(L10n.text("快递公司")).tag(0)
                Text(L10n.text("运费模板")).tag(1)
                Text(L10n.text("物流追踪")).tag(2)
            }.pickerStyle(.segmented).labelsHidden().padding(.horizontal,16).padding(.vertical,8)
            if tab < sections.count {
                DataPanel(session:session,resource:sections[tab],initial:initial).id(tab)
            } else {
                Form {
                    Section {
                        TextField(L10n.text("运单号"),text:$tracking)
                            .autocorrectionDisabled().onSubmit { query() }
                        Button(L10n.text("查询物流")) { query() }.disabled(loading || tracking.isEmpty)
                        if loading { ProgressView() }
                        if !error.isEmpty { Text(error).foregroundStyle(.red) }
                    }
                    if !record.isEmpty {
                        Section(submitted) { RecordFields(data:record) }
                    }
                }.formStyle(.grouped).scrollContentBackground(.hidden)
            }
        }
    }

    private func query() {
        let text=tracking.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !loading,!text.isEmpty,let code=text.addingPercentEncoding(withAllowedCharacters:.alphanumerics) else { return }
        loading=true;submitted=text;record=[:];error=""
        Task {
            defer { loading=false }
            do { record=try await session.object("GET","/admin/logistics/tracks/"+code) }
            catch { self.error=error.localizedDescription }
        }
    }
}
