import SwiftUI

struct AiChatUsage: Decodable {
    let dailyRequests: Int
    let dailyLimit: Int
    var reportLimit: Int?
    var reportUsed: Int?
    var pointPrice: Int?
    var pointCredits: Int?
    var freePaused: Bool?

    var daily: Int { max(0, dailyLimit - dailyRequests) }
    var gifts: Int { max(0, (reportLimit ?? 0) - (reportUsed ?? 0)) }
    var blocked: Bool { gifts == 0 && (pointCredits ?? 0) <= 0 && (freePaused == true || daily == 0) }

    var summary: String {
        var parts = [String]()
        if let reportLimit, reportLimit > 0 { parts.append(L10n.text("报告追问 \(gifts)/\(reportLimit)")) }
        parts.append(freePaused == true ? L10n.text("今日免费问答已暂停") : L10n.text("今日剩余 \(daily)/\(dailyLimit) 次"))
        if let pointCredits, pointCredits > 0 { parts.append(L10n.text("已兑换 \(pointCredits) 次")) }
        if blocked && dailyLimit > 0 { parts.append(L10n.text("北京时间零点恢复")) }
        return parts.joined(separator:" · ")
    }
}

struct AiQuestionAllowance: View {
    @ObservedObject var model: AiDivinationViewModel
    @State private var exchange = false
    @State private var requestKey = UUID()
    @State private var balance: Int?
    @State private var error: String?
    @State private var busy = false
    @State private var price = 0
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if let usage = model.usage {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 9) { status(usage) }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 5) { status(usage) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task(id: "\(model.selectedSessionId ?? 0)-\(model.isSending)-\(phase)") {
            if !model.isSending && phase == .active { await model.refreshUsage() }
        }
        .sheet(isPresented: $exchange) {
            NavigationStack {
                Form {
                    Section {
                        LabeledContent(L10n.text("可用积分"), value: balance.map(String.init) ?? "—")
                        LabeledContent(L10n.text("兑换 1 次问答"), value: L10n.text("\(price) 积分"))
                    } footer: {
                        Text(L10n.text("确认后扣除积分，次数跨天保留。兑换后请再点发送。生成失败或中止会退回问答次数。"))
                    }
                    if let error {
                        Text(error).foregroundStyle(Color.stateError)
                        Button(L10n.text("重新核对")) { Task { await loadBalance() } }
                    } else if busy { ProgressView() }
                    else if let balance {
                        if balance < price {
                            Text(L10n.text("积分不足"))
                            NavigationLink(L10n.text("查看积分")) { PointsView() }
                        } else {
                            Button(L10n.text("确认兑换")) { Task { await redeem() } }
                        }
                    }
                }
                .workspaceTitle(L10n.text("兑换 AI 问答次数")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { exchange = false }.disabled(busy) } }
                .task { await loadBalance() }
            }.presentationDetents([.medium,.large]).interactiveDismissDisabled(busy)
        }
    }

    @ViewBuilder private func status(_ usage: AiChatUsage) -> some View {
        Text(usage.summary).foregroundStyle(usage.blocked ? Color.stateWarning : Color.textSecondary).font(.caption)
        if usage.blocked, let amount = usage.pointPrice, amount > 0, !model.isSending {
            Button(L10n.text("\(amount) 积分换 1 次")) {
                if price != amount { price = amount; requestKey = UUID() }
                exchange = true
            }.font(.footnote.bold()).frame(minHeight: 44)
        }
    }

    private func loadBalance() async {
        struct Account: Decodable { let balance: Int }
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let result: Account = try await CashAPI.request("points")
            balance = result.balance
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    private func redeem() async {
        struct Receipt: Decodable { let available: Int }
        guard let balance, balance >= price, !busy else { return }
        guard model.usage?.pointPrice == price, model.usage?.blocked == true else { exchange = false; return }
        busy = true
        defer { busy = false }
        do {
            let response: Receipt = try await CashAPI.request("points/ai-questions", body:[
                "requestKey": requestKey.uuidString.lowercased(), "expectedPrice": price
            ])
            model.usage?.pointCredits = response.available
            requestKey = UUID()
            exchange = false
        } catch {
            self.error = error.localizedDescription
            await model.refreshUsage()
        }
    }
}

