import SwiftUI
import UniformTypeIdentifiers

struct AgentTrialView: View {
    @EnvironmentObject private var draft:AgentDraft
    @EnvironmentObject private var navigation:AdminNavigation
    @ObservedObject var session:AdminSession
    let comparing:Bool
    @State private var pickImage = false
    @State private var formError = ""
    @State private var issue:Operation?
    @State private var sample:EvaluationSample?
    @State private var feedbackSaved = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    private let engines = ["harness":"用户端问答","classic":"原问事流程","report":"专题试读","eino":"Eino 多步验证"]
    private let labels = ["running":"执行中","pending":"等待执行","queued":"排队中","completed":"已完成",
                          "failed":"执行失败","cancelled":"已停止","expired":"已过期","awaiting_input":"待补充资料"]
    private var enabled: [String] { draft.enabled }
    private var fields: [AdminRecord] { draft.visibleInputs }

    var body: some View {
        Group {
            if comparing && draft.result.isEmpty {
                Section {
                    Label(L10n.text("先用未保存的配置完成一次试答，再用相同资料对照线上版本。"),systemImage:"rectangle.split.2x1")
                    Button(L10n.text("去试答")) { navigation.show("/ai/debug") }
                }
            } else if !comparing {
                controls
            }
            if !draft.trialError.isEmpty || !formError.isEmpty {
                Text(formError.isEmpty ? draft.trialError : formError).foregroundStyle(.red).textSelection(.enabled)
            }
            if !draft.result.isEmpty {
                if draft.pending {
                    clarification
                } else if !draft.current && !draft.locked {
                    Label(L10n.text("输入或配置已变更，以下为上次结果。"),systemImage:"clock.arrow.circlepath").foregroundStyle(.secondary)
                }
                answer(draft.result,title:draft.result.firstText("source") == "preview" ? "草稿试答" : "试答结果")
                if !draft.live.isEmpty { answer(draft.live,title:"线上版本") }
                if draft.canCompare && draft.live.isEmpty {
                    Button(L10n.text("用本次资料对比线上版本")) {
                        draft.operate(.compare,session:session)
                        if !comparing { navigation.show("/ai/comparison") }
                    }.managementTab(selected:true)
                }
                if !draft.locked {
                    HStack {
                        if draft.canAddExample {
                            Button(L10n.text("加入评测集")) {
                                do {
                                    sample = EvaluationSample(skill:draft.skill,question:draft.question,inputs:try draft.entered())
                                } catch { formError = error.localizedDescription }
                            }
                        }
                        Spacer()
                        Button(L10n.text("记录问题")) {
                            issue = Operation("记录试答问题","POST",draft.root+"/feedback",
                                              [.init("category",.pick(["incorrect","citation","irrelevant","unclear","safety","other"]),"问题类型"),
                                               .init("note",.memo,"问题说明")],fixed:["debugId":draft.result.identifier])
                        }
                    }.buttonStyle(.borderless)
                    if feedbackSaved { Label(L10n.text("问题已记录"),systemImage:"checkmark.circle") }
                }
            }
            if draft.running || draft.pending {
                HStack {
                    if draft.processing { ProgressView().controlSize(.small) }
                    else { Button(L10n.text("重新获取状态")) { draft.operate(.refresh,session:session) } }
                    Spacer()
                    Button(L10n.text("停止本次执行"),role:.destructive) { draft.operate(.stop,session:session) }
                        .disabled(draft.pending && draft.processing)
                }.buttonStyle(.borderless)
            }
        }
        .sheet(item:$issue) { action in OperationsEditor(session:session,action:action) { _ in feedbackSaved = true } }
        .sheet(item:$sample) { item in EvaluationForm(sample:item) }
    }

