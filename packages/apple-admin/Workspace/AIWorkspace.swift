import SwiftUI
import UniformTypeIdentifiers

struct AIWorkspace: View {
    @ObservedObject var session: AdminSession
    let path: String
    @EnvironmentObject private var navigation: AdminNavigation
    @EnvironmentObject private var draft: AgentDraft
    @State private var editor: Operation?
    @State private var confirmSave = false
    @State private var showDebugRuns = false
    @State private var extra = AdminRecord()
    @State private var confirmDiscard = false
    @Environment(\.scenePhase) private var phase
    @State private var userFilter = ""
    @State private var activeUser = ""
    @State private var loading = false
    @State private var error = ""

    @State private var searchTools = false
    init(session:AdminSession, path:String, initial:[String:String] = [:]) {
        self.session=session
        self.path=path
        _showDebugRuns = State(initialValue: initial["kind"] == "debug")
        _searchTools = State(initialValue: initial["tool"] == "search")
        if let user=initial["userId"] {
            _userFilter = State(initialValue:user)
            _activeUser = State(initialValue:user)
        }
    }

    private var section: String { path.split(separator:"/").last.map(String.init) ?? "agent" }
    private var resource: Resource? {
        switch section {
        case "feedback": return Resource("问题反馈","/ai/admin/agent/feedback",["status":"open"],states:["open","resolved"])
        case "runs": return showDebugRuns ? Resource("试答记录","/ai/admin/agent/debug",detail:true,pages:false) : Resource("运行记录","/ai/admin/agent/runs",states:["completed","failed","running"])
        case "errors": return Resource("运行异常","/ai/admin/agent/runs",["status":"failed"])
        case "report-pricing": return Resource("报告定价","/ai/admin/products",pages:false)
        default: return nil
        }
    }

    private var auxiliary: String? {
        switch section {
        case "quota","consumption": return "/ai/admin/quota"
        default: return nil
        }
    }