struct ReportComparisonButton: View {
    @ObservedObject var model: AiDivinationViewModel
    let primary: Int64
    @State private var open = false
    @State private var choices = [AiReport]()
    @State private var page = 1
    @State private var more = false
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        Group {
            if let companion = model.comparison {
                Button {
                    model.comparison = nil
                } label: {
                    Label(companion.title + " · " + String(companion.createdAt.prefix(10)), systemImage: "xmark.circle")
                }.accessibilityHint(L10n.text("移除对照报告"))
            } else {
                Button(L10n.text("对照另一份报告"),systemImage:"plus.circle") { open = true }
            }
        }
        .font(.footnote).disabled(model.isSending)
        .sheet(isPresented:$open) {
            NavigationStack {
                List {
                    ForEach(choices) { report in
                        Button {
                            model.comparison = report
                            open = false
                        } label: {
                            VStack(alignment:.leading,spacing:5) {
                                Text(report.title).font(.headline)
                                Text(String(report.createdAt.prefix(10))).font(.caption).foregroundStyle(.secondary)
                                if !report.visibleQuestion.isEmpty { Text(report.visibleQuestion).font(.subheadline).lineLimit(3) }
                            }
                        }
                    }
                    if loading { ProgressView() }
                    else if let error {
                        Text(error).foregroundStyle(Color.stateError)
                        Button(L10n.text("重试")) { Task { await load() } }
                    } else if more {
                        Button(L10n.text("查看更早的报告")) { Task { await load() } }
                    } else if choices.isEmpty {
                        Text(L10n.text("还没有其他可对照的报告。"))
                    }
                }
                .workspaceTitle(L10n.text("选择一份已解锁的报告")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { open = false } } }
                .task { page = 1; choices = []; await load() }
            }
        }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let response: [AiReport] = try await APIClient.shared.request(.aiReports(page))
            guard !Task.isCancelled else { return }
            let known = Set(choices.map(\.id))
            choices += response.filter { $0.id != primary && !known.contains($0.id) && $0.status == "ready" && $0.unlocked }
            more = response.count == 20
            page += 1
            error = nil
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}

struct AiMemoryEntry: Decodable, Identifiable, Equatable {
    var id = ""
    var title: String
    var text = ""
    var source = ""
    var locator = ""
    var enabled = true
    var revision: Int64 = 0
    var expires = Int64(Date.now.timeIntervalSince1970) + 90 * 86400
    var tiedToReport: Bool { locator.hasPrefix("report:") }

    static func reflection(_ report: AiReport) -> Self {
        Self(title:String((report.title + " · " + report.createdAt.prefix(10)).prefix(100)),
             locator:"report:\(report.id)",enabled:false,expires:0)
    }

    var payload: [String: Any] {
        ["id":id, "title":title.trimmingCharacters(in:.whitespacesAndNewlines),
         "text":text.trimmingCharacters(in:.whitespacesAndNewlines), "enabled":enabled, "source":source,
         "locator":locator, "revision":revision, "expires":expires]
    }
}

