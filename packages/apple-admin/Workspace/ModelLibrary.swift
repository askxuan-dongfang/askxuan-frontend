import SwiftUI

// The server may bind one library row to different language and document identifiers.
struct ModelLibraryDirectory: Decodable {
    static let root = "/ai/admin/model-library"
    static let knowledge = "/ai/admin/knowledge-models"

    enum Use: String, CaseIterable, Identifiable {
        case chat, catalogTranslation, vision, embedding, rerank, document
        var id: String { rawValue }
        var title: String {
            switch self {
            case .chat: "聊天"
            case .catalogTranslation: "目录翻译"
            case .vision: "图片理解"
            case .embedding: "建索引 · Embedding"
            case .rerank: "重排 · Rerank"
            case .document: "文档理解"
            }
        }
        var hint: String {
            switch self {
            case .chat: "信众未选模型时使用，智能体已发布的指定模型优先。"
            case .catalogTranslation: "用于目录英文翻译，留空时沿用默认文本模型。"
            case .vision: "仅可选支持图片输入的模型。"
            case .embedding: "新建知识库时使用，已有索引保留原模型。"
            case .rerank: "用于检索验证。智能体重排策略需在草稿里另行发布。"
            case .document: "新知识库、实体抽取和 Wiki 生成的初始选择。"
            }
        }
    }

    static func providerName(_ key: String) -> String {
        switch key {
        case "opencode_go": "OpenCode Go"
        case "deepseek": "DeepSeek"
        case "volcengine": L10n.text("火山方舟")
        case "openai_compatible", "openai": L10n.text("OpenAI 兼容")
        case "generic": L10n.text("通用接口")
        case "aliyun": L10n.text("阿里云")
        case "": L10n.text("未注明供应商")
        default: key
        }
    }

    struct Entry: Decodable, Identifiable {
        let id, name, model, provider, baseUrl, kind, source: String
        let dimension, contextWindow, maxOutputTokens: Int
        let bindings: [String: String]
        var rowKey: String { kind + ":" + id }
        var providerTitle: String { ModelLibraryDirectory.providerName(provider) }
        var title: String { name == model || name.isEmpty ? model : name + " · " + model }
        var sourceTitle: String {
            switch source {
            case "builtin": L10n.text("部署预置")
            case "legacy": L10n.text("原有连接")
            case "registered": L10n.text("已登记")
            case "knowledge": L10n.text("知识模型")
            default: ""
            }
        }
        var removable: Bool { source == "registered" || source == "knowledge" }
        var endpoint: String {
            let root = kind == "language" ? ModelLibraryDirectory.root : ModelLibraryDirectory.knowledge
            let encoded = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? ""
            return root + "/" + encoded
        }
        func binding(_ use: Use) -> String { bindings[use.rawValue] ?? "" }
        func matches(_ query: String, provider: String, role: String) -> Bool {
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            return (provider.isEmpty || providerTitle == provider) &&
                (role.isEmpty || bindings[role]?.isEmpty == false) &&
                (term.isEmpty || [name, id, model, self.provider, providerTitle].joined(separator: " ").localizedCaseInsensitiveContains(term))
        }
    }

    struct Selection: Equatable {
        var uses: [String: String]
        var customers: [String]?
        func payload(revision: Int64) -> [String: Any] {
            var body: [String: Any] = ["uses": uses, "revision": revision]
            // Omission preserves older servers. An explicit [] asks to restore Auto.
            if let customers { body["customerModelIds"] = customers }
            return body
        }
    }

    let list: [Entry]
    let uses: [String: String]
    let revision: Int64
    let writable: Bool
    let defaultChat: String
    let warnings: [String]
    let customerModelIds: [String]?
    let suppliers: [String]?
    var selection: Selection {
        Selection(uses: Dictionary(uniqueKeysWithValues: Use.allCases.map { ($0.rawValue, uses[$0.rawValue] ?? "") }),
                  customers: customerModelIds)
    }
    var providers: [String] { Set(list.map(\.providerTitle)).sorted() }

    func options(_ use: Use, search: String = "") -> [Entry] {
        list.filter { $0.matches(search, provider: "", role: use.rawValue) }
    }
}

