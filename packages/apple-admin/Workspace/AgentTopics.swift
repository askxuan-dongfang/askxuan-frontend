import SwiftUI

/// A report uses the assistant's enabled capabilities. Core calculators already
/// contribute through the main topic schema; only extra tools extend the form.
struct AgentTopicScope {
    struct Option: Identifiable {
        let id: String
        let name: String
        var required = false
        var conditional = false
    }

    let code: String
    let title: String
    let chapters: [String]
    let requiredTools: [String]
    let bases: [Option]
    let skills: [Option]
    let tools: [Option]
    let enabled: Bool
    private let catalog: [AdminRecord]

    init(topic: AdminRecord, config: AdminRecord, catalog: [AdminRecord], bases: [AdminRecord]) {
        let code = topic.firstText("code")
        let required = topic["requiredToolCodes"] as? [String] ?? []
        self.code = code
        self.title = topic.firstText("title","code")
        self.chapters = topic["chapters"] as? [String] ?? []
        self.requiredTools = required
        self.catalog = catalog

        let selected = config["skills"] as? [AdminRecord] ?? []
        let active = selected.filter { $0["enabled"] as? Bool == true }
        let available = catalog.filter { entry in
            entry.firstText("sourceStatus") == "enabled" && active.contains { $0.firstText("code") == entry.firstText("code") }
        }
        self.skills = available.compactMap { row in
            let key = row.firstText("code")
            return key == code ? nil : Option(id: key, name: row.firstText("name","code"))
        }
        let calculators: [Option] = available.compactMap { row in
            let key = row.firstText("code")
            guard row["toolAvailable"] as? Bool == true, row["einoSupported"] as? Bool == true,
                  active.contains(where: { $0.firstText("code") == key && $0["useTool"] as? Bool == true }) else { return nil }
            return Option(id: key, name: row.firstText("name","code"), required: required.contains(key))
        }
        tools = calculators
        enabled = available.contains { $0.firstText("code") == code } && Set(required).isSubset(of: Set(calculators.map(\.id)))
        let bound = config["knowledgeEnabled"] as? Bool == true ? config["knowledgeBaseIds"] as? [String] ?? [] : []
        self.bases = bound.compactMap { id in
            let base = bases.first { $0.identifier == id }
            guard base?["enabled"] as? Bool != false else { return nil }
            return Option(id: id, name: base?.firstText("name","id") ?? id)
        }
    }

    func fields(for tools: [String]) -> [Option] {
        var result: [Option] = []
        var seen = Set<String>()
        for source in [code] + tools.filter({ !requiredTools.contains($0) }) {
            let schema = catalog.first { $0.firstText("code") == source }?["inputSchema"] as? AdminRecord
            for field in schema?["fields"] as? [AdminRecord] ?? [] {
                let key = field.firstText("key")
                guard !key.isEmpty, seen.insert(key).inserted else { continue }
                result.append(Option(id: key, name: field.firstText("label","key"),
                                     required: source == code && field["required"] as? Bool == true,
                                     conditional: source == code && field["requiredWhen"] is AdminRecord))
            }
        }
        return result
    }
}

struct AgentTopicPlan: Identifiable, Equatable {
    struct Extra: Identifiable, Equatable {
        let id: String
        var label: String
        var required: Bool

        init(_ row: AdminRecord) {
            id = row.firstText("key")
            label = row.firstText("label")
            required = row["required"] as? Bool == true
        }
    }

    let id: String
    var knowledge: [String]
    var skills: [String]
    private(set) var tools: [String]
    var required: [String]
    var extras: [Extra]
    var outline: String