    @ViewBuilder private var controls: some View {
        Section {
            Picker(L10n.text("技能"),selection:Binding(get:{draft.skill},set:{draft.select($0)})) {
                if enabled.isEmpty { Text(L10n.text("暂无已启用技能")).tag("") }
                ForEach(enabled,id:\.self) { code in Text(draft.skillName(code)).tag(code) }
            }
            Picker(L10n.text("试答方式"),selection:Binding(get:{draft.kind},set:{draft.select(draft.skill,mode:$0)})) {
                ForEach(draft.modes,id:\.self) { mode in Text(L10n.lookup(engines[mode] ?? mode)).tag(mode) }
            }
            TextField(L10n.lookup(draft.kind == "report" ? "本次关注（选填）" : "输入测试问题"),text:$draft.question,axis:.vertical)
                .lineLimit(3...10)
                .accessibilityIdentifier("agent.question")
        }.disabled(draft.locked)
        if draft.customInputs != nil || !fields.isEmpty {
            Section {
                if draft.customInputs != nil {
                    TextEditor(text:Binding(get:{ draft.customInputs ?? "" },set:{ draft.customInputs = $0 }))
                        .font(.body.monospaced()).frame(minHeight:125)
                } else {
                    ForEach(fields.indices,id:\.self) { index in
                        let field = fields[index]
                        let key = field.firstText("key")
                        let required = field["required"] as? Bool == true || draft.matches(field["requiredWhen"])
                        let supplement = draft.supplements.contains { $0.firstText("key") == key }
                        AgentInput(field:field,required:required,value:Binding(get:{draft.inputs[key] ?? ""},set:{draft.inputs[key] = $0}))
                            .disabled(draft.pending && !supplement)
                    }
                }
            } header: {
                HStack {
                    Text(L10n.lookup(draft.customInputs == nil ? "测试资料" : "测试资料 · JSON"))
                    Spacer()
                    if !draft.pending {
                        Button(L10n.text("填写示例")) { fillSample() }.buttonStyle(.borderless)
                    }
                }
            }.disabled(draft.running || draft.processing)
        }
        if draft.kind == "report" && draft.skill == "face_palm" {
            Section {
                Button { pickImage = true } label: {
                    Label(L10n.lookup(draft.photo == nil ? "选择测试图片" : "替换测试图片"),systemImage:"photo")
                }
                if draft.photo != nil { Button(L10n.text("移除图片"),role:.destructive) { draft.photo = nil } }
            } footer: { Text(L10n.text("仅使用获授权的测试图片，JPG 或 PNG，最大 520 KB。")) }
            .disabled(draft.locked)
            .fileImporter(isPresented:$pickImage,allowedContentTypes:[.png,.jpeg]) { result in
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let attrs = try url.resourceValues(forKeys:[.fileSizeKey,.contentTypeKey])
                    guard let size = attrs.fileSize, 0 < size && size <= 520*1024,
                          let type = attrs.contentType, [.png,.jpeg].contains(type),
                          let mime = type.preferredMIMEType else { throw AdminIssue("请选择 520 KB 以内的 JPG 或 PNG") }
                    draft.photo = "data:\(mime);base64," + (try Data(contentsOf:url)).base64EncodedString()
                    formError = ""
                } catch { formError = error.localizedDescription }
            }
        }
        if !draft.pending {
            Section {
                Button {
                    feedbackSaved = false
                    formError = ""
                    draft.operate(.start,session:session)
                } label: {
                    HStack {
                        if draft.processing { ProgressView().controlSize(.small) }
                        Text(L10n.lookup(draft.needsPreview ? "试答当前草稿" : "开始试答"))
                    }.frame(maxWidth:.infinity,minHeight:32)
                }
                .managementTab(selected:true)
                .disabled(draft.locked || draft.busy || draft.skill.isEmpty ||
                          (draft.kind != "report" && draft.question.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty))
                .accessibilityIdentifier("agent.trial.start")
            }
        }
    }

    @ViewBuilder private var clarification: some View {
        Section {
            let note = draft.result.firstText("clarification")
            if !note.isEmpty { Text(note).textSelection(.enabled) }
            if comparing {
                Button(L10n.text("前往试答补充资料")) { navigation.show("/ai/debug") }
            } else {
                Button(L10n.text("补充并继续")) { draft.operate(.resume,session:session) }
                    .managementTab(selected:true).disabled(draft.processing)
                    .accessibilityIdentifier("agent.trial.resume")
            }
        } header: { Label(L10n.text("待补充资料"),systemImage:"text.bubble") }
    }

    private func answer(_ run:AdminRecord,title:String) -> some View {
        let status = run.firstText("status")
        let body = run.firstText("result","summary","error")
        return Section {
            if !body.isEmpty {
                Text(body).textSelection(.enabled).lineSpacing(5).fixedSize(horizontal:false,vertical:true)
            }
            if !run.firstText("error").isEmpty && body != run.firstText("error") {
                Text(run.firstText("error")).foregroundStyle(.red)
            }
            DisclosureGroup(L10n.text("执行详情")) {
                RecordFields(data:run,excluding:["id","interruptId","result","error","source","status","clarification","clarificationFields"])
            }
        } header: {
            HStack {
                Text(L10n.lookup(title))
                Spacer()
                Text(L10n.lookup(labels[status] ?? status)).foregroundStyle(Color("Jade"))
                    .contentTransition(reduced ? .identity : .opacity)
            }
        }
    }

    private func fillSample() {
        let samples = ["name":"示例用户","birthDate":"1990-01-02","birthTime":"12:30","gender":"male",
                       "calendarType":"solar","question":"合成资料验证","hourIndex":"7","eventTime":"2026-09-29T12:30",
                       "targetDate":"2026-09-29","spread":"three","method":"number","timeBasis":"beijing",
                       "numbers":"12 34 56","pairNumbers":"12 34","tripleNumbers":"12 34 56","meihuaMethod":"time",
                       "movingLine":"3","lunarMonth":"8","lunarDay":"19","yearPillar":"己巳","monthPillar":"丙子",
                       "dayPillar":"丁卯","hourPillar":"甲辰","event":"嫁娶","feeling":"着急","dream":"梦见赶车","surname":"李"]
        draft.customInputs = nil
        for field in draft.allInputs {
            let key = field.firstText("key")
            let options = field["options"] as? [AdminRecord] ?? []
            if let proposed = samples[key], options.isEmpty || options.contains(where: { $0.firstText("value") == proposed }) {
                draft.inputs[key] = proposed
            } else if let defaultValue = field["defaultValue"] as? String { draft.inputs[key] = defaultValue }
            else if key.hasPrefix("topic_") && field["required"] as? Bool == true { draft.inputs[key] = "合成测试资料" }
        }
    }
}

