import SwiftUI

struct AgentContext:View {
    @EnvironmentObject private var draft:AgentDraft
    private var retrieval: AdminRecord { draft.fields["retrieval"] as? AdminRecord ?? [:] }
    private var bound:[String] { draft.fields["knowledgeBaseIds"] as? [String] ?? [] }
    private func flag(_ key:String) -> Binding<Bool> {
        Binding(get:{ draft.fields[key] as? Bool == true },set:{draft.set(key,$0)})
    }
    private func bind(_ id:String) -> Binding<Bool> {
        Binding(get:{bound.contains(id)},set:{ enabled in
            var list = bound.filter { $0 != id }
            if enabled { list.append(id) }
            draft.set("knowledgeBaseIds",list)
        })
    }
    private func option<T>(_ key:String,_ fallback:T) -> Binding<T> {
        Binding(get:{ retrieval[key] as? T ?? fallback },set:{ value in
            var next = retrieval
            next[key] = value
            if key == "candidateCount",let n = value as? Int, n < (next["resultCount"] as? Int ?? 5) { next["resultCount"] = n }
            if key == "rerankModel", value as? String == "" { next["rerankRequired"] = false }
            draft.set("retrieval",next)
        })
    }

    var body:some View {
        Section {
            Toggle(L10n.text("启用对话记忆"),isOn:flag("memoryEnabled"))
            Toggle(L10n.text("允许联网搜索"),isOn:flag("webSearchEnabled"))
            Toggle(L10n.text("使用知识库"),isOn:flag("knowledgeEnabled"))
        }
        if flag("knowledgeEnabled").wrappedValue {
            Section {
                ForEach(draft.bases,id:\.identifier) { base in
                    let selected = bound.contains(base.identifier)
                    Toggle(base.firstText("name","id"),isOn:bind(base.identifier))
                        .disabled(!selected && (bound.count >= 32 || base["enabled"] as? Bool == false))
                }
                ForEach(bound.filter { id in !draft.bases.contains(where: { $0.identifier == id }) },id:\.self) { id in
                    Toggle(id,isOn:bind(id))
                }
                if draft.bases.isEmpty && bound.isEmpty { Text(L10n.text("暂无可选知识库")).foregroundStyle(.secondary) }
            } header: { Text(L10n.text("已选知识库 \(bound.count) / 32")) }
            Section(L10n.text("检索策略")) {
                let candidates = option("candidateCount",12)
                let count = option("resultCount",5)
                Stepper(L10n.text("候选条数 \(candidates.wrappedValue)"),value:candidates,in:5...40)
                Stepper(L10n.text("返回条数 \(count.wrappedValue)"),value:count,in:1...max(1,min(10,candidates.wrappedValue)))
                AgentModelPicker(role:"rerank",title:"重排模型",value:option("rerankModel",""))
                Toggle(L10n.text("必须重排"),isOn:option("rerankRequired",false))
                    .disabled(retrieval.firstText("rerankModel").isEmpty)
                Toggle(L10n.text("启用图谱"),isOn:option("graphEnabled",false))
            }
        }
    }
}

struct AgentModelPicker:View {
    @EnvironmentObject private var draft:AgentDraft
    let role:String
    let title:String
    @Binding var value:String
    var body:some View {
        let models = draft.modelChoices(role)
        Picker(L10n.lookup(title),selection:$value) {
            Text(L10n.lookup(role == "chat" ? "平台默认模型" : "不重排")).tag("")
            if !value.isEmpty && !models.contains(where: { $0.id == value }) { Text(value).tag(value) }
            ForEach(models,id:\.id) { choice in Text(choice.name).tag(choice.id) }
        }
    }
}

struct AgentSkills:View {
    @EnvironmentObject private var draft:AgentDraft
    @EnvironmentObject private var navigation:AdminNavigation
    @State private var search = ""
    @State private var target = ""
    @State private var remove = false
    @State private var confirming = false

