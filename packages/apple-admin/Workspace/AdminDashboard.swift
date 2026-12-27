import SwiftUI
import Charts

struct AdminDashboard: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var summary = AdminRecord()
    @State private var pending: [String:Int] = [:]
    @State private var busy = false
    @State private var failures: [String] = []
    @State private var totals: [String:Int] = [:]
    @State private var audit = AdminRecord()
    private let directory = [("/temple/list","寺院资料","/admin/platform/temples"), ("/master/list","法师资料","/admin/platform/masters"), ("/user/list","注册用户","/admin/users")]

    private var temple: Bool { session.role == .temple }
    private var tasks: [(String,String,String,String)] {
        let all = temple ? [
            ("/bookings","待确认预约","calendar.badge.clock","/admin/bookings"),
            ("/blessing-tasks","待分配加持","sun.horizon","/admin/temples/blessing-tasks"),
            ("/exceptions","异常跟进","exclamationmark.triangle","/admin/temples/exceptions")
        ] : [
            ("/temple/review","寺院入驻审核","building.columns","/admin/platform/temples/audits"),
            ("/master/review","师傅资质审核","person.badge.clock","/admin/platform/masters/audits"),
            ("/audit/comment","广场评论审核","text.badge.checkmark","/admin/platform/community/comments"),
            ("/audit/report","举报处理","flag","/admin/audit/reports"),
            ("/finance/reconcile","提现审核","creditcard","/admin/finance/withdrawals")
        ]
        return all.filter { session.canOpen($0.0) }
    }
    private var shortcuts: [AdminMenuItem] {
        let priority = temple ? ["/fulfillment","/schedules","/masters","/services","/reviews","/report","/wallet","/masters/accounts"] :
            ["/ai","/temple/list","/master/list","/user/list","/commerce/orders","/marketing/garden","/finance/overview","/dashboard/boards"]
        let all = session.groups.flatMap(\.items).filter { $0.path != "/dashboard" }
        let links = priority.compactMap { path in all.first { $0.path == path } }
        return links.isEmpty ? Array(all.prefix(8)) : links
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Image("Brand").resizable().scaledToFit().frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(temple ? session.organization : L10n.text("今日工作台"))
                            .font(.custom("AskXuanSerif-Semibold",size:22,relativeTo:.title2))
                        Text(Date.now, format: .dateTime.month().day().weekday(.wide))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if busy { ProgressView().controlSize(.small) }
                }
                Rectangle().fill(Color("Jade")).frame(height: 2)
                if !temple { overview }
                if !tasks.isEmpty {
                    Text(L10n.text("待办事项")).font(.headline)
                    VStack(spacing: 0) {
                        ForEach(tasks, id: \.0) { path, title, symbol, _ in
                            Button { navigation.filter(path == "/blessing-tasks" ? "dispatched":"pending", at:path) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: symbol).frame(width: 24).foregroundStyle(Color("Jade"))
                                    Text(L10n.lookup(title)).multilineTextAlignment(.leading)
                                    Spacer()
                                    Text(pending[path].map(String.init) ?? "—")
                                        .font(.headline).monospacedDigit().foregroundStyle(Color("Jade"))
                                        .contentTransition(reduceMotion ? .identity : .numericText())
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(minHeight: 52).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Divider()
                        }
                    }
                }
                if !shortcuts.isEmpty {
                    Text(L10n.text("常用入口")).font(.headline)
                    LazyVGrid(columns: [.init(.adaptive(minimum: 144),spacing: 18,alignment:.leading)],spacing:12) {
                        ForEach(shortcuts) { link in
                            Button { navigation.show(link.path) } label: {
                                Label(L10n.lookup(link.title), systemImage: link.glyph)
                                    .frame(maxWidth:.infinity,minHeight:44,alignment:.leading)
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                if temple && !summary.isEmpty {
                    Text(L10n.lookup(temple ? "经营统计" : "经营概览")).font(.headline)
                    MetricsView(record:summary)
                }
                if !temple {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:280),spacing:24,alignment:.top)],spacing:22) {
                        if !summary.isEmpty { DashboardChart(record:summary, income:true) }
                        if !audit.isEmpty { DashboardChart(record:audit, income:false) }
                    }
                }
                if !failures.isEmpty {
                    Label(L10n.text("部分指标加载失败"),systemImage:"wifi.exclamationmark").foregroundStyle(.secondary).font(.callout)
                    ForEach(failures,id:\.self) { Text($0).font(.callout).foregroundStyle(.secondary) }
                    Button(L10n.text("重新加载")) { Task { await load() } }.disabled(busy)
                }
            }
            .foregroundStyle(Color("Ink")).padding(20).frame(maxWidth:1000)
        }
        .refreshable { await load() }
        .task(id:navigation.revision) { await load() }
    }

    private var overview: some View {
        VStack(alignment:.leading,spacing:14) {
            if !summary.isEmpty {
                MetricsView(record:summary.filter { ["totalIncome","commissionIncome"].contains($0.key) })
            }
            LazyVGrid(columns:[GridItem(.adaptive(minimum:120),spacing:10)],spacing:10) {
                ForEach(directory,id:\.0) { path,title,_ in
                    if session.canOpen(path) {
                        Button { navigation.show(path) } label: {
                            count(title, totals[path])
                        }.buttonStyle(.plain)
                    }
                }
                if session.can("super.onboarding") {
                    count("待审核数",audit["pendingCount"] as? Int)
                }
            }
        }.animation(reduceMotion ? nil : .easeOut(duration:0.18),value:totals)
    }

    private func count(_ title:String,_ value:Int?) -> some View {
        VStack(alignment:.leading,spacing:5) {
            Text(L10n.lookup(title)).font(.callout).foregroundStyle(.secondary)
            Text(value.map(String.init) ?? "—").font(.title2.weight(.semibold))
                .monospacedDigit().contentTransition(reduceMotion ? .identity : .numericText())
        }.frame(maxWidth:.infinity,alignment:.leading).padding(12)
            .background(Color("Jade").opacity(0.07),in:RoundedRectangle(cornerRadius:14))
            .accessibilityElement(children:.combine)
    }

    private func load() async {
        busy = true
        failures = []
        defer { if !Task.isCancelled { busy = false } }
        func read(_ label:String,_ path:String,_ query:[String:String] = [:]) async -> AdminRecord {
            guard !Task.isCancelled else { return [:] }
            do {
                let row = try await session.object("GET",path,query:query)
                try Task.checkCancellation()
                return row
            } catch {
                if !Task.isCancelled { failures.append(L10n.lookup(label) + " · " + error.localizedDescription) }
                return [:]
            }
        }
        if session.canOpen(temple ? "/report" : "/finance/overview") {
            let value = await read("财务概览",temple ? "/admin/bookings/report":"/admin/finance/overview",
                                   temple ? ["templeId":session.templeID]:[:])
            guard !Task.isCancelled else { return }
            summary = value
        }
        if !temple && session.can("super.onboarding") {
            let value = await read("审核统计","/admin/audit/statistics")
            guard !Task.isCancelled else { return }
            audit = value
        }
        if !temple {
            for (path,label,endpoint) in directory where session.canOpen(path) {
                let data = await read(label,endpoint,["page":"1","size":"1"])
                guard !Task.isCancelled else { return }
                totals[path] = data["total"] as? Int
            }
        }
        for (path,label,_,endpoint) in tasks {
            if path == "/finance/reconcile", let count = summary["pendingWithdraw"] as? Int {
                pending[path] = count
                continue
            }
            var query = ["page":"1","size":"1"]
            if temple { query["templeId"] = session.templeID }
            if path != "/exceptions" { query["status"] = path == "/blessing-tasks" ? "dispatched" : "pending" }
            let data = await read(label,endpoint,query)
            guard !Task.isCancelled else { return }
            pending[path] = data["total"] as? Int
        }
    }
}