struct ModelLibraryDraft: Equatable {
    struct Discovered: Decodable, Identifiable {
        let id, name: String
        let contextWindow, maxOutputTokens: Int
        let supportsVision: Bool
    }
    static let ark = "https://ark.cn-beijing.volces.com/api/v3"
    static let go = "https://opencode.ai/inference/go/openai/v1"
    var kind = "language"
    var provider = "volcengine"
    var name = ""
    var model = ""
    var baseUrl = Self.ark
    var reuseConnection = ""
    var supportsVision = false
    var contextWindow = 0
    var maxOutputTokens = 0
    var dimension = 512

    var language: Bool { kind == "language" }
    var openCode: Bool { language && provider == "opencode_go" }
    var protocols: [String] {
        if language { return ["volcengine", "deepseek", "opencode_go", "openai_compatible"] }
        return kind == "Rerank" ? ["generic", "aliyun"] : ["openai", "generic", "aliyun"]
    }

    mutating func setKind(_ value: String) {
        self = Self()
        kind = value
        if !language { provider = kind == "Rerank" ? "generic" : "openai"; baseUrl = "" }
    }

    mutating func changeProvider(_ value: String) {
        if openCode || value == "opencode_go" { name = ""; model = "" }
        provider = value
        reuseConnection = ""
        baseUrl = ["opencode_go": Self.go, "deepseek": "https://api.deepseek.com", "volcengine": Self.ark][value] ?? ""
    }

    func canSubmit(key: String, discovered: Discovered?) -> Bool {
        guard !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, model.count <= 100, name.count <= 120,
              let url = URL(string: baseUrl), url.scheme == "https", url.host?.isEmpty == false,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else { return false }
        if !language { return kind != "Embedding" || (1...8192).contains(dimension) }
        guard !key.isEmpty || !reuseConnection.isEmpty else { return false }
        if openCode { return !key.isEmpty && discovered?.id == model && baseUrl == Self.go }
        return (contextWindow == 0 || (32768...1048576).contains(contextWindow)) &&
            (maxOutputTokens == 0 || (64...32768).contains(maxOutputTokens))
    }

    func payload(key: String, discovered: Discovered?, revision: Int64) -> [String: Any] {
        if language {
            let details = openCode ? discovered : nil
            return ["name": name, "model": model, "provider": provider, "baseUrl": baseUrl,
                    "apiKey": reuseConnection.isEmpty ? key : "", "reuseConnection": reuseConnection,
                    "supportsVision": details?.supportsVision ?? supportsVision,
                    "contextWindow": details?.contextWindow ?? contextWindow,
                    "maxOutputTokens": details?.maxOutputTokens ?? maxOutputTokens, "revision": revision]
        }
        return ["name": model, "displayName": name, "type": kind, "baseUrl": baseUrl,
                "apiKey": key, "provider": provider, "dimension": dimension]
    }

    static func supplierPayload(provider: String, revision: Int64, saved: Bool, reuse: String, key: String) -> [String: Any] {
        var body: [String: Any] = ["provider": provider, "revision": revision]
        if !saved {
            if !reuse.isEmpty { body["reuseConnection"] = reuse }
            else if !key.isEmpty { body["apiKey"] = key }
        }
        return body
    }
}

private typealias DirectoryData = ModelLibraryDirectory

private extension AdminSession {
    // Keep authorization and session renewal in AdminSession, with the same per-action timeouts as the web console.
    func libraryCall(_ method: String, _ path: String, body: [String: Any]? = nil, seconds: TimeInterval = 35) async throws -> Data {
        guard roles.contains("platform_super") else { throw AdminIssue("无权管理模型库") }
        var request = authorizedRequest(path)
        request.httpMethod = method
        request.timeoutInterval = seconds
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, _) = try await send(request, asJSON: true)
        return data
    }
}

private struct LibraryReply<Value: Decodable>: Decodable {
    let data: Value
}