    private var skills: [AdminRecord] { draft.rows("skills") }
    private var catalog: [AdminRecord] { draft.workspace["platformCatalog"] as? [AdminRecord] ?? [] }
    private var registered: [AdminRecord] {
        draft.fields["platformCapabilities"] as? [AdminRecord] ??
            catalog.map { ["code":$0.firstText("code"),"enabled":true] as AdminRecord }
    }
    private var available:[AdminRecord] {
        draft.catalog.filter { item in
            let code = item.firstText("code")
            return !skills.contains(where:{ $0.firstText("code") == code }) &&
                (search.isEmpty || [code,item.firstText("name"),item.firstText("description")].joined().localizedCaseInsensitiveContains(search))
        }
    }
    private func binding<T>(_ code:String,_ key:String,_ fallback:T,platform:Bool=false) -> Binding<T> {
        Binding(get: {
            (platform ? registered : skills).first { $0.firstText("code") == code }?[key] as? T ?? fallback
        }, set: { value in
            var items = platform ? registered : skills
            guard let index = items.firstIndex(where: { $0.firstText("code") == code }) else { return }
            if key == "guidance", let text = value as? String { items[index][key] = String(text.prefix(240)) }
            else { items[index][key] = value }
            draft.set(platform ? "platformCapabilities" : "skills",items)
        })
    }
    private func requestChange(_ code:String, removal:Bool) {
        let affected = draft.rows("evaluation").contains { $0.firstText("skillCode") == code }
        if removal || affected { target = code; remove = removal; confirming = true }
        else { draft.changeSkill(code,enable:false) }
    }
    var body:some View {
        Section(L10n.text("已配置的技能")) {
            ForEach(skills,id:\.identifier) { row in
                let code = row.firstText("code")
                let info = draft.catalog.first { $0.firstText("code") == code }
                let active = row["enabled"] as? Bool == true
                DisclosureGroup {
                    if let description = info?["description"] as? String { Text(description).font(.callout).foregroundStyle(.secondary) }
                    Toggle(L10n.text("启用"),isOn:Binding(get:{active},set:{
                        if $0 { draft.changeSkill(code,enable:true) }
                        else { requestChange(code,removal:false) }
                    })).disabled(code == "general" || draft.locked)
                    if info?["toolAvailable"] as? Bool == true || row["useTool"] as? Bool == true {
                        Toggle(L10n.text("使用工具"),isOn:binding(code,"useTool",false))
                    }
                    TextEditor(text:binding(code,"prompt","")).frame(minHeight:110)
                    HStack {
                        Button(L10n.text("试答")) {
                            draft.select(code)
                            navigation.show("/ai/debug")
                        }.disabled(!active || draft.locked)
                        Spacer()
                        if code != "general" {
                            Button(L10n.text("移除"),role:.destructive) { requestChange(code,removal:true) }.disabled(draft.locked)
                        }
                    }.buttonStyle(.borderless)
                } label: {
                    Label(draft.skillName(code),systemImage:active ? "checkmark.circle.fill":"circle")
                        .foregroundStyle(active ? Color("Jade") : Color.secondary)
                }
            }
        }
        .confirmationDialog(L10n.lookup(remove ? "从配置移除技能？":"停用此技能？"),isPresented:$confirming,titleVisibility:.visible) {
            Button(L10n.lookup(remove ? "移除":"停用"),role:.destructive) {
                draft.changeSkill(target,enable:false,remove:remove)
            }
        } message: {
            let count = draft.rows("evaluation").filter { $0.firstText("skillCode") == target }.count
            Text(count > 0 ? L10n.text("将同时移除关联的 \(count) 条评测用例，保存后生效。") : L10n.text("源技能和历史记录仍会保留。"))
        }
        Section(L10n.text("能力库")) {
            TextField(L10n.text("搜索未添加的技能"),text:$search)
            ForEach(available,id:\.identifier) { item in
                Button { draft.addSkill(item) } label: {
                    Label(item.firstText("name","code"),systemImage:"plus.circle")
                }.disabled(item.firstText("sourceStatus") == "disabled" || skills.count >= 100)
            }
        }
        if !catalog.isEmpty {
            Section(L10n.text("平台能力")) {
                ForEach(catalog,id:\.identifier) { item in
                    let code = item.firstText("code")
                    let title = item.firstText("name","code")
                    if registered.contains(where:{ $0.firstText("code") == code }) {
                        DisclosureGroup(title) {
                            Toggle(L10n.text("启用"),isOn:binding(code,"enabled",false,platform:true))
                            TextField(L10n.text("引导说明"),text:binding(code,"guidance","",platform:true),axis:.vertical)
                            if !item.firstText("example").isEmpty {
                                Button(L10n.text("使用示例试答")) {
                                    draft.select(draft.preferredSkill,mode:"harness")
                                    draft.question = item.firstText("example")
                                    navigation.show("/ai/debug")
                                }.disabled(draft.locked || !binding(code,"enabled",false,platform:true).wrappedValue)
                            }
                            Button(L10n.text("移除"),role:.destructive) {
                                draft.set("platformCapabilities",registered.filter { $0.firstText("code") != code })
                            }
                        }
                    } else {
                        Button { draft.set("platformCapabilities",registered + [["code":code,"enabled":true]]) }
                        label: { Label(title,systemImage:"plus.circle") }
                    }
                }
            }
        }
    }
}