private struct DashboardChart: View {
    let record: AdminRecord
    let income: Bool
    private struct Datum: Identifiable {
        let id, title, text: String
        let value: Double
        let color: Color
    }

    private var values: [Datum] {
        let series = income ? [("templeIncome","寺院结算"),("masterIncome","法师结算"),("shopIncome","商城结算"),("commissionIncome","平台抽成")] :
            [("pendingCount","待审核"),("approvedCount","已通过"),("rejectedCount","已驳回")]
        let colors: [Color] = income ? [Color("Jade"),.orange,.blue,.purple] : [.orange,Color("Jade"),.red]
        return series.enumerated().compactMap { index,pair in
            guard let number = record[pair.0] as? NSNumber else { return nil }
            return Datum(id:pair.0,title:L10n.lookup(pair.1),text:AdminDisplay.value(number,pair.0),
                         value:number.doubleValue,color:colors[index])
        }
    }

    var body: some View {
        let rows = values
        VStack(alignment:.leading,spacing:12) {
            Text(L10n.lookup(income ? "结算明细":"审核队列状态")).font(.headline)
            if rows.contains(where: { $0.value > 0 }) {
                Chart(rows) { item in
                    if income {
                        SectorMark(angle:.value(item.title,max(0,item.value)),innerRadius:.ratio(0.62),angularInset:1.5)
                            .foregroundStyle(item.color).accessibilityLabel(item.title).accessibilityValue(item.text)
                    } else {
                        BarMark(x:.value(L10n.text("状态"),item.title),y:.value(L10n.text("数量"),item.value))
                            .cornerRadius(5).foregroundStyle(item.color)
                            .accessibilityLabel(item.title).accessibilityValue(item.text)
                    }
                }.frame(height:180)
            } else {
                Text(L10n.text("暂无数据")).foregroundStyle(.secondary)
            }
            ForEach(rows) { item in
                HStack {
                    Circle().fill(item.color).frame(width:8,height:8)
                    LabeledContent(item.title,value:item.text).monospacedDigit()
                }.font(.callout)
            }
        }
    }
}

