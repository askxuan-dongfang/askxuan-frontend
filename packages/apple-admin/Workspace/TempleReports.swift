import SwiftUI
import Charts
import UniformTypeIdentifiers

private struct TempleLedgerPicker: View {
    @Binding var mode: String
    var body: some View {
        Picker(L10n.text("账本"), selection: $mode) {
            Text(L10n.text("原有账面记录")).tag("accounting_only")
            Text(L10n.text("模拟余额结算")).tag("demo")
        }.pickerStyle(.segmented)
        Text(L10n.lookup(mode == "demo"
            ? "仅展示测试余额订单的寺院份额，模拟提现不会发生真实转账。"
            : "仅统计本寺院结算份额，不含法师个人收入。账面已结算不代表银行到账。"))
            .font(.callout).foregroundStyle(.secondary)
    }
}

struct TempleWallet: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var mode = "accounting_only"
    @State private var withdrawals = false
    @State private var page = 1
    @State private var data: AdminRecord = [:]
    @State private var candidate: AdminRecord?
    @State private var busy = false
    @State private var paying = false
    @State private var error = ""
    @State private var notice = ""
    private var rows: [AdminRecord] { data[withdrawals ? "withdrawals" : "settlements"] as? [AdminRecord] ?? [] }
    private var total: Int { data[withdrawals ? "withdrawalTotal" : "total"] as? Int ?? 0 }
    private var query: [String:String] { ["page":String(page),"mode":mode] }
    init(session:AdminSession, initial:[String:String] = [:]) {
        self.session = session
        _mode = State(initialValue: initial["mode"] == "demo" ? "demo":"accounting_only")
        _withdrawals = State(initialValue: initial["tab"] == "withdrawals")
        _page = State(initialValue: Int(initial["page"] ?? "") ?? 1)
    }
    private let withdrawalStatus = ["pending":"待审核","approved":"审核通过","processing":"模拟处理中",
                                    "success":"模拟完成","failed":"模拟失败","rejected":"审核拒绝"]

    var body: some View {
        Form {
            Section {
                TempleLedgerPicker(mode: $mode)
                if let summary = data["summary"] as? AdminRecord {
                    ForEach(["pendingCents","confirmedCents","recordedPaidCents"],id: \.self) { key in
                        LabeledContent(AdminDisplay.label(key), value: AdminDisplay.value(summary[key],key))
                            .monospacedDigit().contentTransition(reduced ? .identity : .numericText())
                    }
                }
            }
            Section {
                Picker(L10n.text("记录类型"), selection: $withdrawals) {
                    Text(L10n.text("结算明细")).tag(false)
                    Text(L10n.text("历史提现")).tag(true)
                }.pickerStyle(.segmented)
                if withdrawals { Text(L10n.text("历史模拟提现仅供核对流程，不代表银行打款成功。")).font(.callout) }
                TempleFeedback(loading: busy || paying, notice: notice, error: error) { navigation.revision += 1 }
                if rows.isEmpty && !busy && error.isEmpty {
                    ContentUnavailableView(L10n.text("暂无记录"), systemImage: "tray")
                }
                ForEach(rows, id: \.identifier) { row in entry(row) }
                TemplePager(page: $page, total: total, size: data["pageSize"] as? Int ?? 20).disabled(busy)
            }
        }
        .formStyle(.grouped).scrollContentBackground(.hidden).disabled(paying)
        .onChange(of: mode) { _, _ in page = 1; candidate = nil; notice = "" }
        .onChange(of: withdrawals) { _, _ in page = 1; candidate = nil; notice = "" }
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: withdrawals)
        .task(id: [mode,String(page),String(navigation.revision)]) { await load() }
        .confirmationDialog(L10n.text("确认模拟提现？"),
                            isPresented: Binding(get: { candidate != nil }, set: { if !$0 { candidate = nil } }),
                            titleVisibility: .visible, presenting: candidate) { row in
            Button(L10n.text("确认模拟提现")) { Task { await simulate(row) } }
        } message: { row in
            Text(AdminDisplay.value(row["netCents"], "netCents") + " · " + L10n.text("不会发生真实转账。"))
        }
    }

    private func canSimulate(_ row: AdminRecord) -> Bool {
        !withdrawals && TempleContract.canSimulate(mode: mode, admin: session.roles.contains("temple_admin"), wallet: data, entry: row)
    }

    private func entry(_ row: AdminRecord) -> some View {
        let status = row.firstText("status")
        let labels = withdrawals ? withdrawalStatus : TempleReportData.statuses
        let field = withdrawals ? "amountCents" : "netCents"
        return DisclosureGroup {
            LabeledContent(L10n.text("编号"), value: row.firstText("number")).textSelection(.enabled)
            if !withdrawals {
                LabeledContent(L10n.text("寺院分配金额"), value: AdminDisplay.value(row["grossCents"],"grossCents"))
                LabeledContent(L10n.text("平台费用"), value: AdminDisplay.value(row["commissionCents"],"commissionCents"))
                let source = row.firstText("sourceNo")
                LabeledContent(L10n.text("来源单号"), value: source.isEmpty ? L10n.text("历史汇总结算") : source).textSelection(.enabled)
                let channel = row.firstText("channel")
                if !channel.isEmpty {
                    let labels = ["stripe":"Stripe","stripe_test":"Stripe 测试","demo_balance":"模拟余额","mock":"模拟收支"]
                    LabeledContent(L10n.text("支付渠道"), value: L10n.lookup(labels[channel] ?? channel))
                }
                if !row.firstText("paymentStatus").isEmpty {
                    LabeledContent(L10n.text("支付状态"), value: AdminDisplay.value(row["paymentStatus"],"paymentStatus"))
                }
                let refund = row.firstText("refundStatus")
                if !refund.isEmpty {
                    let states = ["pending":"待处理","processing":"退款处理中","success":"退款完成","failed":"退款失败"]
                    LabeledContent(L10n.text("退款状态"), value: L10n.lookup(states[refund] ?? refund))
                }
                if row.firstText("sourceType") == "booking", !source.isEmpty, session.canOpen("/bookings/" + source) {
                    NavigationLink(L10n.text("查看预约"), value: "/bookings/" + source)
                }
                if canSimulate(row) {
                    Button(L10n.text("模拟提现")) { candidate = row }.managementTab(selected: true)
                        .accessibilityIdentifier("temple.payout.demo")
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L10n.lookup(labels[status] ?? status))
                    Spacer()
                    Text(AdminDisplay.value(row[field],field)).monospacedDigit().font(.headline)
                }
                Text(row.firstText("createdAt")).font(.caption).foregroundStyle(.secondary)
            }.padding(.vertical, 5)
        }
    }

    private func load() async {
        let requested = query
        busy = true
        data = [:]
        error = ""
        defer { if !Task.isCancelled { busy = false } }
        do {
            let result = try await session.object("GET", TempleContract.ledger, query: requested)
            try Task.checkCancellation()
            guard requested == query else { return }
            guard result.firstText("recordMode") == mode,
                  result["settlements"] is [AdminRecord], result["withdrawals"] is [AdminRecord],
                  result["summary"] is AdminRecord else { throw AdminIssue("账本返回的数据不完整，请刷新") }
            data = result
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func simulate(_ entry: AdminRecord) async {
        guard !paying, canSimulate(entry), let id = entry["id"] as? Int else { return }
        paying = true
        defer { paying = false }
        do {
            let result = try await session.object("POST", TempleContract.ledger + "/simulate-payout", body:["settlementId":id])
            guard result.firstText("mode") == "demo", result.firstText("status") == "success" else {
                throw AdminIssue("模拟提现结果待核对，请刷新账本")
            }
            notice = "模拟提现已完成，未发生真实转账。"
            await load()
        } catch { self.error = error.localizedDescription; notice = "" }
    }
}

struct TempleReports: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var settlements = false
    @State private var mode = "accounting_only"
    @State private var customDates = false
    @State private var start = Calendar.current.date(byAdding: .day, value: -29, to: Date()) ?? Date()
    @State private var end = Date()
    @State private var data: TempleReportData?
    @State private var applied: [String:String] = [:]
    @State private var busy = false
    @State private var error = ""
    @State private var exporting = false
    @State private var export = AdminExport(data: Data())
    @State private var amountTrend = false
    @State private var selectedDate: String?
    init(session:AdminSession, initial:[String:String] = [:]) {
        self.session = session
        _settlements = State(initialValue: initial["tab"] == "settlements" && session.roles.contains("temple_admin"))
        _mode = State(initialValue: initial["mode"] == "demo" ? "demo":"accounting_only")
        if let from=initial["startTime"], let to=initial["endTime"], from<=to,
           let first=PromotionChoice.time(from),let last=PromotionChoice.time(to,end:true) {
            _customDates = State(initialValue:true)
            _start = State(initialValue:first)
            _end = State(initialValue:last)
        }
    }
    private var query: [String:String] {
        var result = settlements ? ["mode":mode] : ["templeId":session.templeID]
        if customDates {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd"
            f.timeZone = TimeZone(identifier:"Asia/Shanghai")
            result["startTime"] = f.string(from: start)
            result["endTime"] = f.string(from: end)
        }
        return result
    }

    var body: some View {
        Form {
            Section {
                Picker(L10n.text("统计类别"), selection: $settlements) {
                    Text(L10n.text("预约统计")).tag(false)
                    if session.roles.contains("temple_admin") { Text(L10n.text("结算统计")).tag(true) }
                }.pickerStyle(.segmented)
                if settlements { TempleLedgerPicker(mode: $mode) }
                else {
                    Text(L10n.text("按已支付且未取消预约的合同金额统计。用户实付和银行到账金额另行核对。"))
                        .font(.callout).foregroundStyle(.secondary)
                }
                Toggle(L10n.text("指定日期范围"), isOn: $customDates)
                if customDates {
                    DatePicker(L10n.text("起始日期"), selection: $start, in: ...end, displayedComponents: .date)
                    DatePicker(L10n.text("结束日期"), selection: $end, in: start..., displayedComponents: .date)
                }
                Button {
                    guard let data, applied == query else { return }
                    export = AdminExport(data: data.csv(organization: session.organization, query: applied))
                    exporting = true
                } label: {
                    Label(L10n.text("导出当前统计"), systemImage: "square.and.arrow.up")
                }.managementTab(selected: true).disabled(data == nil || applied != query || busy)
                TempleFeedback(loading: busy, error: error) { navigation.revision += 1 }
            }
            if let data, applied == query {
                if data.settlements { settlementReport(data) }
                else { bookingReport(data) }
            }
        }
        .environment(\.timeZone,TimeZone(identifier:"Asia/Shanghai")!)
        .formStyle(.grouped).scrollContentBackground(.hidden)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: customDates)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: amountTrend)
        .task(id: [String(navigation.revision),String(settlements),mode,query["startTime"] ?? "",query["endTime"] ?? ""]) { await load() }
        .fileExporter(isPresented: $exporting, document: export, contentType: .commaSeparatedText,
                      defaultFilename: L10n.lookup(settlements ? "寺院结算统计.csv" : "寺院预约统计.csv")) { result in
            if case .failure(let issue) = result { error = issue.localizedDescription }
        }
    }

    @ViewBuilder private func bookingReport(_ report: TempleReportData) -> some View {
        Section(L10n.text("预约汇总")) {
            let labels = ["contractCents":"预约合同总额","bookingCount":"有效预约数","templeCents":"寺院服务费与随喜",
                          "masterCents":"法师执行费","completedCount":"已完成数"]
            ForEach(["contractCents","bookingCount","templeCents","masterCents","completedCount"],id: \.self) { field in
                LabeledContent(L10n.lookup(labels[field] ?? field), value: AdminDisplay.value(report.stats[field],field))
                    .monospacedDigit()
            }
        }
        Section(L10n.text("预约趋势")) {
            if report.trend.isEmpty { Text(L10n.text("暂无记录")).foregroundStyle(.secondary) }
            else {
                Picker(L10n.text("趋势指标"), selection: $amountTrend) {
                    Text(L10n.text("有效预约数")).tag(false)
                    Text(L10n.text("合同金额（元）")).tag(true)
                }.pickerStyle(.segmented)
                trend(report.trend)
                if let selectedDate, let row = report.trend.first(where: { $0.firstText("date") == selectedDate }) {
                    LabeledContent(selectedDate, value: row.firstText("bookings") + " · " + AdminDisplay.value(row["contractCents"], "contractCents"))
                }
            }
        }
        Section(L10n.text("服务分布")) {
            if report.services.isEmpty { Text(L10n.text("暂无记录")).foregroundStyle(.secondary) }
            else {
                Chart(report.services.indices, id: \.self) { index in
                    let row = report.services[index]
                    SectorMark(angle: .value(L10n.text("预约数"), row["count"] as? Int ?? 0),
                               innerRadius: .ratio(0.62), angularInset: 1)
                        .foregroundStyle(by: .value(L10n.text("服务"), row.firstText("serviceName")))
                }.frame(height: 225)
                ForEach(report.services.indices, id: \.self) { index in
                    let row = report.services[index]
                    let rate = (row["percentage"] as? NSNumber)?.doubleValue ?? 0
                    LabeledContent(row.firstText("serviceName"), value: row.firstText("count") + " · " + rate.formatted(.percent.precision(.fractionLength(1))))
                }
            }
        }
        Section(L10n.text("法师执行费排行")) {
            if report.ranking.isEmpty { Text(L10n.text("暂无记录")).foregroundStyle(.secondary) }
            else {
                Chart(report.ranking.indices, id: \.self) { index in
                    let row = report.ranking[index]
                    BarMark(x: .value(L10n.text("执行费（元）"), ((row["masterCents"] as? NSNumber)?.doubleValue ?? 0) / 100),
                            y: .value(L10n.text("法师"), row.firstText("masterName","masterCode")))
                        .foregroundStyle(Color("Jade")).cornerRadius(4)
                }.frame(height: CGFloat(max(130, report.ranking.count * 36)))
                ForEach(report.ranking.indices, id: \.self) { index in
                    let row = report.ranking[index]
                    LabeledContent(row.firstText("masterName","masterCode"), value: AdminDisplay.value(row["masterCents"],"masterCents"))
                }
            }
        }
    }

    private func trend(_ rows: [AdminRecord]) -> some View {
        Chart(rows.indices, id: \.self) { index in
            let row = rows[index]
            let date = row.firstText("date")
            if amountTrend {
                LineMark(x: .value(L10n.text("日期"), date),
                         y: .value(L10n.text("合同金额（元）"), ((row["contractCents"] as? NSNumber)?.doubleValue ?? 0) / 100))
                    .symbol(.circle).foregroundStyle(Color("Jade"))
            } else {
                BarMark(x: .value(L10n.text("日期"), date), y: .value(L10n.text("有效预约数"), row["bookings"] as? Int ?? 0))
                    .cornerRadius(3).foregroundStyle(Color("Jade"))
            }
            if let selectedDate, selectedDate == date {
                RuleMark(x: .value(L10n.text("选中日期"), date)).foregroundStyle(.secondary)
            }
        }
        .chartXSelection(value: $selectedDate)
        .chartXAxis {
            AxisMarks(values: rows.indices.filter { $0 % max(1,(rows.count + 3) / 4) == 0 }.map { rows[$0].firstText("date") }) { value in
                AxisValueLabel { Text(String((value.as(String.self) ?? "").suffix(5))) }
            }
        }
        .frame(height: 220)
    }

    @ViewBuilder private func settlementReport(_ report: TempleReportData) -> some View {
        if report.groups.isEmpty { ContentUnavailableView(L10n.text("暂无结算记录"), systemImage: "tray") }
        ForEach(report.groups.indices, id: \.self) { index in
            let row = report.groups[index]
            let source = row.firstText("sourceType")
            let status = row.firstText("status")
            let title = L10n.lookup(TempleReportData.sources[source] ?? source) + " · " + L10n.lookup(TempleReportData.statuses[status] ?? status)
            Section(title) {
                LabeledContent(L10n.text("笔数"), value: row.firstText("count"))
                LabeledContent(L10n.text("寺院分配金额"), value: AdminDisplay.value(row["grossCents"],"grossCents"))
                LabeledContent(L10n.text("平台费用"), value: AdminDisplay.value(row["commissionCents"],"commissionCents"))
                LabeledContent(L10n.text("寺院应结金额"), value: AdminDisplay.value(row["netCents"],"netCents"))
            }
        }
    }

    private func load() async {
        busy = true
        error = ""
        data = nil
        selectedDate = nil
        let requested = query
        defer { if !Task.isCancelled { busy = false } }
        do {
            let path = settlements ? TempleContract.ledger + "/report" : "/admin/bookings/report"
            let row = try await session.object("GET", path, query: requested)
            try Task.checkCancellation()
            guard requested == query else { return }
            if settlements && row.firstText("recordMode") != mode { throw AdminIssue("结算账本与所选模式不一致，请刷新") }
            data = try TempleReportData(row, settlements: settlements)
            applied = requested
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