    init(scope: AgentTopicScope, policy: AdminRecord?) {
        id = scope.code
        knowledge = policy?["knowledgeBaseIds"] as? [String] ?? (policy == nil ? scope.bases.map(\.id) : [])
        skills = policy?["skillCodes"] as? [String] ?? []
        let selected = policy?["toolCodes"] as? [String] ?? []
        tools = scope.requiredTools + selected.filter { !scope.requiredTools.contains($0) }
        required = policy?["requiredFields"] as? [String] ?? []
        extras = (policy?["additionalFields"] as? [AdminRecord] ?? []).map(Extra.init)
        outline = (policy?["chapters"] as? [String] ?? scope.chapters).joined(separator: "\n")
    }

    var chapters: [String] {
        outline.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    mutating func selectTool(_ key: String, selected: Bool, scope: AgentTopicScope) {
        guard !scope.requiredTools.contains(key) else { return }
        if selected {
            guard scope.tools.contains(where: { $0.id == key }), !tools.contains(key) else { return }
            tools.append(key)
        } else {
            tools.removeAll { $0 == key }
        }
        let available = Set(scope.fields(for: tools).map(\.id))
        required.removeAll { !available.contains($0) }
    }

    mutating func addField() {
        guard extras.count < 12 else { return }
        let key = "topic_" + UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "")
        extras.append(Extra(["key":key]))
    }

    func problem(in scope: AgentTopicScope) -> String? {
        guard scope.enabled, id == scope.code else { return "请先启用专题技能和必需的基础工具" }
        guard Set(knowledge).isSubset(of: Set(scope.bases.map(\.id))) else { return "请移除助手未启用的知识库" }
        guard Set(skills).isSubset(of: Set(scope.skills.map(\.id))) else { return "请移除未启用的附加技能" }
        guard Set(tools).isSubset(of: Set(scope.tools.map(\.id))) else { return "请移除助手未启用的计算工具" }
        let fields = Set(scope.fields(for: tools).map(\.id))
        guard Set(required).isSubset(of: fields) else { return "请移除已失效的必填资料" }
        guard extras.count <= 12 else { return "自定义资料最多 12 项" }
        var keys = fields
        for item in extras {
            let name = item.label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard (1...50).contains(name.unicodeScalars.count), !name.contains("\n"), !name.contains("\r") else {
                return "每个资料名称须填 1 至 50 字，请勿换行"
            }
            guard item.id.range(of: #"^topic_[a-z0-9_]{1,40}$"#, options: .regularExpression) != nil,
                  keys.insert(item.id).inserted else { return "资料标识冲突，请移除后重新添加" }
        }
        let lines = chapters
        guard (3...12).contains(lines.count) else { return "报告须有 3 至 12 个章节" }
        guard Set(lines).count == lines.count, lines.allSatisfy({ $0.unicodeScalars.count <= 60 && !$0.contains("#") }) else {
            return "章节标题不能重复，每项最多 60 字，不能包含 #"
        }
        return nil
    }

    func record(in scope: AgentTopicScope) throws -> AdminRecord {
        if let problem = problem(in: scope) { throw AdminIssue(problem) }
        let added: [AdminRecord] = extras.map { item in
            ["key":item.id, "label":item.label.trimmingCharacters(in: .whitespacesAndNewlines), "required":item.required]
        }
        return ["code":id, "knowledgeBaseIds":knowledge, "skillCodes":skills, "toolCodes":tools,
                "requiredFields":required, "additionalFields":added, "chapters":chapters]
    }
}

extension AgentDraft {
    func configureTopic(_ scope: AgentTopicScope, plan: AgentTopicPlan?) throws {
        guard !busy && !locked && !evaluating else { throw AdminIssue("请在当前试答或评测结束后修改") }
        var items = rows("topics")
        let index = items.firstIndex { $0.firstText("code") == scope.code }
        if let plan {
            let item = try plan.record(in: scope)
            if let index { items[index] = item } else { items.append(item) }
        } else if let index {
            items.remove(at: index)
        }
        // An absent topics key and a null value represent the same catalog defaults.
        // Preserve a server-provided empty array so undo returns to a clean draft.
        let original = workspace["draft"] as? AdminRecord
        if items.isEmpty && original?["topics"] == nil { set("topics", NSNull()) }
        else { set("topics", items) }
    }
}

struct AgentTopics: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var draft: AgentDraft
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var selection = ""
    @State private var editing: AgentTopicPlan?
    @State private var resetting = false
    @State private var failure = ""

