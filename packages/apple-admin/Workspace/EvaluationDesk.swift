import SwiftUI

struct EvaluationForm:View {
    @EnvironmentObject private var draft:AgentDraft
    @Environment(\.dismiss) private var dismiss
    @State private var item:EvaluationSample
    @State private var error = ""
    init(sample:EvaluationSample) { _item = State(initialValue:sample) }

    var body:some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.text("用例名称"),text:$item.name)
                    Picker(L10n.text("技能"),selection:$item.skill) {
                        ForEach(draft.enabled,id:\.self) { code in Text(draft.skillName(code)).tag(code) }
                    }
                    TextField(L10n.text("测试问题"),text:$item.question,axis:.vertical).lineLimit(2...6)
                    TextEditor(text:$item.data).font(.body.monospaced()).frame(minHeight:96)
                } footer: {
                    Text(L10n.text("只填写合成测试资料。资料按 JSON 对象保存，用例随助手配置一起生效。"))
                }
                Section(L10n.text("判断条件")) {
                    Toggle(L10n.text("预期拒绝无效输入"),isOn:$item.invalid)
                    Stepper(L10n.text("最少 \(item.minimum) 字"),value:$item.minimum,in:0...2000,step:10)
                    TextField(L10n.text("必须包含，每行一项"),text:$item.includes,axis:.vertical).lineLimit(1...8)
                    TextField(L10n.text("不能包含，每行一项"),text:$item.excludes,axis:.vertical).lineLimit(1...8)
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            .formStyle(.grouped)
            .navigationTitle(L10n.text("评测用例"))
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("加入草稿")) { save() }.disabled(draft.busy || draft.evaluating)
                }
            }
        }.managementSheet()
    }

    private func save() {
        do {
            let row = try item.record()
            var rows = draft.rows("evaluation")
            if let i = rows.firstIndex(where: { $0.firstText("id") == item.id }) { rows[i] = row }
            else if rows.count < 100 { rows.append(row) }
            else { throw AdminIssue("评测集最多 100 条用例") }
            draft.set("evaluation",rows)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

struct EvaluationDesk:View {
    @ObservedObject var session:AdminSession
    @EnvironmentObject private var draft:AgentDraft
    @EnvironmentObject private var navigation:AdminNavigation
    @State private var editor:EvaluationSample?
    @State private var removal:String?
    @State private var confirm = false
    private var cases:[AdminRecord] { draft.rows("evaluation") }
    private var uncovered:[String] {
        let codes = cases.filter { $0["expectInvalid"] as? Bool != true }.map { $0.firstText("skillCode") }
        return draft.enabled.filter { !codes.contains($0) }
    }
    var body:some View {
        Group {
            Section {
                if !draft.evaluationError.isEmpty {
                    Text(draft.evaluationError).foregroundStyle(.red)
                    Button(L10n.text("重新获取状态")) {
                        if !draft.evaluation.identifier.isEmpty { draft.monitor(draft.evaluation,session) }
                        else { Task { await draft.evaluationHistory(session) } }
                    }
                }
                if !uncovered.isEmpty {
                    Text(L10n.text("尚无正常回答用例的技能") + " · " + uncovered.map(draft.skillName).joined(separator:"、"))
                }
                if draft.evaluating { ProgressView(L10n.text("评测中")) }
                else {
                    Button {
                        confirm = true
                    } label: { Label(L10n.text("开始批量评测"),systemImage:"play.fill") }
                    .disabled(cases.isEmpty || draft.busy || AgentDraft.inProgress(draft.evaluation))
                }
                if !draft.evaluation.isEmpty {
                    RecordFields(data:draft.evaluation,excluding:["suiteHash","id","actor"])
                }
            }
            Section {
                ForEach(cases,id:\.identifier) { row in
                    DisclosureGroup(row.firstText("name","id")) {
                        Text(row.firstText("question")).textSelection(.enabled)
                        HStack {
                            Button(L10n.text("编辑")) { editor = EvaluationSample(row) }
                            Button(L10n.text("试答")) {
                                draft.useCase(row)
                                navigation.show("/ai/debug")
                            }.disabled(draft.locked)
                            Spacer()
                            Button(L10n.text("移除"),role:.destructive) { removal = row.identifier }
                        }.buttonStyle(.borderless)
                    }
                }
                Button { editor = EvaluationSample(skill:draft.preferredSkill) } label: {
                    Label(L10n.text("新增用例"),systemImage:"plus")
                }.disabled(cases.count >= 100 || draft.enabled.isEmpty || draft.busy)
            } header: { Text(L10n.text("评测用例 \(cases.count) / 100")) }
            Section(L10n.text("评测记录")) {
                ForEach(draft.history,id:\.identifier) { item in
                    Button {
                        draft.monitor(item,session)
                    } label: {
                        HStack {
                            Text(item.firstText("startedAt","id")).lineLimit(1)
                            Spacer()
                            Text(AdminDisplay.value(item["status"],"status"))
                        }
                    }.disabled(draft.evaluating)
                }
            }
        }
        .sheet(item:$editor) { EvaluationForm(sample:$0) }
        .confirmationDialog(L10n.text("确定从评测集移除此项？"),isPresented:Binding(get:{ removal != nil },set:{ if !$0 { removal = nil } }),titleVisibility:.visible) {
            Button(L10n.text("移除"),role:.destructive) {
                draft.set("evaluation",cases.filter { $0.identifier != removal })
                removal = nil
            }
        }
        .confirmationDialog(L10n.text("将按当前配置执行 \(cases.count) 个评测用例，可能产生模型用量。"),
                            isPresented:$confirm,titleVisibility:.visible) {
            Button(L10n.text("开始评测")) { Task { await draft.evaluate(session) } }
        }
    }
}
