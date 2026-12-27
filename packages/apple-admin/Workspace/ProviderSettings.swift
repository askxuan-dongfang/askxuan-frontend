import SwiftUI

struct ProviderSettings: View {
    @ObservedObject var session:AdminSession
    let search:Bool
    @EnvironmentObject private var navigation:AdminNavigation
    @State private var settings:AdminRecord=[:]
    @State private var draft:AdminRecord=[:]
    @State private var preferences:AdminRecord=[:]
    @State private var original:AdminRecord=[:]
    @State private var suggestions=[AdminRecord]()
    @State private var outcome=""
    @State private var failure=""
    @State private var busy=false
    @State private var discard=false
    @State private var save=false
    private let endpoint="/ai/admin/provider"
    private var editable:Bool { settings["writable"] as? Bool == true }
    private var bodyFields:AdminRecord {
        var values=draft
        values["webSearchOptions"]=preferences
        return values
    }
    private var changed:Bool { !AgentDraft.equal(bodyFields,original) }

    var body:some View {
        Form {
            if busy { ProgressView() }
            if !failure.isEmpty {
                Text(failure).foregroundStyle(.red).textSelection(.enabled)
                Button(L10n.text("重新加载")) { refresh() }
            }
            if !settings.isEmpty {
                if !editable { Label(L10n.text("只读"),systemImage:"lock") }
                Group {
                    if search {
                        engine(fallback:false)
                        engine(fallback:true)
                        options
                    } else {
                        modelOptions
                    }
                }.disabled(!editable || busy)
                if !outcome.isEmpty { Text(outcome).foregroundStyle(Color("Jade")) }
                if let history=settings["history"] as? [AdminRecord],!history.isEmpty {
                    Section(L10n.text("配置历史")) {
                        ForEach(history.indices,id:\.self) { i in
                            DisclosureGroup(history[i].firstText("at","revision")) {
                                RecordFields(data:history[i])
                            }
                        }
                    }
                }
            }
        }.formStyle(.grouped).scrollContentBackground(.hidden)
        .safeAreaInset(edge:.bottom) {
            if editable && changed {
                HStack {
                    Button(L10n.text("放弃修改")) { discard=true }.managementTab(selected:false)
                    Spacer()
                    Button(L10n.text("保存并生效")) { save=true }.managementTab(selected:true)
                }.padding().disabled(busy).background(Color("Paper"))
            }
        }
        .task(id:navigation.revision) { if changed && !settings.isEmpty { discard=true } else { await load() } }
        .confirmationDialog(L10n.text("放弃未保存修改？"),isPresented:$discard,titleVisibility:.visible) {
            Button(L10n.text("重新加载"),role:.destructive) { Task { await load() } }
        }
        .confirmationDialog(L10n.text("确认保存并生效？"),isPresented:$save,titleVisibility:.visible) {
            Button(L10n.text("确认保存")) { Task { await submit(test:nil) } }
        }
    }