    private var choice: AdminRecord? {
        draft.topics.first { $0.firstText("code") == selection } ??
            draft.topics.first { $0.firstText("code") == draft.skill } ?? draft.topics.first
    }
    private var locked: Bool { draft.busy || draft.locked || draft.evaluating }

    var body: some View {
        if let row = choice {
            let scope = AgentTopicScope(topic: row, config: draft.fields, catalog: draft.catalog, bases: draft.bases)
            let policy = draft.rows("topics").first { $0.firstText("code") == scope.code }
            let plan = AgentTopicPlan(scope: scope, policy: policy)
            Section {
                Picker(L10n.text("专题"), selection: Binding(get: { scope.code }, set: { selection = $0 })) {
                    ForEach(draft.topics, id: \.identifier) { topic in
                        Text(L10n.lookup(topic.firstText("title","code"))).tag(topic.firstText("code"))
                    }
                }.accessibilityIdentifier("agent.topic.choice").disabled(locked)
                if !scope.enabled {
                    Label(L10n.text("请先在「技能与工具」中启用该专题和必需的基础工具。"), systemImage: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                    NavigationLink(L10n.text("技能与工具"), value: "/ai/tools")
                }
                if !failure.isEmpty { Text(L10n.lookup(failure)).foregroundStyle(.red) }
                Button {
                    editing = plan
                } label: {
                    Label(L10n.lookup(policy == nil ? "自定义专题" : "编辑专题配置"), systemImage: "slider.horizontal.3")
                }.disabled(locked || !scope.enabled).accessibilityIdentifier("agent.topic.edit")
                if policy != nil {
                    Button(L10n.text("恢复专题默认"), role: .destructive) { resetting = true }
                        .disabled(locked).accessibilityIdentifier("agent.topic.reset")
                }
                if scope.enabled && draft.skill == scope.code && draft.kind == "report" {
                    NavigationLink(value: "/ai/debug") {
                        Label(L10n.text("试读当前专题"), systemImage: "text.book.closed")
                    }.disabled(locked)
                }
            } footer: {
                Text(L10n.lookup(policy == nil ? "正在使用默认配置。" : "自定义配置随助手一起保存，试读可使用未保存的修改。"))
            }
            .onChange(of: scope.code, initial: true) { _, code in
                guard !locked else { return }
                selection = code
                failure = ""
                if scope.enabled && (draft.kind != "report" || draft.skill != code) { draft.select(code, mode: "report") }
            }
            .sheet(item: $editing) { initial in
                AgentTopicEditor(scope: scope, initial: initial) { updated in
                    try draft.configureTopic(scope, plan: updated)
                    editing = nil
                }
            }
            .confirmationDialog(L10n.text("恢复本专题的默认配置？"), isPresented: $resetting, titleVisibility: .visible) {
                Button(L10n.text("恢复默认"), role: .destructive) {
                    do { try draft.configureTopic(scope, plan: nil) }
                    catch { failure = error.localizedDescription }
                }
            } message: {
                Text(L10n.text("本专题的自定义资料、章节及关联将从草稿中移除，其他专题保持不变。"))
            }
            Section {
                ForEach(plan.chapters.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(String(format:"%02d",index + 1)).monospacedDigit().foregroundStyle(Color("Jade"))
                        Text(L10n.lookup(plan.chapters[index]))
                    }
                }
            } header: { Text(L10n.text("报告章节")) }
            .animation(reduced ? nil : .easeOut(duration: 0.18), value: plan.chapters)
            if policy != nil {
                Section(L10n.text("已选配置")) {
                    summary("知识库", keys: plan.knowledge, options: scope.bases)
                    summary("附加技能", keys: plan.skills, options: scope.skills)
                    summary("MCP 与内置工具", keys: plan.tools, options: scope.tools)
                    let fields = scope.fields(for: plan.tools)
                    summary("必填资料", keys: fields.filter { $0.required || plan.required.contains($0.id) }.map(\.id), options: fields)
                    ForEach(plan.extras) { item in
                        LabeledContent(item.label, value: L10n.lookup(item.required ? "必填" : "选填"))
                    }
                    if let issue = plan.problem(in: scope) { Text(L10n.lookup(issue)).foregroundStyle(.orange) }
                }
            }
        } else {
            ContentUnavailableView {
                Label(L10n.text("暂无可配置的专题"), systemImage: "book.closed")
            } actions: {
                Button(L10n.text("重新加载")) {
                    Task { await draft.load(session); await draft.options(session, includeBases: true) }
                }
            }
        }
    }