struct MetricsView: View {
    let record: AdminRecord
    private var keys: [String] {
        record.keys.filter { record[$0] is NSNumber && !["id","page","size","version","revision","pageSize","hasMore"].contains($0) }.sorted()
    }
    private var trend: [AdminRecord] {
        (record["trend"] ?? record["salesTrend"] ?? record["daily"]) as? [AdminRecord] ?? []
    }
    var body: some View {
        if !keys.isEmpty {
            LazyVGrid(columns:[.init(.adaptive(minimum:130),spacing:18,alignment:.leading)],spacing:15) {
                ForEach(keys,id:\.self) { key in
                    VStack(alignment:.leading,spacing:5) {
                        Text(AdminDisplay.label(key)).foregroundStyle(.secondary).font(.caption)
                        Text(AdminDisplay.value(record[key],key)).font(.title3.weight(.semibold)).monospacedDigit()
                            .minimumScaleFactor(0.65).lineLimit(1).foregroundStyle(Color("Jade"))
                    }
                }
            }
        }
        if !trend.isEmpty, let first = trend.first,
           let key = ["amount","sales","income","orders","count","totalAmount","visits","revenue","users","visitors"].first(where: { first[$0] is NSNumber }) {
            Chart(Array(trend.enumerated()),id:\.offset) { index,row in
                let date = row.firstText("date","day","month")
                let x = date.isEmpty ? "\(index+1)" : date
                let y = (row[key] as? NSNumber)?.doubleValue ?? 0
                BarMark(x:.value("日期",x),y:.value(AdminDisplay.label(key),y))
                    .foregroundStyle(Color("Jade").gradient).cornerRadius(3)
            }.frame(height: 180)
        }
    }
}
