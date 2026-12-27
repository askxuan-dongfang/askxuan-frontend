import SwiftUI
import UniformTypeIdentifiers

@MainActor final class AgentDraft: ObservableObject {
    @Published var workspace: AdminRecord = [:]
    @Published var fields: AdminRecord = [:]
    @Published var dirty = false
    @Published var busy = false
    @Published var error = ""
    @Published var saved = false
    @Published var question = ""
    @Published var skill = ""
    @Published var result: AdminRecord = [:]
    @Published var live: AdminRecord = [:]
    @Published var inputs = [String:String]()
    @Published var running = false
    var revision: Int { workspace["revision"] as? Int ?? 0 }
    var catalog: [AdminRecord] { workspace["catalog"] as? [AdminRecord] ?? [] }
    let root = "/ai/admin/agent"

    func load(_ session: AdminSession) async {
        guard !busy && !dirty else { return }
        busy = true
        error = ""
        defer { busy = false }
        do {
            let response = try await session.object("GET",root)
            guard let config = response["draft"] as? AdminRecord else { throw AdminIssue("未能读取智能体配置") }
            if Task.isCancelled { return }
            workspace = response
            fields = config
            if skill.isEmpty {
                skill = (config["skills"] as? [AdminRecord])?.first { $0["enabled"] as? Bool == true }?.firstText("code") ?? ""
            }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    func save(_ session:AdminSession) async {
        guard !busy && dirty else { return }
        busy = true
        error = ""
        do {
            _ = try await session.request("PUT",root,body:["revision":revision,"config":fields])
            dirty = false
            saved = true
            busy = false
            await load(session)
        } catch { self.error = error.localizedDescription; busy = false }
    }

    func tryAnswer(_ session: AdminSession, compare: Bool) async {
        guard !running else { return }
        running = true
        error = ""
        result = [:]
        live = [:]
        defer { running = false }
        do {
            for online in compare ? [false,true] : [false] {
                if Task.isCancelled { return }
                var request: AdminRecord = ["skillCode":skill,"revision":revision,"question":question,
                                            "kind":workspace.firstText("runtimeMode") == "harness" ? "harness":"classic",
                                            "inputs":inputs,"useLive":online]
                if !online && dirty { request["preview"] = fields }
                var response = try await session.object("POST",root+"/debug",body:request)
                for _ in 0..<90 {
                    if online { live = response } else { result = response }
                    guard ["pending","running","queued"].contains(response.firstText("status")), !response.identifier.isEmpty else { break }
                    try await Task.sleep(for:.seconds(1))
                    response = try await session.object("GET",root+"/debug/"+response.identifier)
                }
                if online { live = response } else { result = response }
            }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}

struct AIWorkspace: View {
    @ObservedObject var session: AdminSession
    let path: String
    @EnvironmentObject private var navigation: AdminNavigation
    @EnvironmentObject private var draft: AgentDraft
    @State private var editor: Operation?
    @State private var confirmSave = false
    @State private var run: Task<Void,Never>?
    @State private var extra = AdminRecord()
    @State private var confirmDiscard = false
    @State private var loading = false
    @State private var error = ""

    private var section: String { path.split(separator:"/").last.map(String.init) ?? "agent" }
    private var resource: Resource? {
        switch section {
        case "knowledge": return Resource("知识库","/ai/admin/knowledge-bases",pages:false)
        case "feedback": return Resource("问题反馈","/ai/admin/agent/feedback",states:["open","resolved"])
        case "runs": return Resource("运行记录","/ai/admin/agent/runs",states:["success","failed","running"])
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
        case "evaluations": return "/ai/admin/agent/evaluations"
        default: return nil
        }
    }

    var body: some View {
        VStack(spacing:0) {
            if let resource {
                DataPanel(session:session,resource:resource)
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
                        case "debug","comparison": trial
                        case "releases": releases
                        case "safety":
                            Section(L10n.text("安全与内容限制")) { arrayField("blockedTerms","限制词") }
                        case "context":
                            Section(L10n.text("知识与记忆")) {
                                flag("knowledgeEnabled","使用知识库")
                                arrayField("knowledgeBaseIds","知识库编号")
                                flag("memoryEnabled","启用对话记忆")
                                if let retrieval = draft.fields["retrieval"] as? AdminRecord {
                                    RecordFields(data:retrieval)
                                }
                            }
                        case "dialogue":
                            Section(L10n.text("对话策略")) { memo("conversationPolicy","对话规则"); flag("webSearchEnabled","允许联网搜索") }
                        case "tools": tools
                        case "topics": topics
                        default: settings
                        }
                        if draft.dirty {
                            Section {
                                Button(L10n.text("保存并生效")) { confirmSave = true }.managementTab(selected:true)
                                Button(L10n.text("放弃未保存修改"),role:.destructive) { confirmDiscard = true }
                            }.disabled(draft.busy)
                        } else if draft.saved { Label(L10n.text("已保存"),systemImage:"checkmark.circle") }
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .task(id:navigation.revision) { await load() }
                .confirmationDialog(L10n.text("确认保存并生效？"),isPresented:$confirmSave,titleVisibility:.visible) {
                    Button(L10n.text("保存并生效")) { Task { await draft.save(session) } }
                }
                .confirmationDialog(L10n.text("放弃未保存修改？"),isPresented:$confirmDiscard,titleVisibility:.visible) {
                    Button(L10n.text("放弃修改"),role:.destructive) { draft.dirty = false; Task { await draft.load(session) } }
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
                TextField(L10n.text("模型"),text:string("model"))
                memo("instruction","角色指令")
                Stepper(L10n.text("最大输出 \(draft.fields.firstText("maxOutputTokens"))"),
                        value:Binding(get:{draft.fields["maxOutputTokens"] as? Int ?? 1024},set:{set("maxOutputTokens",$0)}),
                        in:128...131072,step:128)
            }
            Section {
                LabeledContent(L10n.text("当前版本"),value:draft.workspace.firstText("activeVersion"))
                LabeledContent(L10n.text("修订号"),value:String(draft.revision))
                Button(L10n.text("试答")) { navigation.show("/ai/debug") }
            }
        }
    }

    private var tools: some View {
        ForEach(["skills","platformCapabilities"],id:\.self) { key in
            let rows = draft.fields[key] as? [AdminRecord] ?? []
            let catalog = draft.workspace[key == "skills" ? "catalog":"platformCatalog"] as? [AdminRecord] ?? []
            Section(L10n.lookup(key == "skills" ? "技能" : "平台能力")) {
                ForEach(rows.indices,id:\.self) { index in
                    let code = rows[index].firstText("code")
                    let name = catalog.first { $0.firstText("code") == code }?.firstText("name") ?? code
                    DisclosureGroup(name) {
                        Toggle(L10n.text("启用"),isOn:rowFlag(key,index,"enabled"))
                        if key == "skills" { Toggle(L10n.text("使用工具"),isOn:rowFlag(key,index,"useTool")) }
                        TextEditor(text:rowString(key,index,key == "skills" ? "prompt" : "guidance")).frame(minHeight:90)
                    }
                }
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

    @ViewBuilder private var trial: some View {
        let skills = draft.catalog
        let schema = skills.first { $0.firstText("code") == draft.skill }?["inputSchema"] as? AdminRecord
        let fields = schema?["fields"] as? [AdminRecord] ?? []
        Section(L10n.text("试答")) {
            Picker(L10n.text("技能"),selection:$draft.skill) {
                Text(L10n.text("自动选择")).tag("")
                ForEach(skills.indices,id:\.self) { index in Text(skills[index].firstText("name")).tag(skills[index].firstText("code")) }
            }.onChange(of:draft.skill) { _,_ in draft.inputs.removeAll() }
            ForEach(fields.indices,id:\.self) { index in
                let key = fields[index].firstText("key")
                TextField(fields[index].firstText("label","key"),text:Binding(get:{ draft.inputs[key] ?? "" },set:{ draft.inputs[key] = $0 }))
            }
            TextField(L10n.text("输入问题"),text:$draft.question,axis:.vertical).lineLimit(3...8)
            if draft.running {
                ProgressView()
                Button(L10n.text("停止")) {
                    run?.cancel()
                    if !draft.result.identifier.isEmpty {
                        Task {
                            do { _ = try await session.request("POST",draft.root+"/debug/"+draft.result.identifier+"/cancel") }
                            catch { self.error = error.localizedDescription }
                        }
                    }
                }
            } else {
                Button(L10n.lookup(section == "comparison" ? "对比试答与线上版本" : "开始试答")) {
                    run = Task { await draft.tryAnswer(session,compare:section == "comparison") }
                }.disabled(draft.question.isEmpty)
            }
        }
        if !draft.result.isEmpty { Section(L10n.text("试答结果")) { RecordFields(data:draft.result) } }
        if !draft.live.isEmpty { Section(L10n.text("线上版本")) { RecordFields(data:draft.live) } }
    }

    @ViewBuilder private var releases: some View {
        let versions = draft.workspace["versions"] as? [AdminRecord] ?? []
        Section(L10n.text("配置历史")) {
            ForEach(versions.indices,id:\.self) { index in
                let item = versions[index]
                DisclosureGroup(item.firstText("createdAt","id")) {
                    RecordFields(data:item)
                    if let version = item["id"] as? Int {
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
            if section == "evaluations" {
                Button(L10n.text("开始批量评测")) {
                    var body: AdminRecord = ["revision":draft.revision]
                    if draft.dirty { body["preview"] = draft.fields }
                    editor = Operation("批量评测","POST",endpoint,fixed:body,message:"将根据当前配置发起评测。")
                }
            }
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
        if auxiliary == nil || section == "evaluations" { await draft.load(session) }
        if let auxiliary {
            do { extra = try await session.object("GET",auxiliary) }
            catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
    private func set(_ name:String,_ value:Any) {
        draft.fields[name] = value
        draft.dirty = true
        draft.saved = false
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
            set:{set(key,$0.components(separatedBy:"、"))}),axis:.vertical)
    }
    private func rowFlag(_ key:String,_ index:Int,_ field:String) -> Binding<Bool> {
        Binding(get: { (draft.fields[key] as? [AdminRecord])?[index][field] as? Bool == true },
                set:{ replace(key,index,field,$0) })
    }
    private func rowString(_ key:String,_ index:Int,_ field:String,array:Bool=false) -> Binding<String> {
        Binding(get:{
            guard let row = (draft.fields[key] as? [AdminRecord])?[index] else { return "" }
            return array ? (row[field] as? [String] ?? []).joined(separator:"、") : row.firstText(field)
        }, set:{
            if array { replace(key,index,field,$0.components(separatedBy:"、")) }
            else { replace(key,index,field,$0) }
        })
    }
    private func replace(_ key:String,_ index:Int,_ field:String,_ value:Any) {
        guard var rows = draft.fields[key] as? [AdminRecord], rows.indices.contains(index) else { return }
        rows[index][field] = value
        set(key,rows)
    }
}