    var body: some View {
        VStack(spacing:0) {
            if ["models","connections"].contains(section) {
                NativeModelLibrary(session:session)
            } else if section == "search" || section == "legacy" {
                ProviderSettings(session:session,search:section == "search")
            } else if section == "knowledge" {
                KnowledgeLibraryView(session:session)
            } else if let resource {
                if section == "runs" {
                    Picker(L10n.text("记录类型"),selection:$showDebugRuns) {
                        Text(L10n.text("线上运行")).tag(false)
                        Text(L10n.text("试答记录")).tag(true)
                    }.labelsHidden().pickerStyle(.segmented).padding(.horizontal,16)
                }
                DataPanel(session:session,resource:resource,initial:navigation.parameters(for:path)).id(resource.id)
            } else {
                Form {
                    if !error.isEmpty || !draft.error.isEmpty {
                        Section { Text(error.isEmpty ? draft.error : error).foregroundStyle(.red).textSelection(.enabled) }
                    }
                    if loading || draft.busy { ProgressView() }
                    if let endpoint = auxiliary {
                        auxiliarySections(endpoint)
                    } else if !draft.workspace.isEmpty {
                        switch section {
                        case "debug","comparison": AgentTrialView(session:session,comparing:section == "comparison")
                        case "evaluations": EvaluationDesk(session:session)
                        case "releases": releases
                        case "safety":
                            Section(L10n.text("安全与内容限制")) {
                                arrayField("blockedTerms","限制词")
                                Button(L10n.text("设置无关问题过滤、次数和积分")) { navigation.show("/ai/connections/quota") }
                            }
                        case "context": AgentContext()
                        case "dialogue":
                            dialogue
                        case "tools":
                            Picker(L10n.text("工具配置"),selection:$searchTools) {
                                Text(L10n.text("技能与工具")).tag(false)
                                Text(L10n.text("联网搜索")).tag(true)
                            }.pickerStyle(.segmented).labelsHidden()
                            if searchTools {
                                Section {
                                    flag("webSearchEnabled","允许用户在提问时开启联网")
                                    Button(L10n.text("配置搜索服务")) { navigation.show("/ai/connections/search") }
                                        .disabled(!session.canOpen("/ai/connections/search"))
                                }
                            } else { AgentSkills() }
                        case "topics": AgentTopics(session:session)
                        default: settings
                        }
                        if draft.saved && !draft.dirty { Label(L10n.text("已保存"),systemImage:"checkmark.circle") }
                    } else if !loading && !draft.busy {
                        Button(L10n.text("重新加载")) { Task { await load() } }
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .disabled(draft.busy)
                .safeAreaInset(edge:.bottom) {
                    if draft.dirty && auxiliary == nil {
                        HStack(spacing:12) {
                            Menu {
                                ForEach(draft.changes,id:\.self) { title in Text(title) }
                                Divider()
                                Button(L10n.text("放弃未保存修改"),role:.destructive) { confirmDiscard = true }
                            } label: { Label(L10n.text("已修改 \(draft.changes.count) 项"),systemImage:"pencil.circle") }
                            .disabled(draft.busy || draft.locked || draft.evaluating)
                            Spacer()
                            if section != "debug" {
                                Button(L10n.text("试答")) { navigation.show("/ai/debug") }.managementTab(selected:false)
                            }
                            Button(L10n.text("保存并生效")) { confirmSave = true }
                                .managementTab(selected:true)
                                .disabled(draft.busy || draft.locked || draft.evaluating)
                        }.padding(.horizontal,16).padding(.vertical,10)
                        .background { Color("Paper") }
                    }
                }
                .task(id:navigation.revision) {
                    await load()
                    while auxiliary != nil && !Task.isCancelled {
                        do { try await Task.sleep(for:.seconds(60)) } catch {return}
                        if phase == .active && editor==nil && !loading && userFilter==activeUser { await load() }
                    }
                }
                .confirmationDialog(L10n.text("确认保存并生效？"),isPresented:$confirmSave,titleVisibility:.visible) {
                    Button(L10n.text("保存并生效")) { Task { await draft.save(session) } }
                }
                .confirmationDialog(L10n.text("放弃未保存修改？"),isPresented:$confirmDiscard,titleVisibility:.visible) {
                    Button(L10n.text("放弃修改"),role:.destructive) { Task { await draft.load(session,discard:true) } }
                }
                .sheet(item:$editor) { action in
                    OperationsEditor(session:session,action:action) { _ in Task { await load() } }
                }
            }
        }
    }

    @ViewBuilder private var dialogue:some View {
        let current = draft.fields.firstText("conversationPolicy")
        let rules = ["先说结论，再解释依据。","缺少关键资料时，每次只追问一个问题。","先解释专业术语，再给一个生活中的例子。","涉及古籍时，列出可核对的书名与出处。"]
        Section(L10n.text("回答与追问方式")) {
            ForEach(rules,id:\.self) { rule in
                let next = [current,rule].filter { !$0.isEmpty }.joined(separator:"\n")
                let included = current.contains(rule)
                Button {
                    set("conversationPolicy",next)
                } label: {
                    Label(L10n.lookup(rule),systemImage:included ? "checkmark.circle":"plus.circle")
                        .multilineTextAlignment(.leading)
                }.buttonStyle(.borderless).disabled(included || next.utf16.count>2000)
            }
            memo("conversationPolicy","对话规则")
            flag("webSearchEnabled","允许联网搜索")
        }
    }

    private var settings: some View {
        Group {
            Section {
                TextField(L10n.text("名称"),text:string("name"))
                AgentModelPicker(role:"chat",title:"对话模型",value:string("model"))
                memo("instruction","角色指令")
                Stepper(L10n.text("最大输出 \(draft.fields.firstText("maxOutputTokens"))"),
                        value:Binding(get:{draft.fields["maxOutputTokens"] as? Int ?? 1024},set:{set("maxOutputTokens",$0)}),
                        in:64...32768,step:64)
            }
            Section {
                LabeledContent(L10n.text("当前版本"),value:draft.workspace.firstText("activeVersion"))
                LabeledContent(L10n.text("修订号"),value:String(draft.revision))
                Button(L10n.text("试答")) { navigation.show("/ai/debug") }
                if session.canOpen("/ai/connections/models") {
                    Button(L10n.text("配置模型库")) { navigation.show("/ai/connections/models") }
                }
            }
        }
    }

    @ViewBuilder private var releases: some View {
        let versions = draft.workspace["versions"] as? [AdminRecord] ?? []
        Section(L10n.text("当前配置")) {
            LabeledContent(L10n.text("当前版本"),value:draft.workspace.firstText("activeVersion"))
            Text(draft.workspace["liveEnabled"] as? Bool == true ? L10n.text("已生效"):L10n.text("使用原始配置"))
            Button(L10n.text("试答")) { navigation.show("/ai/debug") }
            if let version=draft.workspace["activeVersion"] as? Int,version>0 {
                Button(L10n.text("恢复原配置"),role:.destructive) {
                    editor=Operation("恢复原配置","POST",draft.root+"/rollback",[.init("note",.memo,"回滚原因")],
                                     fixed:["revision":draft.revision,"version":0],destructive:true)
                }.disabled(draft.dirty || draft.locked || draft.evaluating)
            }
        }
        Section(L10n.text("配置历史")) {
            ForEach(versions.indices,id:\.self) { index in
                let item = versions[index]
                DisclosureGroup(item.firstText("createdAt","id")) {
                    RecordFields(data:item)
                    if let version = item["id"] as? Int {
                        NavigationLink(L10n.text("查看历史配置")) {
                            AgentVersion(session:session, version:version)
                        }
                        Button(L10n.text("回滚到本版本"),role:.destructive) {
                            editor = Operation("回滚配置","POST",draft.root+"/rollback",[.init("note",.memo,"回滚原因")],
                                               fixed:["revision":draft.revision,"version":version],destructive:true)
                        }.disabled(draft.dirty || draft.locked || draft.evaluating || version == draft.workspace["activeVersion"] as? Int)
                    }
                }
            }
        }
        if let logs=draft.workspace["audit"] as? [AdminRecord] {
            Section(L10n.text("最近操作")) {
                ForEach(logs.indices,id:\.self) { index in
                    let row=logs[index]
                    DisclosureGroup(row.firstText("createdAt","at","action")) { RecordFields(data:row) }
                }
            }
        }
    }

    @ViewBuilder private func auxiliarySections(_ endpoint:String) -> some View {
        Section(L10n.text("用量与成本")) {
            HStack {
                TextField(L10n.text("用户编号"),text:$userFilter)
                    .onSubmit { lookupUser() }
                if !activeUser.isEmpty { Button(L10n.text("清空")) { userFilter="";lookupUser() } }
                Button(L10n.text("查询")) { lookupUser() }.disabled(loading)
            }
            if let balance=extra["balance"] as? AdminRecord {
                Text(L10n.text("用户编号 \(activeUser)")).font(.headline)
                RecordFields(data:balance)
            }
            if let total=extra["costMicros"] as? NSNumber {
                LabeledContent(L10n.text("当日费用"),value:String(format:"¥%.4f",total.doubleValue/1_000_000))
            }
            if extra["paused"] as? Bool == true { Label(L10n.text("已暂停"),systemImage:"pause.circle") }
            if extra["warning"] as? Bool == true { Label(L10n.text("预算预警"),systemImage:"exclamationmark.triangle").foregroundStyle(.orange) }
        }
        if section=="quota",let policy=extra["policy"] as? AdminRecord {
            Section(L10n.text("问答额度与预算")) {
                RecordFields(data:policy)
                Button(L10n.text("编辑问答额度")) {
                    let labels = ["freeDaily":"每日免费问答","pointPrice":"兑换所需积分","reportGift":"报告赠送","chatMinute":"每分钟问答","chartMinute":"每分钟排盘","budgetCents":"预算（分）","warningPercent":"预警百分比"]
                    let fields=labels.keys.sorted().map { InputSpec($0,.integer,labels[$0]!) } + [InputSpec("scopeFilter",.boolean,"过滤明显无关的请求")]
                    let suffix = activeUser.isEmpty ? "" : "?userId="+activeUser
                    editor=Operation("问答额度","PUT",endpoint+suffix,fields,fixed:policy,initial:policy,destructive:true)
                }
            }
        }
        ForEach(["models","users"],id:\.self) { category in
            if let rows=extra[category] as? [AdminRecord] {
                Section(category=="models" ? L10n.text("模型用量"):L10n.text("用户用量")) {
                    ForEach(rows.indices,id:\.self) { i in
                        let row=rows[i]
                        DisclosureGroup {
                            RecordFields(data:row,excluding:["label","costMicros"])
                        } label: {
                            LabeledContent(row.firstText("label","purpose"),value:String(format:"¥%.4f",((row["costMicros"] as? NSNumber)?.doubleValue ?? 0)/1_000_000))
                        }
                    }
                    if rows.isEmpty { Text(L10n.text("暂无记录")).foregroundStyle(.secondary) }
                }
            }
        }
    }

    private func lookupUser() {
        guard !loading else { return }
        let value=userFilter.trimmingCharacters(in:.whitespacesAndNewlines)
        guard value.isEmpty || value.range(of:#"^[1-9]\d{0,18}$"#,options:.regularExpression) != nil else {
            error=L10n.text("请输入正确的用户 ID")
            return
        }
        activeUser=value
        extra=[:]
        Task { await load() }
    }

    private func load() async {
        loading = true
        error = ""
        defer { loading = false }
        if auxiliary == nil {
            await draft.load(session)
            if !Task.isCancelled && ["ai","agent","context","topics"].contains(section) {
                await draft.options(session,includeBases:["context","topics"].contains(section))
            }
            if !Task.isCancelled && section == "evaluations" { await draft.evaluationHistory(session) }
        }
        if let auxiliary {
            do { extra = try await session.object("GET",auxiliary,query:activeUser.isEmpty ? [:] : ["userId":activeUser]) }
            catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
    private func set(_ name:String,_ value:Any) {
        draft.set(name,value)
    }
    private func string(_ key:String) -> Binding<String> {
        let limit=["name":40,"instruction":2500,"conversationPolicy":2000][key]
        return Binding(get:{draft.fields.firstText(key)},set:{ value in
            guard let limit else {set(key,value);return}
            var next=String(value.prefix(limit))
            while next.utf16.count>limit { next.removeLast() }
            set(key,next)
        })
    }
    private func memo(_ key:String,_ name:String) -> some View {
        VStack(alignment:.leading) {
            HStack {
                Text(L10n.lookup(name)).font(.callout)
                Spacer()
                Text("\(draft.fields.firstText(key).utf16.count) / \(key=="instruction" ? 2500:2000)")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            TextEditor(text:string(key)).frame(minHeight:160)
        }
    }
    private func flag(_ key:String,_ title:String) -> some View {
        Toggle(L10n.lookup(title),isOn:Binding(get:{draft.fields[key] as? Bool == true},set:{set(key,$0)}))
    }
    private func arrayField(_ key:String,_ title:String) -> some View {
        TextField(L10n.lookup(title), text:Binding(get:{(draft.fields[key] as? [String] ?? []).joined(separator:"、")},
            set:{set(key,$0.components(separatedBy:"、").filter { !$0.isEmpty })}),axis:.vertical)
    }
}

private struct AgentVersion: View {
    @ObservedObject var session:AdminSession
    let version:Int
    @State private var value:AdminRecord = [:]
    @State private var error = ""

    var body:some View {
        List {
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            else if value.isEmpty { ProgressView() }
            else { RecordFields(data:value) }
        }
        .navigationTitle(L10n.text("配置版本 \(version)"))
        .task(id:version) {
            do {
                let response = try await session.object("GET","/ai/admin/agent/versions/\(version)")
                value = response["config"] as? AdminRecord ?? response
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
}