    private func summary(_ label: String, keys: [String], options: [AgentTopicScope.Option]) -> some View {
        let names = keys.map { key in options.first { $0.id == key }?.name ?? key }
        return LabeledContent(L10n.lookup(label), value: names.isEmpty ? "—" : names.joined(separator: "、"))
    }
}

private struct AgentTopicEditor: View {
    let scope: AgentTopicScope
    let initial: AgentTopicPlan
    let apply: (AgentTopicPlan) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var plan: AgentTopicPlan
    @State private var failure = ""
    @State private var discard = false
    @State private var search = ""

    init(scope: AgentTopicScope, initial: AgentTopicPlan, apply: @escaping (AgentTopicPlan) throws -> Void) {
        self.scope = scope
        self.initial = initial
        self.apply = apply
        _plan = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.text("筛选知识库、技能或工具"), text: $search)
                        .autocorrectionDisabled()
                    options("知识库", choices: scope.bases, selected: $plan.knowledge)
                    options("附加技能", choices: scope.skills, selected: $plan.skills)
                    tools
                } footer: { Text(L10n.text("仅可选择助手已启用的项目。知识库留空时，本专题不检索知识库。")) }
                Section(L10n.text("必填资料")) {
                    let fields = scope.fields(for: plan.tools)
                    ForEach(fields) { field in
                        Toggle(isOn: membership(field.id, in: $plan.required, mandatory: field.required)) {
                            Text(L10n.lookup(field.name))
                            if field.conditional { Text(L10n.text("按条件必填")).foregroundStyle(.secondary) }
                        }.disabled(field.required)
                    }
                    unavailable(plan.required, options: fields) { key in plan.required.removeAll { $0 == key } }
                }
                Section {
                    ForEach($plan.extras) { $field in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField(L10n.text("资料名称"), text: $field.label)
                                .textFieldStyle(.roundedBorder)
                            HStack {
                                Toggle(L10n.text("必填"), isOn: $field.required).toggleStyle(.switch)
                                Spacer()
                                Button(role: .destructive) {
                                    let key = field.id
                                    plan.extras.removeAll { $0.id == key }
                                } label: {
                                    Label(L10n.text("移除资料"), systemImage: "trash")
                                }.labelStyle(.iconOnly).buttonStyle(.borderless)
                            }
                        }.padding(.vertical, 6)
                    }
                    Button { plan.addField() } label: { Label(L10n.text("添加自定义资料"), systemImage: "plus.circle") }
                        .disabled(plan.extras.count >= 12).accessibilityIdentifier("agent.topic.field.add")
                } header: { Text(L10n.text("自定义资料 \(plan.extras.count) / 12")) }
                .animation(reduced ? nil : .easeOut(duration: 0.18), value: plan.extras.map(\.id))
                Section {
                    TextField(L10n.text("每行一个章节标题"), text: $plan.outline, axis: .vertical)
                        .lineLimit(4...14).accessibilityIdentifier("agent.topic.chapters")
                } header: { Text(L10n.text("报告章节")) } footer: {
                    Text(L10n.text("每行一个标题，按报告顺序填写 3 至 12 章，每章标题最多 60 字。"))
                }
                if let problem = plan.problem(in: scope) {
                    Label(L10n.lookup(problem), systemImage: "exclamationmark.circle").foregroundStyle(.red)
                }
                if !failure.isEmpty { Text(L10n.lookup(failure)).foregroundStyle(.red) }
            }
            .formStyle(.grouped).navigationTitle(L10n.lookup(scope.title))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("取消")) { if initial == plan { dismiss() } else { discard = true } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.text("加入草稿")) {
                        do { try apply(plan) } catch { failure = error.localizedDescription }
                    }.disabled(plan.problem(in: scope) != nil).accessibilityIdentifier("agent.topic.apply")
                }
            }
            .confirmationDialog(L10n.text("放弃未保存修改？"), isPresented: $discard, titleVisibility: .visible) {
                Button(L10n.text("放弃修改"), role: .destructive) { dismiss() }
            }
        }
        .interactiveDismissDisabled(plan != initial)
        #if os(macOS)
        .frame(minWidth: 510, idealWidth: 600, minHeight: 480, idealHeight: 690)
        #else
        .presentationDragIndicator(.visible)
        #endif
    }

    private func membership(_ key: String, in values: Binding<[String]>, mandatory: Bool = false) -> Binding<Bool> {
        Binding(get: { mandatory || values.wrappedValue.contains(key) }, set: { enabled in
            if mandatory { return }
            if enabled && !values.wrappedValue.contains(key) { values.wrappedValue.append(key) }
            if !enabled { values.wrappedValue.removeAll { $0 == key } }
        })
    }

    private func matches(_ option: AgentTopicScope.Option) -> Bool {
        search.isEmpty || option.name.localizedCaseInsensitiveContains(search) || option.id.localizedCaseInsensitiveContains(search)
    }

    private func options(_ title: String, choices: [AgentTopicScope.Option], selected: Binding<[String]>) -> some View {
        DisclosureGroup(L10n.lookup(title) + " · \(selected.wrappedValue.count)") {
            let visible = choices.filter(matches)
            if visible.isEmpty { Text(L10n.text("暂无可选项")).foregroundStyle(.secondary) }
            ForEach(visible) { option in
                Toggle(L10n.lookup(option.name), isOn: membership(option.id, in: selected))
            }
            unavailable(selected.wrappedValue, options: choices) { key in selected.wrappedValue.removeAll { $0 == key } }
        }
    }

    private var tools: some View {
        DisclosureGroup(L10n.text("MCP 与内置工具 · \(plan.tools.count)")) {
            let visible = scope.tools.filter(matches)
            if visible.isEmpty { Text(L10n.text("暂无可选项")).foregroundStyle(.secondary) }
            ForEach(visible) { tool in
                Toggle(isOn: Binding(get: { plan.tools.contains(tool.id) }, set: { enabled in
                    plan.selectTool(tool.id, selected: enabled, scope: scope)
                })) {
                    Text(L10n.lookup(tool.name))
                    if tool.required { Text(L10n.text("基础工具，必须保留")) }
                }.disabled(tool.required)
            }
            unavailable(plan.tools, options: scope.tools) { key in plan.selectTool(key, selected: false, scope: scope) }
        }
    }

    private func unavailable(_ selected: [String], options: [AgentTopicScope.Option], remove: @escaping (String) -> Void) -> some View {
        let missing = selected.filter { key in !options.contains { $0.id == key } }
        return ForEach(missing, id: \.self) { key in
            HStack {
                Text(key + " · " + L10n.text("已失效")).foregroundStyle(.orange)
                Spacer()
                Button(L10n.text("移除"), role: .destructive) { remove(key) }.buttonStyle(.borderless)
            }
        }
    }
}
