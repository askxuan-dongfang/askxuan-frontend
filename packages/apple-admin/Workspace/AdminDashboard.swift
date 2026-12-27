import SwiftUI
import Charts

struct AdminDashboard: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var summary = AdminRecord()
    @State private var pending: [String:Int] = [:]
    @State private var busy = false
    @State private var failure = ""

    private var temple: Bool { session.role == .temple }
    private var tasks: [(String,String,String,String)] {
        let all = temple ? [
            ("/bookings","待确认预约","calendar.badge.clock","/admin/bookings"),
            ("/blessing-tasks","待分配加持","sun.horizon","/admin/temples/blessing-tasks"),
            ("/exceptions","异常跟进","exclamationmark.triangle","/admin/temples/exceptions")
        ] : [
            ("/temple/review","寺院入驻审核","building.columns","/admin/platform/temples/audits"),
            ("/master/review","师傅资质审核","person.badge.clock","/admin/platform/masters/audits"),
            ("/audit/comment","内容审核","text.badge.checkmark","/admin/audit/queue"),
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
                if !tasks.isEmpty {
                    Text(L10n.text("待办事项")).font(.headline)
                    VStack(spacing: 0) {
                        ForEach(tasks, id: \.0) { path, title, symbol, _ in
                            Button { navigation.show(path) } label: {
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
                if !summary.isEmpty {
                    Text(L10n.lookup(temple ? "经营统计" : "经营概览")).font(.headline)
                    MetricsView(record:summary)
                }
                if !failure.isEmpty {
                    Label(failure,systemImage:"wifi.exclamationmark").foregroundStyle(.secondary).font(.callout)
                    Button(L10n.text("重新加载")) { Task { await load() } }.disabled(busy)
                }
            }
            .foregroundStyle(Color("Ink")).padding(20).frame(maxWidth:1000)
        }
        .refreshable { await load() }
        .task(id:navigation.revision) { await load() }
    }

    private func load() async {
        busy = true
        failure = ""
        defer { busy = false }
        for (path,_,_,endpoint) in tasks {
            var query = ["page":"1","size":"1"]
            if temple { query["templeId"] = session.templeID }
            if path != "/exceptions" { query["status"] = path == "/blessing-tasks" ? "dispatched" : "pending" }
            do {
                let data = try await session.object("GET",endpoint,query:query)
                if Task.isCancelled { return }
                pending[path] = data["total"] as? Int
            } catch {
                if Task.isCancelled { return }
                pending[path] = nil
                failure = error.localizedDescription
            }
        }
        if session.canOpen(temple ? "/report" : "/finance/overview") {
            do {
                summary = try await session.object("GET", temple ? "/admin/bookings/report" : "/admin/finance/overview",
                                                   query:temple ? ["templeId":session.templeID] : [:])
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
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