    @ViewBuilder private func engine(fallback:Bool) -> some View {
        let field=fallback ? "webSearchFallbackProvider":"webSearchProvider"
        let key=fallback ? "webSearchFallbackApiKey":"webSearchApiKey"
        let remove=fallback ? "clearWebSearchFallbackKey":"clearWebSearchKey"
        let has=settings[fallback ? "hasWebSearchFallbackKey":"hasWebSearchKey"] as? Bool == true
        Section(L10n.lookup(fallback ? "备用搜索服务":"主用搜索服务")) {
            Picker(L10n.text("搜索服务"),selection:$draft.text(field)) {
                Text(L10n.text("停用")).tag("disabled")
                Text(L10n.text("博查")).tag("bocha")
                Text(L10n.text("腾讯云")).tag("tencent")
                Text("Tavily").tag("tavily")
                Text("Brave Search").tag("brave")
            }.onChange(of:draft.firstText(field)) { _,_ in
                draft[key]="";outcome=""
            }
            if has {
                Toggle(L10n.text("清除已保存的密钥"),isOn:$draft.flag(remove))
                    .onChange(of:draft[remove] as? Bool) { _,enabled in if enabled==true { draft[key]="" } }
            }
            if draft.firstText(field) != "disabled" && draft[remove] as? Bool != true {
                SecureField(has ? L10n.text("留空保留原密钥"):"API Key",text:$draft.text(key))
                Button(fallback ? L10n.text("测试备用连接"):L10n.text("测试主用连接")) {
                    Task { await submit(test:fallback ? "fallback":"primary") }
                }
            }
        }
    }
    private var options:some View {
        Section(L10n.text("检索偏好")) {
            Stepper(L10n.text("每轮最多搜索 \(preferences.firstText("maxSearches")) 次"),value:$preferences.whole("maxSearches"),in:1...4)
            Stepper(L10n.text("每次最多来源数 \(preferences.firstText("maxResults"))"),value:$preferences.whole("maxResults"),in:1...10)
            Toggle(L10n.text("按需读取来源正文"),isOn:$preferences.flag("readPages"))
            Picker(L10n.text("时间范围"),selection:$preferences.text("freshness")) {
                Text(L10n.text("不限")).tag("")
                Text(L10n.text("最近一天")).tag("day")
                Text(L10n.text("最近一周")).tag("week")
                Text(L10n.text("最近一月")).tag("month")
                Text(L10n.text("最近一年")).tag("year")
            }
            Picker(L10n.text("语言偏好（Brave）"),selection:$preferences.text("language")) {
                Text(L10n.text("自动")).tag("")
                Text("简体中文").tag("zh-hans"); Text("繁體中文").tag("zh-hant"); Text("English").tag("en")
            }
            Picker(L10n.text("地区偏好（Brave）"),selection:$preferences.text("country")) {
                Text(L10n.text("默认")).tag("")
                ForEach(["CN","HK","TW","US"],id:\.self) { Text($0).tag($0) }
            }
            TextField(L10n.text("只保留这些站点"),text:$preferences.text("includeDomains"),axis:.vertical).lineLimit(1...6)
            TextField(L10n.text("排除这些站点"),text:$preferences.text("excludeDomains"),axis:.vertical).lineLimit(1...6)
        }
    }
    @ViewBuilder private var modelOptions:some View {
        Section(L10n.text("模型连接")) {
            TextField(L10n.text("供应商"),text:$draft.text("provider"))
            TextField(L10n.text("服务地址"),text:$draft.text("baseUrl"))
            SecureField(settings["hasApiKey"] as? Bool == true ? L10n.text("留空保留原密钥"):"API Key",text:$draft.text("apiKey"))
            Button(L10n.text("测试连接")) { Task { await submit(test:"model") } }
        }
        Section(L10n.text("开放模型")) {
            TextField(L10n.text("默认模型"),text:$draft.text("defaultModel"))
            TextField(L10n.text("图片模型"),text:$draft.text("visionModel"))
            TextField(L10n.text("开放模型"),text:Binding(get:{
                (draft["enabledModels"] as? [String] ?? []).joined(separator:"、")
            },set:{draft["enabledModels"]=$0.components(separatedBy:CharacterSet(charactersIn:"、，,\n")).filter{!$0.isEmpty}}),axis:.vertical)
            ForEach(suggestions,id:\.identifier) { row in
                let id=row.identifier
                Toggle(row.firstText("name","id"),isOn:Binding(get:{(draft["enabledModels"] as? [String] ?? []).contains(id)},set:{ on in
                    var list=draft["enabledModels"] as? [String] ?? []
                    if on { list.append(id) } else { list.removeAll{$0==id} }
                    draft["enabledModels"]=list
                }))
            }
            Toggle(L10n.text("思考模式"),isOn:$draft.flag("thinkingEnabled"))
            TextField(L10n.text("推理强度"),text:$draft.text("reasoningEffort"))
            ForEach(["maxOutputTokens","complexOutputTokens","contextWindow","maxInputChars","taskTimeoutSeconds"],id:\.self) { key in
                LabeledContent(AdminDisplay.label(key)) {
                    TextField(AdminDisplay.label(key),value:$draft.whole(key),format:.number.grouping(.never))
                        .multilineTextAlignment(.trailing).labelsHidden().frame(maxWidth:150)
                }
            }
        }
    }
    private func refresh() {
        if changed && !settings.isEmpty { discard=true } else { Task { await load() } }
    }
    private func apply(_ data:AdminRecord) {
        settings=data
        let keys=["revision","provider","baseUrl","defaultModel","visionModel","enabledModels","thinkingEnabled","reasoningEffort",
                  "maxOutputTokens","complexOutputTokens","contextWindow","maxInputChars","taskTimeoutSeconds","webSearchProvider","webSearchFallbackProvider"]
        draft=data.filter{keys.contains($0.key)}
        for key in ["webSearchProvider","webSearchFallbackProvider"] where draft.firstText(key).isEmpty { draft[key]="disabled" }
        for key in ["apiKey","webSearchApiKey","webSearchFallbackApiKey"] {draft[key]=""}
        preferences=data["webSearchOptions"] as? AdminRecord ?? ["maxSearches":4,"maxResults":5,"readPages":false]
        original=bodyFields
    }
    private func load() async {
        guard !busy else {return}
        busy=true;failure="";outcome=""
        defer { busy=false }
        do { apply(try await session.object("GET",endpoint)) }
        catch { if !Task.isCancelled { failure=error.localizedDescription } }
    }
    private func submit(test:String?) async {
        guard editable,!busy else {return}
        busy=true;failure="";outcome=""
        defer { busy=false }
        var value=bodyFields
        do {
            if let test {
                if test=="model" {
                    let result=try await session.object("POST",endpoint+"/test",body:value)
                    suggestions=result["list"] as? [AdminRecord] ?? []
                    outcome=L10n.text("已连接 · \(suggestions.count) 个模型")
                } else {
                    value["webSearchTestTarget"]=test
                    let result=try await session.object("POST",endpoint+"/web-search/test",body:value)
                    outcome=L10n.text("测试成功 · \((result["sources"] as? [AdminRecord] ?? []).count) 条来源")
                }
            } else {
                apply(try await session.object("PUT",endpoint,body:value))
                outcome=L10n.text("已保存")
            }
        } catch { failure=error.localizedDescription }
    }
}
