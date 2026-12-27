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
    @State private var loading = false
    @State private var error = ""

    private var section: String { path.split(separator:"/").last.map(String.init) ?? "agent" }
    private var resource: Resource? {
        switch section {
        case "knowledge": return Resource("知识库","/ai/admin/knowledge-bases",pages:false)
        case "feedback": return Resource("问题反馈","/ai/admin/agent/feedback",states:["open","resolved"])
        case "runs": return showDebugRuns ? Resource("试答记录","/ai/admin/agent/debug",detail:true,pages:false) : Resource("运行记录","/ai/admin/agent/runs",states:["completed","failed","running"])
        case "errors": return Resource("运行异常","/ai/admin/agent/runs",["status":"failed"])
        case "report-pricing": return Resource("报告定价","/ai/admin/products",pages:false)
        default: return nil
        }
    }

    private var auxiliary: String? {
        switch section {
        case "models","connections": return "/ai/admin/model-library"
        case "quota","consumption": return "/ai/admin/quota"
        case "legacy","search": return "/ai/admin/provider"
        default: return nil
        }
    }

    var body: some View {
        VStack(spacing:0) {
            if let resource {
                if section == "runs" {
                    Picker(L10n.text("记录类型"),selection:$showDebugRuns) {
                        Text(L10n.text("线上运行")).tag(false)
                        Text(L10n.text("试答记录")).tag(true)
                    }.labelsHidden().pickerStyle(.segmented).padding(.horizontal,16)
                }
                DataPanel(session:session,resource:resource).id(resource.id)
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
                            Section(L10n.text("安全与内容限制")) { arrayField("blockedTerms","限制词") }
                        case "context": AgentContext()
                        case "dialogue":
                            Section(L10n.text("对话策略")) { memo("conversationPolicy","对话规则"); flag("webSearchEnabled","允许联网搜索") }
                        case "tools": AgentSkills()
                        case "topics": topics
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
                .task(id:navigation.revision) { await load() }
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
            }
        }
    }

    private var topics: some View {
        let rows = draft.fields["topics"] as? [AdminRecord] ?? []
        return Section(L10n.text("专题报告")) {
            ForEach(rows.indices,id:\.self) { index in
                let code = rows[index].firstText("code")
                let catalog = draft.workspace["topicCatalog"] as? [AdminRecord] ?? []
                DisclosureGroup(catalog.first { $0.firstText("code") == code }?.firstText("title") ?? code) {
                    ForEach(["knowledgeBaseIds","skillCodes","toolCodes","requiredFields","chapters"],id:\.self) { key in
                        TextField(AdminDisplay.label(key),text:rowString("topics",index,key,array:true),axis:.vertical)
                    }
                }
            }
        }
    }

    @ViewBuilder private var releases: some View {
        let versions = draft.workspace["versions"] as? [AdminRecord] ?? []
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
                        }.disabled(draft.dirty)
                    }
                }
            }
        }
    }

    @ViewBuilder private func auxiliarySections(_ endpoint:String) -> some View {
        if !extra.isEmpty {
            if section == "quota", let policy = extra["policy"] as? AdminRecord {
                Button(L10n.text("编辑问答额度")) {
                    let labels = ["freeDaily":"每日免费问答","pointPrice":"兑换所需积分","reportGift":"报告赠送","chatMinute":"每分钟问答","chartMinute":"每分钟排盘","budgetCents":"预算（分）","warningPercent":"预警百分比"]
                    editor = Operation("问答额度","PUT",endpoint,labels.keys.sorted().map { InputSpec($0,.integer,labels[$0]!) },fixed:policy,initial:policy)
                }
            }
            if ["models","connections"].contains(section) && extra["writable"] as? Bool == true {
                Button(L10n.text("导入模型")) {
                    editor = Operation("导入模型","POST",endpoint+"/language/import",
                                       [.init("provider",.pick(["opencode_go","deepseek"]),"供应商"),.init("apiKey",.secret,"API Key")],
                                       fixed:["revision":extra["revision"] ?? 0])
                }
                if let uses = extra["uses"] as? AdminRecord {
                    Button(L10n.text("模型用途")) {
                        let labels = ["chat":"问答","vision":"视觉","embedding":"向量","rerank":"重排","document":"文档","catalogTranslation":"目录翻译"]
                        editor = Operation("模型用途","PUT",endpoint+"/uses",labels.keys.sorted().map { InputSpec($0,.text,labels[$0]!,optional:true) },
                                           fixed:["revision":extra["revision"] ?? 0,"uses":uses],initial:uses,wrap:"uses")
                    }
                }
            }
            if endpoint.hasSuffix("/provider") && extra["writable"] as? Bool == true {
                Button(L10n.text("更新连接")) {
                    let values = extra.filter { !["history","writable","hasApiKey","source"].contains($0.key) }
                    let fields:[InputSpec] = section == "search" ?
                      [.init("webSearchProvider",.text,"搜索服务"),.init("webSearchApiKey",.secret,"搜索密钥",optional:true)] :
                      [.init("provider",.text,"模型供应商"),.init("baseUrl",.text,"服务地址"),.init("defaultModel",.text,"默认模型"),.init("apiKey",.secret,"API Key",optional:true)]
                    editor = Operation("更新连接","PUT",endpoint,fields,fixed:values,initial:values,destructive:true)
                }
            }
            Section { RecordFields(data:extra) }
        }
    }

    private func load() async {
        loading = true
        error = ""
        defer { loading = false }
        if auxiliary == nil {
            await draft.load(session)
            if !Task.isCancelled && ["ai","agent","context"].contains(section) {
                await draft.options(session,includeBases:section == "context")
            }
            if !Task.isCancelled && section == "evaluations" { await draft.evaluationHistory(session) }
        }
        if let auxiliary {
            do { extra = try await session.object("GET",auxiliary) }
            catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
    private func set(_ name:String,_ value:Any) {
        draft.set(name,value)
    }
    private func string(_ key:String) -> Binding<String> {
        Binding(get:{draft.fields.firstText(key)},set:{set(key,$0)})
    }
    private func memo(_ key:String,_ name:String) -> some View {
        VStack(alignment:.leading) {
            Text(L10n.lookup(name)).font(.callout)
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
    private func rowString(_ key:String,_ index:Int,_ field:String,array:Bool=false) -> Binding<String> {
        Binding(get:{
            let items = draft.rows(key)
            guard items.indices.contains(index) else { return "" }
            let row = items[index]
            return array ? (row[field] as? [String] ?? []).joined(separator:"、") : row.firstText(field)
        }, set:{
            if array { replace(key,index,field,$0.components(separatedBy:"、").filter { !$0.isEmpty }) }
            else { replace(key,index,field,$0) }
        })
    }
    private func replace(_ key:String,_ index:Int,_ field:String,_ value:Any) {
        guard var rows = draft.fields[key] as? [AdminRecord], rows.indices.contains(index) else { return }
        rows[index][field] = value
        set(key,rows)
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