struct AiMemoryList: View {
    private struct Result: Decodable {
        struct Status: Decodable { let semanticConfigured: Bool }
        let list: [AiMemoryEntry]?
        let status: Status?
    }
    @Environment(\.dismiss) private var dismiss
    @State private var entries = [AiMemoryEntry]()
    @State private var editing: AiMemoryEntry?
    @State private var removing: AiMemoryEntry?
    @State private var semantic = false
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            List {
                Button(L10n.text("添加记忆"),systemImage:"plus") { editing = AiMemoryEntry(title:"") }.disabled(busy)
                if busy { ProgressView() }
                if let error {
                    Text(error).foregroundStyle(Color.stateError)
                    Button(L10n.text("重试")) { Task { await load() } }
                }
                if entries.isEmpty && !busy && error == nil {
                    ContentUnavailableView(L10n.text("还没有记忆"),systemImage:"book.closed",
                                           description:Text(L10n.text("可以记录关注的主题或回答偏好。")))
                }
                ForEach(entries) { row in
                    VStack(alignment:.leading,spacing:7) {
                        Text(row.title).font(.headline)
                        Text(row.text).textSelection(.enabled)
                        if row.tiedToReport { Text(L10n.text("报告后续")).font(.caption) }
                        if row.expires > 0 {
                            Text(Date(timeIntervalSince1970:Double(row.expires)),style:.date).font(.caption).foregroundStyle(.secondary)
                        }
                        Text((row.enabled ? L10n.text("允许检索") : L10n.text("仅自己查看"))).font(.footnote).foregroundStyle(Color.brandDefault)
                        HStack {
                            Button(L10n.text("编辑")) { editing = row }
                            Spacer()
                            Button(L10n.text("删除"),role:.destructive) { removing = row }
                        }.buttonStyle(.borderless).frame(minHeight:44).disabled(busy)
                    }.padding(.vertical,6)
                }
                Section {
                    Text(L10n.text("只保存你主动确认的资料。问事可检索已授权的记忆，排盘资料仍需要再次确认。"))
                    Text((semantic ? L10n.text("支持语义检索") : L10n.text("当前使用关键词检索")))
                }.font(.footnote).foregroundStyle(.secondary)
            }
            .workspaceTitle(L10n.text("我的记忆")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button(L10n.text("完成")) { dismiss() } } }
            .task { await load() }.refreshable { await load() }
            .sheet(item:$editing) { entry in AiMemoryEditor(entry:entry) { Task { await load() } } }
            .confirmationDialog(L10n.text("确认删除这条记忆？"),
                isPresented:Binding(get:{removing != nil},set:{if !$0 { removing = nil }}),
                titleVisibility:.visible,presenting:removing) { row in
                Button(L10n.text("删除"),role:.destructive) { Task { await remove(row) } }
                Button(L10n.text("取消"),role:.cancel) {}
            } message: { Text($0.title) }
        }
    }

    private func load() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let result: Result = try await CashAPI.request("ai/memory")
            entries = result.list ?? []
            semantic = result.status?.semanticConfigured == true
            error = nil
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func remove(_ row: AiMemoryEntry) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let url = APIClient.shared.baseURL.appending(path:"ai/memory").appending(component:row.id)
            var request = URLRequest(url:url)
            request.httpMethod = "DELETE"
            let (data,_) = try await APIClient.shared.sessionData(for:request)
            struct Result: Decodable { let code: Int; let message: String }
            let result = try JSONDecoder().decode(Result.self,from:data)
            guard result.code == 0 else { throw APIError.serverError(result.code,result.message) }
            entries.removeAll { $0.id == row.id }
            error = nil
        } catch { self.error = error.localizedDescription }
    }
}

struct AiMemoryEditor: View {
    @State var entry: AiMemoryEntry
    var saved: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var confirmed = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.text("标题"),text:$entry.title)
                    TextField((entry.tiedToReport ? L10n.text("最近有了哪些变化？") : L10n.text("希望记住的内容")),text:$entry.text,axis:.vertical)
                        .lineLimit(5...12)
                }
                Section {
                    Toggle(L10n.text("删除前有效"),isOn:Binding(get:{ entry.expires == 0 },set:{
                        entry.expires = $0 ? 0 : Int64(Date.now.timeIntervalSince1970) + 90 * 86400
                    }))
                    if entry.expires > 0 {
                        DatePicker(L10n.text("到期日期"),selection:Binding(get:{ Date(timeIntervalSince1970:Double(entry.expires)) },set:{ date in
                            let day = Calendar.current.startOfDay(for:date)
                            entry.expires = Int64((Calendar.current.date(byAdding:.day,value:1,to:day) ?? date).timeIntervalSince1970)-1
                        }),in:Date.now...,displayedComponents:.date)
                    }
                    Toggle((entry.tiedToReport ? L10n.text("允许在这份报告的追问中使用") : L10n.text("允许在问事时检索")),isOn:$entry.enabled)
                }
                Section {
                    Toggle((entry.enabled ? L10n.text("我确认这些内容，并同意用于后续问事") : L10n.text("我确认将这条内容保存到我的记忆，仅供自己查看")),isOn:$confirmed)
                    if let error { Text(error).foregroundStyle(Color.stateError) }
                    if (entry.title.count > 120 || entry.text.count > 1600) {
                        Text(L10n.text("标题最多 120 字，正文最多 1600 字。")).foregroundStyle(Color.stateError)
                    }
                }
            }
            .disabled(busy)
            .onChange(of:entry) { confirmed = false }
            .workspaceTitle((entry.tiedToReport ? L10n.text("记录后续") : L10n.text("我的记忆")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { dismiss() }.disabled(busy) }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("保存")) { Task { await save() } }
                        .disabled(!confirmed || busy || !valid)
                }
            }
            .interactiveDismissDisabled(busy)
        }
    }

    private var valid: Bool {
        !entry.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
        !entry.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
        entry.title.count <= 120 && entry.text.count <= 1600 &&
        (entry.expires == 0 || entry.expires > Int64(Date.now.timeIntervalSince1970))
    }

    private func save() async {
        guard valid, !busy, confirmed else { return }
        busy = true
        defer { busy = false }
        do {
            let _: AiMemoryEntry = try await CashAPI.request("ai/memory",body:["entry":entry.payload,"confirmed":true])
            saved()
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