private struct AgentInput:View {
    let field:AdminRecord
    let required:Bool
    @Binding var value:String
    var body:some View {
        let options = field["options"] as? [AdminRecord] ?? []
        let label = L10n.lookup(field.firstText("label","key")) + (required ? " *" : "")
        let hint = field.firstText("helpText")
        VStack(alignment:.leading,spacing:6) {
            if !options.isEmpty {
                Picker(label,selection:$value) {
                    Text(L10n.text("请选择")).tag("")
                    ForEach(options.indices,id:\.self) { i in
                        Text(L10n.lookup(options[i].firstText("label","value"))).tag(options[i].firstText("value"))
                    }
                }
            } else {
                Text(label).font(.subheadline.weight(.medium))
                let placeholder = ["date":"YYYY-MM-DD","time":"HH:mm","datetime":"YYYY-MM-DDTHH:mm"][field.firstText("type")] ?? ""
                TextField(placeholder,text:$value,axis:.vertical)
                    .lineLimit(field.firstText("type") == "floorplan" ? 4...20 : 1...6)
                    .textFieldStyle(.roundedBorder)
            }
            if !hint.isEmpty { Text(L10n.lookup(hint)).font(.caption).foregroundStyle(.secondary) }
        }
        .accessibilityIdentifier("agent.input."+field.firstText("key"))
    }
}