struct NativeModelLibrary: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var directory: DirectoryData?
    @State private var query = ""
    @State private var supplier = ""
    @State private var role = ""
    @State private var notice = ""
    @State private var issue = ""
    @State private var busy = false
    @State private var mode: Mode?
    @State private var deletion: DirectoryData.Entry?
    @State private var tab = 0
    private enum Mode: Identifiable {
        case add, supplier, defaults, test(DirectoryData.Entry)
        var id: String {
            switch self {
            case .add: "add"
            case .supplier: "supplier"
            case .defaults: "uses"
            case .test(let entry): entry.rowKey
            }
        }
    }

    var body: some View {
        Form {
            if busy { ProgressView(L10n.text("正在加载模型库")) }
            if !issue.isEmpty {
                Section {
                    Text(issue).foregroundStyle(.red)
                    Button(L10n.text("重新加载")) { Task { await reload() } }
                }
            }
            if !notice.isEmpty { Label(notice, systemImage: "checkmark.circle").foregroundStyle(.secondary) }
            if let directory {
                Section {
                    ForEach(directory.warnings, id: \.self) { warning in
                        Label(L10n.lookup(warning), systemImage: "exclamationmark.triangle")
                    }
                    if !directory.writable { Label(L10n.text("当前配置只读"), systemImage: "lock") }
                    Picker(L10n.text("模型库"), selection: $tab) {
                        Text(L10n.text("已添加模型")).tag(0)
                        Text(L10n.text("默认用途")).tag(1)
                    }.pickerStyle(.segmented)
                }
                if tab == 0 { rows(directory) } else { defaults(directory) }
            }
            if session.canOpen("/ai/connections/legacy") {
                Button(L10n.text("原有连接与运行参数")) { navigation.show("/ai/connections/legacy") }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .animation(reduced ? nil : .easeInOut(duration: 0.18), value: tab)
        .disabled(busy)
        .toolbar {
            ToolbarItem {
                Button(L10n.text("刷新模型库"), systemImage: "arrow.clockwise") { Task { await reload() } }
                    .disabled(busy)
            }
        }
        .task(id: session.userID) { directory = nil; await reload() }
        .onChange(of: navigation.revision) { _, _ in
            if mode == nil { Task { await reload() } }
        }
        .refreshable { await reload() }
        .sheet(item: $mode) { mode in
            if let directory {
                switch mode {
                case .test(let entry): LibraryCheck(session: session, entry: entry)
                case .defaults:
                    LibraryUses(session: session, directory: directory) { finished($0) }
                case .add, .supplier:
                    LibraryAddition(session: session, directory: directory, importing: mode.id == "supplier") { finished($0) }
                }
            }
        }
        .confirmationDialog(L10n.text("删除模型？"), isPresented: Binding(
            get: { deletion != nil }, set: { if !$0 { deletion = nil } }
        ), titleVisibility: .visible, presenting: deletion) { entry in
            Button(L10n.text("删除"), role: .destructive) { Task { await remove(entry) } }
            Button(L10n.text("取消"), role: .cancel) {}
        } message: { entry in
            Text(L10n.text("删除“\(entry.name)”？当前配置和历史配置引用的模型会保留。"))
        }
    }

    @ViewBuilder private func rows(_ data: DirectoryData) -> some View {
        let visible = data.list.filter { $0.matches(query, provider: supplier, role: role) }
        Section {
            TextField(L10n.text("搜索模型名称或 ID"), text: $query)
            Picker(L10n.text("供应商"), selection: $supplier) {
                Text(L10n.text("全部供应商")).tag("")
                ForEach(data.providers, id: \.self) { Text($0).tag($0) }
            }
            Picker(L10n.text("筛选模型用途"), selection: $role) {
                Text(L10n.text("全部用途")).tag("")
                ForEach(DirectoryData.Use.allCases) { Text(L10n.lookup($0.title)).tag($0.id) }
            }
            if data.writable {
                Button(L10n.text("添加模型"), systemImage: "plus") { mode = .add }
                if data.suppliers != nil {
                    Button(L10n.text("导入供应商模型"), systemImage: "square.and.arrow.down") { mode = .supplier }
                }
            }
        }
        Section(L10n.text("已添加模型") + " · \(visible.count)") {
            if visible.isEmpty { Text(L10n.text("尚无匹配模型，请添加模型或调整筛选")).foregroundStyle(.secondary) }
            ForEach(visible, id: \.rowKey) { entry in
                entryRow(entry, data: data)
            }
        }
    }

    private func entryRow(_ entry: DirectoryData.Entry, data: DirectoryData) -> some View {
        let roles = DirectoryData.Use.allCases.filter { !entry.binding($0).isEmpty }
        let defaults = roles.filter { data.uses[$0.rawValue] == entry.binding($0) }
        return VStack(alignment: .leading, spacing: 8) {
            Text(entry.title).font(.headline).textSelection(.enabled)
            Text([entry.providerTitle, entry.sourceTitle].filter { !$0.isEmpty }.joined(separator: " · "))
                .foregroundStyle(.secondary)
            LabeledContent(L10n.text("可用用途"), value: roles.map { L10n.lookup($0.title) }.joined(separator: "、"))
            if !defaults.isEmpty {
                LabeledContent(L10n.text("已设默认"), value: defaults.map { L10n.lookup($0.title) }.joined(separator: "、"))
            }
            if entry.dimension > 0 { LabeledContent(L10n.text("向量维度"), value: entry.dimension.formatted()) }
            if entry.contextWindow > 0 { LabeledContent(L10n.text("上下文容量"), value: entry.contextWindow.formatted()) }
            if entry.maxOutputTokens > 0 { LabeledContent(L10n.text("输出上限"), value: entry.maxOutputTokens.formatted()) }
            HStack {
                Button(L10n.text("测试连接")) { mode = .test(entry) }
                Spacer()
                if entry.removable && data.writable {
                    Button(L10n.text("删除"), role: .destructive) { deletion = entry }
                }
            }.buttonStyle(.borderless)
        }.padding(.vertical, 6)
    }

    @ViewBuilder private func defaults(_ data: DirectoryData) -> some View {
        Section {
            ForEach(DirectoryData.Use.allCases) { use in
                let selected = data.uses[use.id] ?? ""
                let entry = data.options(use).first { $0.binding(use) == selected }
                LabeledContent(L10n.lookup(use.title), value: entry?.title ?? (selected.isEmpty ? data.fallback(use) : selected))
            }
            if let customerIDs = data.customerModelIds {
                let names = customerIDs.map { id in data.options(.chat).first { $0.binding(.chat) == id }?.title ?? id }
                LabeledContent(L10n.text("信众问事模型"), value: names.isEmpty ? L10n.text("Auto · 跟随默认模型") : names.joined(separator: "、"))
            }
            if data.writable { Button(L10n.text("编辑默认用途")) { mode = .defaults } }
        }
    }

    private func finished(_ result: String) {
        mode = nil
        notice = result
        Task { await reload() }
    }

    private func reload() async {
        guard !busy else { return }
        busy = true; issue = ""
        defer { busy = false }
        do {
            let bytes = try await session.libraryCall("GET", DirectoryData.root)
            let response = try JSONDecoder().decode(LibraryReply<DirectoryData>.self, from: bytes)
            try Task.checkCancellation()
            directory = response.data
            if !response.data.providers.contains(supplier) { supplier = "" }
        } catch { if !Task.isCancelled { issue = error.localizedDescription } }
    }

    private func remove(_ entry: DirectoryData.Entry) async {
        guard !busy, let directory, directory.writable, entry.removable else { return }
        busy = true; issue = ""; notice = ""
        do {
            let body = entry.kind == "language" ? ["revision": directory.revision] : nil
            _ = try await session.libraryCall("DELETE", entry.endpoint, body: body)
            busy = false
            finished(L10n.text("模型已删除"))
        } catch { issue = error.localizedDescription; busy = false }
    }
}

private extension ModelLibraryDirectory {
    func fallback(_ role: Use) -> String {
        if role == .chat { return defaultChat.isEmpty ? L10n.text("沿用原有连接") : defaultChat }
        return role == .catalogTranslation ? L10n.text("沿用默认文本模型") : L10n.text("不指定默认模型")
    }
}

private struct LibraryCheck: View {
    @ObservedObject var session: AdminSession
    let entry: DirectoryData.Entry
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var result: Probe?
    @State private var elapsed = 0
    @State private var error = ""

    struct Probe: Decodable {
        struct Observation: Decodable { let dimension, result_count: Int? }
        let ok: Bool
        let observations: Observation?
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(entry.title).font(.headline)
                    Text(entry.providerTitle).foregroundStyle(.secondary)
                    Text(L10n.text("测试会发送内置样例。")).font(.footnote)
                }
                Section {
                    if busy { ProgressView(L10n.text("正在发送测试请求…")) }
                    else {
                        let success = result?.ok == true
                        Label(success ? L10n.text("连接成功") : L10n.text("连接失败"), systemImage: success ? "checkmark.circle" : "xmark.circle")
                            .foregroundStyle(success ? Color.green : Color.red)
                        if !error.isEmpty { Text(error) }
                        LabeledContent(L10n.text("请求耗时"), value: "\(elapsed) ms")
                        if let size = result?.observations?.dimension, size > 0 { LabeledContent(L10n.text("返回向量维度"), value: "\(size)") }
                        if let count = result?.observations?.result_count, count > 0 { LabeledContent(L10n.text("返回条数"), value: "\(count)") }
                        Button(L10n.text("重新测试")) { Task { await test() } }
                    }
                }
            }.formStyle(.grouped).workspaceTitle(L10n.text("模型连接测试"))
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L10n.text("关闭")) { dismiss() } } }
        }
        .task { await test() }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 360)
        #endif
    }

    private func test() async {
        guard !busy else { return }
        busy = true; error = ""; result = nil
        let start = ContinuousClock.now
        defer {
            let time = start.duration(to: .now).components
            elapsed = Int(time.seconds * 1000 + time.attoseconds / 1_000_000_000_000_000)
            busy = false
        }
        do {
            let data = try await session.libraryCall("POST", entry.endpoint + "/test", body: [:], seconds: 45)
            result = try JSONDecoder().decode(LibraryReply<Probe>.self, from: data).data
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}

private struct LibraryUses: View {
    @ObservedObject var session: AdminSession
    let directory: DirectoryData
    let saved: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: DirectoryData.Selection
    @State private var busy = false
    @State private var discard = false
    @State private var issue = ""
    @State private var search = ""
    private var dirty: Bool { selection != directory.selection }

    init(session: AdminSession, directory: DirectoryData, saved: @escaping (String) -> Void) {
        self.session = session
        self.directory = directory
        self.saved = saved
        _selection = State(initialValue: directory.selection)
    }

    var body: some View {
        NavigationStack {
            Form {
                if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
                Section {
                    TextField(L10n.text("搜索模型名称或 ID"), text: $search)
                }
                ForEach(DirectoryData.Use.allCases) { use in
                    Section {
                        usePicker(use)
                    } footer: {
                        Text(L10n.lookup(use.hint))
                    }
                }
                if let selected = selection.customers {
                    Section {
                        Button(L10n.text("Auto · 跟随默认模型")) { selection.customers = [] }
                            .disabled(selected.isEmpty)
                        ForEach(directory.options(.chat, search: search), id: \.rowKey) { entry in
                            let id = entry.binding(.chat)
                            Toggle(isOn: Binding(get: { selected.contains(id) }, set: { enabled in
                                var ids = selection.customers ?? []
                                ids.removeAll { $0 == id }
                                if enabled { ids.append(id) }
                                selection.customers = ids
                            })) {
                                Text(entry.title)
                                Text(entry.providerTitle).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        ForEach(selected.filter { id in !directory.options(.chat).contains { $0.binding(.chat) == id } }, id: \.self) { id in
                            Button(L10n.text("移除不可用模型") + " · " + id, role: .destructive) { selection.customers?.removeAll { $0 == id } }
                        }
                    } header: {
                        Text(L10n.text("信众问事模型") + " · \(selected.count)")
                    } footer: {
                        Text(L10n.text("选一款固定使用，选多款由 Auto 按文字或图片选择。"))
                    }
                }
            }
            .formStyle(.grouped)
            .workspaceTitle(L10n.text("默认用途"))
            .disabled(busy)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("取消")) { if dirty { discard = true } else { dismiss() } }.disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.text("保存")) { Task { await save() } }.disabled(busy || !dirty || !directory.writable)
                }
            }
            .overlay { if busy { ProgressView() } }
            .confirmationDialog(L10n.text("放弃未保存的用途选择？"), isPresented: $discard, titleVisibility: .visible) {
                Button(L10n.text("放弃修改"), role: .destructive) { dismiss() }
                Button(L10n.text("继续编辑"), role: .cancel) {}
            }
        }.interactiveDismissDisabled(dirty || busy)
        #if os(macOS)
        .frame(minWidth: 540, minHeight: 560)
        #endif
    }

    private func usePicker(_ use: DirectoryData.Use) -> some View {
        let current = selection.uses[use.id] ?? ""
        let matches = directory.options(use).filter {
            $0.binding(use) == current || $0.matches(search, provider: "", role: use.id)
        }
        return Picker(L10n.lookup(use.title), selection: Binding(
            get: { selection.uses[use.id] ?? "" }, set: { selection.uses[use.id] = $0 }
        )) {
            Text(directory.fallback(use)).tag("")
            if !current.isEmpty && !matches.contains(where: { $0.binding(use) == current }) {
                Text(L10n.text("当前模型暂不可用") + " · " + current).tag(current)
            }
            ForEach(directory.providers, id: \.self) { provider in
                let options = matches.filter { $0.providerTitle == provider }
                if !options.isEmpty {
                    Section(provider) {
                        ForEach(options, id: \.rowKey) { entry in
                            Text(entry.title + (entry.source == "legacy" ? " · " + entry.sourceTitle : ""))
                                .tag(entry.binding(use))
                        }
                    }
                }
            }
        }.pickerStyle(.menu)
    }

    private func save() async {
        guard directory.writable, dirty, !busy else { return }
        busy = true; issue = ""
        defer { busy = false }
        do {
            _ = try await session.libraryCall("PUT", DirectoryData.root + "/uses",
                                              body: selection.payload(revision: directory.revision), seconds: 90)
            saved(L10n.text("模型用途配置已保存"))
        } catch { issue = error.localizedDescription }
    }
}

private struct LibraryAddition: View {
    @ObservedObject var session: AdminSession
    let directory: DirectoryData
    let importing: Bool
    let saved: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ModelLibraryDraft()
    @State private var provider = "opencode_go"
    @State private var reused = ""
    @State private var secret = ""
    @State private var models = [ModelLibraryDraft.Discovered]()
    @State private var issue = ""
    @State private var passed = false
    @State private var discoverySearch = ""
    @State private var connectionSearch = ""
    @State private var busy = false
    @State private var discard = false
    private var key: String { secret.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var existing: Bool { directory.suppliers?.contains(provider) == true }
    private var dirty: Bool { !secret.isEmpty || !reused.isEmpty || draft != ModelLibraryDraft() }
    private var discovered: ModelLibraryDraft.Discovered? { models.first { $0.id == draft.model } }
    private var canSave: Bool {
        if importing { return existing || !key.isEmpty || !reused.isEmpty }
        return draft.canSubmit(key: key, discovered: discovered)
    }
    private var connections: [DirectoryData.Entry] {
        directory.list.filter { item in
            item.kind == "language" && (importing ? item.provider == provider : item.provider != "opencode_go")
        }
    }
    private var actionTitle: String {
        if !importing { return L10n.text("添加模型") }
        return existing ? L10n.text("同步新增模型") : L10n.text("导入全部可用模型")
    }

    var body: some View {
        NavigationStack {
            Form {
                if importing { supplierFields } else { modelFields }
                if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
                if passed { Label(L10n.text("模型连接成功"), systemImage: "checkmark.circle") }
                Section {
                    if !importing && draft.language {
                        Button(L10n.text("测试连接")) { Task { await perform(.probe) } }.disabled(!canSave)
                    }
                    Button(actionTitle) { Task { await perform(.save) } }
                        .buttonStyle(.borderedProminent).disabled(!canSave || !directory.writable)
                }
            }
            .formStyle(.grouped)
            .workspaceTitle(importing ? L10n.text("导入供应商模型") : L10n.text("添加模型"))
            .disabled(busy)
            .overlay { if busy { ProgressView() } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("取消")) { if dirty { discard = true } else { dismiss() } }.disabled(busy)
                }
            }
            .confirmationDialog(L10n.text("放弃尚未保存的模型资料？"), isPresented: $discard, titleVisibility: .visible) {
                Button(L10n.text("放弃修改"), role: .destructive) { secret = ""; dismiss() }
                Button(L10n.text("继续编辑"), role: .cancel) {}
            }
        }
        .onDisappear { secret = "" }
        .onChange(of: draft) { _, _ in passed = false }
        .onChange(of: secret) { _, _ in
            passed = false
            if !importing && draft.openCode { clearDiscovery() }
        }
        .interactiveDismissDisabled(dirty || busy)
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 510)
        #endif
    }

    private var supplierFields: some View {
        Section {
            Picker(L10n.text("供应商"), selection: $provider) {
                Text("OpenCode Go").tag("opencode_go")
                Text("DeepSeek").tag("deepseek")
            }.onChange(of: provider) { _, _ in secret = ""; reused = ""; issue = "" }
            if existing {
                Text(L10n.text("使用已保存的 API Key 同步新增模型。"))
            } else {
                if !connections.isEmpty {
                    connectionPicker($reused).onChange(of: reused) { _, _ in secret = "" }
                }
                if reused.isEmpty { keyField }
            }
        }
    }

    private var keyField: some View {
        SecureField("API Key", text: $secret)
            .privacySensitive()
            .accessibilityLabel(importing ? L10n.text("供应商 API Key") : L10n.text("模型 API Key"))
    }

    @ViewBuilder private func connectionPicker(_ selection: Binding<String>) -> some View {
        if connections.count > 5 {
            TextField(L10n.text("搜索已保存的连接"), text: $connectionSearch)
        }
        let visible = connections.filter { entry in
            connections.count <= 5 || selection.wrappedValue == entry.id ||
                entry.matches(connectionSearch, provider: "", role: "")
        }
        Picker(L10n.text("复用已保存的连接"), selection: selection) {
            Text(L10n.text("新建连接")).tag("")
            ForEach(visible, id: \.rowKey) { entry in
                Text(entry.title + " · " + entry.providerTitle).tag(entry.id)
            }
        }
    }

    @ViewBuilder private var modelFields: some View {
        Section {
            Picker(L10n.text("模型类型"), selection: Binding(get: { draft.kind }, set: { kind in
                secret = ""; models = []; issue = ""
                draft.setKind(kind)
            })) {
                Text(L10n.text("大模型 · 聊天 / 文档理解")).tag("language")
                Text(L10n.text("Embedding · 建索引")).tag("Embedding")
                Text(L10n.text("Rerank · 检索重排")).tag("Rerank")
            }
            if draft.language && !connections.isEmpty {
                connectionPicker(Binding(get: { draft.reuseConnection }, set: { id in
                    secret = ""; clearDiscovery(); issue = ""
                    if let entry = connections.first(where: { $0.id == id }) {
                        draft.provider = entry.provider
                        draft.baseUrl = entry.baseUrl
                    }
                    draft.reuseConnection = id
                }))
            }
            Picker(draft.language ? L10n.text("供应商") : L10n.text("接口协议"), selection: Binding(
                get: { draft.provider }, set: { provider in
                    secret = ""; models = []; issue = ""
                    draft.changeProvider(provider)
                }
            )) {
                ForEach(draft.protocols, id: \.self) { key in Text(DirectoryData.providerName(key)).tag(key) }
            }.disabled(!draft.reuseConnection.isEmpty)
            TextField(L10n.text("HTTPS 接口地址"), text: $draft.baseUrl)
                .disabled(!draft.reuseConnection.isEmpty || draft.openCode)
                .textContentType(.URL)
            if draft.provider == "volcengine" {
                Text(L10n.text("Agent Plan 使用 https://ark.cn-beijing.volces.com/api/plan/v3")).font(.footnote)
            } else if !draft.language {
                Text(L10n.text("使用对应的向量或重排接口，服务域名需在知识引擎的出站许可范围内。")).font(.footnote)
            }
            if draft.reuseConnection.isEmpty { keyField }
        }
        Section {
            if draft.openCode {
                Button(L10n.text("获取模型列表")) { Task { await perform(.discover) } }.disabled(key.isEmpty)
                if !models.isEmpty {
                    TextField(L10n.text("搜索模型名称或 ID"), text: $discoverySearch)
                }
                Picker(L10n.text("服务商模型 ID"), selection: Binding(get: { draft.model }, set: { id in
                    draft.model = id
                    draft.name = models.first { $0.id == id }?.name ?? ""
                })) {
                    Text(L10n.text("从模型列表选择")).tag("")
                    ForEach(models.filter { item in
                        discoverySearch.isEmpty || item.id == draft.model ||
                            (item.id + " " + item.name).localizedCaseInsensitiveContains(discoverySearch)
                    }) { item in
                        Text(item.id == item.name ? item.id : item.name + " · " + item.id).tag(item.id)
                    }
                }.disabled(models.isEmpty)
            } else {
                TextField(L10n.text("服务商模型 ID / Endpoint ID"), text: $draft.model)
            }
            TextField(L10n.text("显示名称"), text: $draft.name)
            if !draft.openCode && draft.language {
                Toggle(L10n.text("支持图片理解"), isOn: $draft.supportsVision)
                TextField(L10n.text("上下文容量（0 为自动）"), value: $draft.contextWindow, format: .number.grouping(.never))
                TextField(L10n.text("输出上限（0 为自动）"), value: $draft.maxOutputTokens, format: .number.grouping(.never))
                Text(L10n.text("上下文可填 32768 到 1048576，输出上限可填 64 到 32768。")).font(.footnote)
            } else if draft.kind == "Embedding" {
                TextField(L10n.text("向量维度"), value: $draft.dimension, format: .number.grouping(.never))
                Text(L10n.text("向量维度需在 1 到 8192 之间。")).font(.footnote)
            } else if let discovered {
                LabeledContent(L10n.text("上下文容量"), value: discovered.contextWindow.formatted())
                LabeledContent(L10n.text("输出上限"), value: discovered.maxOutputTokens.formatted())
                LabeledContent(L10n.text("图片输入"), value: discovered.supportsVision ? L10n.text("支持") : L10n.text("不支持"))
            }
        }
    }

    private func clearDiscovery() {
        if draft.openCode { draft.name = ""; draft.model = "" }
        models = []
        discoverySearch = ""
    }

    private enum Action { case discover, probe, save }
    private struct Discovery: Decodable { let list: [ModelLibraryDraft.Discovered] }
    private struct Imported: Decodable { let added, existing: Int }
    private func perform(_ action: Action) async {
        guard directory.writable, !busy, action == .discover ? !key.isEmpty : canSave else { return }
        busy = true; issue = ""; passed = false
        defer { busy = false }
        do {
            let language = DirectoryData.root + "/language"
            if action == .discover {
                clearDiscovery()
                let bytes = try await session.libraryCall("POST", language + "/discover", body: ["provider":"opencode_go", "apiKey":key])
                models = try JSONDecoder().decode(LibraryReply<Discovery>.self, from: bytes).data.list
                if models.isEmpty { issue = L10n.text("当前没有可用模型") }
                return
            }
            if importing {
                let payload = ModelLibraryDraft.supplierPayload(provider: provider, revision: directory.revision,
                                                               saved: existing, reuse: reused, key: key)
                let bytes = try await session.libraryCall("POST", language + "/import", body: payload)
                let result = try JSONDecoder().decode(LibraryReply<Imported>.self, from: bytes).data
                secret = ""
                saved(L10n.text("新增 \(result.added) 个模型，已存在 \(result.existing) 个"))
                return
            }
            let payload = draft.payload(key: key, discovered: discovered, revision: directory.revision)
            if action == .probe {
                _ = try await session.libraryCall("POST", language + "/test", body: payload)
                passed = true
            } else {
                _ = try await session.libraryCall("POST", draft.language ? language : DirectoryData.knowledge, body: payload)
                secret = ""
                saved(L10n.text("模型已加入模型库，可按用途选择"))
            }
        } catch {
            // Never surface a submitted credential, even if an upstream error repeats the input.
            issue = key.isEmpty ? error.localizedDescription : error.localizedDescription.replacingOccurrences(of: key, with: "••••")
        }
    }
}
