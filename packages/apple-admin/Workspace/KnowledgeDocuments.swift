import SwiftUI
import UniformTypeIdentifiers

struct KnowledgeLibraryView: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation:AdminNavigation
    @State private var result = AdminRecord()
    @State private var filter = ""
    @State private var adding = false
    @State private var error = ""
    @State private var loading = false
    @State private var revision = 0
    @State private var createdID = ""

    private var rows: [AdminRecord] {
        result.kbRows("list").filter { filter.isEmpty || $0.firstText("name").localizedCaseInsensitiveContains(filter) }
    }

    var body: some View {
        List {
            Section {
                HStack {
                    TextField(L10n.text("搜索知识库名称"), text: $filter)
                    Button { adding = true } label: { Label(L10n.text("新建知识库"), systemImage:"plus") }
                        .buttonStyle(.borderedProminent)
                        .disabled(loading || result.isEmpty)
                }
                if session.canOpen("/ai/connections/models") {
                    Button { navigation.show("/ai/connections/models") } label: {
                        Label(L10n.text("配置模型库"), systemImage:"slider.horizontal.3")
                    }.buttonStyle(.borderless)
                }
                if loading { ProgressView() }
                if !error.isEmpty { KnowledgeFailure(text:error) { revision += 1 } }
                if !loading && error.isEmpty && rows.isEmpty {
                    ContentUnavailableView(L10n.lookup(filter.isEmpty ? "暂无知识库" : "没有匹配的知识库"), systemImage:"books.vertical")
                }
            } header: {
                HStack {
                    Text([result.firstText("engine"), result.firstText("version")].filter { !$0.isEmpty }.joined(separator: " "))
                    Spacer()
                    Button(L10n.text("刷新")) { revision += 1 }.disabled(loading)
                }
            }
            ForEach(rows, id:\.identifier) { entry in
                NavigationLink {
                    KnowledgeDocuments(session:session,id:entry.identifier)
                } label: {
                    VStack(alignment:.leading,spacing:6) {
                        HStack {
                            Text(entry.firstText("name")).font(.headline)
                            Spacer()
                            Text(L10n.lookup(entry.kbFlag("enabled") ? "已启用" : "已停用")).font(.caption)
                                .foregroundStyle(entry.kbFlag("enabled") ? Color("Jade") : .secondary)
                        }
                        if !entry.firstText("description").isEmpty { Text(entry.firstText("description")).lineLimit(2) }
                        if entry.identifier == createdID { Text(L10n.text("已创建，打开后可添加文档")).font(.caption) }
                    }.padding(.vertical,4)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .task(id:revision) {
            loading = true
            error = ""
            defer { if !Task.isCancelled { loading = false } }
            do {
                let data = try await session.object("GET",KnowledgeContract.root)
                if !Task.isCancelled { result = data }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .sheet(isPresented:$adding) {
            KnowledgeBaseEditor(session:session, original:[:]) { id in
                filter = ""; createdID = id; revision += 1
            }
        }
    }
}

struct KnowledgeFailure: View {
    let text: String
    let retry: () -> Void
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Text(text).foregroundStyle(.red).textSelection(.enabled)
            Button(L10n.text("重新加载"),action:retry).buttonStyle(.bordered)
        }
    }
}

struct KnowledgePager: View {
    @Binding var page: Int
    let total: Int
    var body: some View {
        if total > 20 || page > 1 {
            HStack {
                Button(L10n.text("上一页")) { page -= 1 }.disabled(page == 1)
                Spacer()
                Text("\(page) / \(max(1,(total + 19)/20))").monospacedDigit()
                Spacer()
                Button(L10n.text("下一页")) { page += 1 }.disabled(page * 20 >= total)
            }.buttonStyle(.borderless)
        }
    }
}

struct KnowledgeModelPicker: View {
    let title: String
    let role: String
    let library: AdminRecord
    @Binding var value: String

    var body: some View {
        let options = KnowledgeContract.modelOptions(library,role:role)
        Picker(L10n.lookup(title),selection:$value) {
            Text(L10n.lookup(role == "rerank" ? "混合检索，不重排" : "请选择")).tag("")
            if !value.isEmpty && !options.contains(where:{ $0.identifier == value }) {
                Text(L10n.text("当前配置 · \(value)")).tag(value)
            }
            ForEach(options,id:\.identifier) { option in Text(option.firstText("label")).tag(option.identifier) }
        }
        if options.isEmpty && !library.isEmpty && role != "rerank" {
            Text(L10n.text("模型库中暂时没有可选模型")).font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct KnowledgeBaseEditor: View {
    @ObservedObject var session: AdminSession
    let original: AdminRecord
    let completed: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var library = AdminRecord()
    @State private var name = ""
    @State private var note = ""
    @State private var enabled = false
    @State private var embedding = ""
    @State private var summary = ""
    @State private var busy = false
    @State private var error = ""
    @State private var deleting = false
    private var create: Bool { original.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                TextField(L10n.text("名称"),text:$name)
                TextField(L10n.text("说明"),text:$note,axis:.vertical).lineLimit(2...6)
                if create {
                    KnowledgeModelPicker(title:"建索引模型（建库后固定）",role:"embedding",library:library,value:$embedding)
                    KnowledgeModelPicker(title:"文档理解与实体抽取模型",role:"document",library:library,value:$summary)
                } else {
                    Toggle(L10n.text("允许智能体检索已审核文档"),isOn:$enabled)
                    Button(L10n.text("删除知识库"),role:.destructive) { deleting = true }
                }
                if busy { ProgressView() }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                if name.unicodeScalars.count > 120 || note.unicodeScalars.count > 1000 {
                    Text(L10n.text("名称最多 120 字，说明最多 1000 字")).foregroundStyle(.red)
                }
            }.formStyle(.grouped).disabled(busy)
            .navigationTitle(L10n.lookup(create ? "新建知识库" : "知识库设置"))
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { dismiss() }.disabled(busy) }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("保存")) { Task { await save(delete:false) } }
                        .disabled(busy || name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ||
                                  name.unicodeScalars.count > 120 || note.unicodeScalars.count > 1000 || (create && embedding.isEmpty))
                }
            }
            .confirmationDialog(L10n.text("删除知识库会移除全部文档和索引，历史报告保留引用快照。"),isPresented:$deleting,titleVisibility:.visible) {
                Button(L10n.text("删除知识库"),role:.destructive) { Task { await save(delete:true) } }
            }
        }
        .interactiveDismissDisabled(busy)
        .task {
            name = original.firstText("name")
            note = original.firstText("description")
            enabled = original.kbFlag("enabled")
            guard create else { return }
            do {
                library = try await session.object("GET",KnowledgeContract.library)
                let uses = library.kbObject("uses")
                embedding = uses.firstText("embedding")
                if embedding.isEmpty { embedding = KnowledgeContract.modelOptions(library,role:"embedding").first?.identifier ?? "" }
                summary = uses.firstText("document")
            } catch { self.error = error.localizedDescription }
        }
        #if os(macOS)
        .frame(minWidth:520,minHeight:420)
        #endif
    }

    private func save(delete: Bool) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let root = KnowledgeContract.root
        do {
            let id: String
            if create {
                let new = try await session.object("POST",root,body:["name":name,"description":note,"embeddingModel":embedding,"summaryModel":summary])
                id = new.identifier
            } else {
                let path = root + "/" + original.identifier
                if delete { _ = try await session.request("DELETE",path); id = "" }
                else {
                    _ = try await session.request("PUT",path,body:["id":original.identifier,"name":name,"description":note,
                                                               "enabled":enabled,"revision":original.kbInt("revision")])
                    id = original.identifier
                }
            }
            dismiss()
            completed(id)
        } catch { self.error = error.localizedDescription }
    }
}

struct KnowledgeDocuments: View {
    @ObservedObject var session: AdminSession
    let id: String
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0
    @State private var entry = AdminRecord()
    @State private var settings = false
    @State private var deleted = false
    @State private var error = ""
    @State private var refresh = 0
    private var base: String { KnowledgeContract.root + "/" + id }

    var body: some View {
        VStack(spacing:10) {
            HStack {
                Text(entry.firstText("name")).font(.headline).lineLimit(2)
                Spacer()
                Button(L10n.text("设置")) { settings = true }.disabled(entry.isEmpty)
            }.padding(.horizontal)
            Picker(L10n.text("视图"),selection:$tab) {
                Text(L10n.text("文档")).tag(0)
                Text(L10n.text("检索验证")).tag(1)
                Text("Wiki").tag(2)
                Text(L10n.text("实体图谱")).tag(3)
            }.labelsHidden().pickerStyle(.segmented).padding(.horizontal)
            if !error.isEmpty { KnowledgeFailure(text:error) { refresh += 1 } }
            if entry.isEmpty { if error.isEmpty { ProgressView() }; Spacer() }
            else {
                switch tab {
                case 0: KnowledgeFiles(session:session,base:base)
                case 1: KnowledgeSearch(session:session,base:base,enabled:entry.kbFlag("enabled"))
                case 2: KnowledgeWiki(session:session,base:base) { refresh += 1 }
                default: KnowledgeGraph(session:session,base:base,wiki:false,enabled:entry.kbFlag("enabled")) { refresh += 1 }
                }
            }
        }
        .background(Color("Paper"))
        .navigationTitle(L10n.text("知识库"))
        .task(id:refresh) {
            do {
                let result = try await session.object("GET",KnowledgeContract.root)
                guard !Task.isCancelled else { return }
                guard let row = result.kbRows("list").first(where:{ $0.identifier == id }) else {
                    entry = [:]; error = L10n.text("知识库已删除或无权访问"); return
                }
                entry = row; error = ""
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .sheet(isPresented:$settings,onDismiss:{ if deleted { dismiss() } }) {
            KnowledgeBaseEditor(session:session,original:entry) { id in deleted = id.isEmpty; refresh += 1 }
        }
    }
}

private struct KnowledgeFiles: View {
    @ObservedObject var session: AdminSession
    let base: String
    @Environment(\.scenePhase) private var phase
    @State private var source = ""
    @State private var importing = false
    @State private var manual = false
    @State private var page = 1
    @State private var revision = 0
    @State private var docs = [AdminRecord]()
    @State private var total = 0
    @State private var loading = false
    @State private var uploading = false
    @State private var error = ""
    @State private var notice = ""
    private var key: String { "\(page)-\(revision)-\(phase == .active)" }

    var body: some View {
        List {
            Section {
                TextField(L10n.text("出处（书名、作者、版本或原始来源）"),text:$source,axis:.vertical)
                HStack {
                    Button { importing = true } label: { Label(L10n.text("上传文档"),systemImage:"doc.badge.plus") }
                        .disabled(KnowledgeContract.source(source) == nil)
                    Spacer()
                    Button(L10n.text("添加文本")) { manual = true }
                }.buttonStyle(.bordered).disabled(uploading)
                Text(L10n.text("先填出处，最多 500 字。支持 PDF、DOCX、XLSX、CSV、TXT 和 Markdown，单文件最多 20 MB。"))
                    .font(.caption).foregroundStyle(.secondary)
                if !notice.isEmpty { Text(notice).foregroundStyle(Color("Jade")) }
            }
            Section {
                if loading || uploading { ProgressView() }
                if !error.isEmpty { KnowledgeFailure(text:error) { revision += 1 } }
                if docs.isEmpty && !loading && error.isEmpty { Text(L10n.text("暂无文档，上传并解析完成后即可审核。")) }
                ForEach(docs,id:\.identifier) { doc in
                    NavigationLink {
                        KnowledgeChunks(session:session,base:base,documentID:doc.identifier,document:doc) { revision += 1 }
                    } label: {
                        VStack(alignment:.leading,spacing:5) {
                            Text(doc.firstText("title","file_name","id")).font(.headline)
                            Text(doc.kbObject("policy").firstText("source")).font(.caption).foregroundStyle(.secondary)
                            HStack {
                                Text(KnowledgeContract.status(doc.firstText("parse_status")))
                                Text(L10n.lookup(doc.kbObject("policy").kbFlag("enabled") ? "已审核" :
                                    doc.firstText("parse_status") == "completed" ? "待审核" : "未启用"))
                            }.font(.caption).foregroundStyle(Color("Jade"))
                        }.padding(.vertical,4)
                    }
                }
                KnowledgePager(page:$page,total:total)
            } header: {
                HStack {
                    Text(L10n.text("文档 \(total)"))
                    Spacer()
                    Button(L10n.text("刷新")) { revision += 1 }
                }
            }
        }.scrollContentBackground(.hidden)
        .task(id:key) {
            guard phase == .active else { return }
            loading = true
            error = ""
            defer { if !Task.isCancelled { loading = false } }
            do {
                repeat {
                    let data = try await session.object("GET",base+"/documents",query:["page":String(page)])
                    try Task.checkCancellation()
                    docs = data.kbRows("list")
                    total = data.kbInt("total")
                    loading = false
                    if docs.isEmpty && page > 1 { page -= 1; return }
                    guard docs.contains(where: { ["pending","processing","finalizing"].contains($0.firstText("parse_status")) }) else { return }
                    try await Task.sleep(for:.seconds(6))
                } while !Task.isCancelled
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .onChange(of:page) { _,_ in docs = [] }
        .fileImporter(isPresented:$importing,allowedContentTypes:KnowledgeContract.formats.compactMap { UTType(filenameExtension:$0) }) { result in
            Task {
                guard let origin = KnowledgeContract.source(source), !uploading else { return }
                uploading = true
                error = ""; notice = ""
                defer { uploading = false }
                do {
                    let file = try result.get()
                    let scoped = file.startAccessingSecurityScopedResource()
                    defer { if scoped { file.stopAccessingSecurityScopedResource() } }
                    let size = try file.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
                    guard KnowledgeContract.formats.contains(file.pathExtension.lowercased()), file.lastPathComponent.utf8.count <= 240,
                          (1...(20 << 20)).contains(size) else { throw AdminIssue("请核对文件格式、文件名及 20 MB 大小限制") }
                    _ = try await session.uploadFile(file,endpoint:base+"/upload",extra:["source":origin])
                    submitted()
                } catch { self.error = error.localizedDescription }
            }
        }
        .sheet(isPresented:$manual) { KnowledgeManual(session:session,base:base,origin:source,completed:submitted) }
    }

    private func submitted() {
        source = ""
        notice = L10n.text("已提交解析，请在完成后核对原文并审核。")
        page = 1
        revision += 1
    }
}

private struct KnowledgeManual: View {
    @ObservedObject var session: AdminSession
    let base: String
    @State var origin: String
    let completed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var content = ""
    @State private var busy = false
    @State private var error = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(L10n.text("标题（最多 120 字）"),text:$title)
                TextField(L10n.text("出处及版本（最多 500 字）"),text:$origin,axis:.vertical)
                Section(L10n.text("原文或 Markdown")) {
                    TextEditor(text:$content).frame(minHeight:180)
                    Text("\(content.unicodeScalars.count) / 60000").font(.caption).monospacedDigit()
                    if !error.isEmpty { Text(error).foregroundStyle(.red) }
                }
            }.formStyle(.grouped).disabled(busy)
            .navigationTitle(L10n.text("添加文本资料"))
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { dismiss() }.disabled(busy) }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("提交处理")) { Task { await save() } }
                        .disabled(busy || title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || title.unicodeScalars.count > 120
                                  || content.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || content.unicodeScalars.count > 60000
                                  || content.utf8.count > 200000 || KnowledgeContract.source(origin) == nil)
                }
            }
        }
        .interactiveDismissDisabled(busy || !content.isEmpty)
        #if os(macOS)
        .frame(minWidth:540,minHeight:480)
        #endif
    }

    private func save() async {
        guard !busy, let source = KnowledgeContract.source(origin) else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await session.request("POST",base+"/documents",body:["title":title,"content":content,"source":source])
            completed()
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

struct KnowledgeChunks: View {
    @ObservedObject var session: AdminSession
    let base: String
    let documentID: String
    var document = AdminRecord()
    var chunkID = ""
    var highlights = [String]()
    var changed: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var page = 1
    @State private var result = AdminRecord()
    @State private var error = ""
    @State private var loading = false
    @State private var saving = false
    @State private var revision = 0
    @State private var editing = false
    @State private var source = ""
    @State private var confirm = ""
    private var policy: AdminRecord { document.kbObject("policy") }
    private var enabled: Bool { policy.kbFlag("enabled") }
    private var complete: Bool { document.isEmpty || document.firstText("parse_status") == "completed" }
    private var path: String { base + "/documents/" + documentID }
    private var chunks: [AdminRecord] { result.kbRows("list") }

    var body: some View {
        List {
            if !document.isEmpty {
                Section {
                    Text(document.firstText("title","file_name")).font(.headline)
                    Text(KnowledgeContract.status(document.firstText("parse_status")))
                    if !document.firstText("error_message").isEmpty { Text(document.firstText("error_message")).foregroundStyle(.red) }
                    Text(policy.firstText("source")).textSelection(.enabled)
                    Button(L10n.text("编辑出处")) { source = policy.firstText("source"); editing = true }
                    Button(L10n.lookup(enabled ? "停用" : "审核启用")) { confirm = enabled ? "停用" : "审核启用" }
                        .disabled(policy.isEmpty || (!enabled && (!complete || chunks.isEmpty || loading)))
                    Button(L10n.text("重新解析")) { confirm = "重新解析" }
                    Button(L10n.text("删除文档"),role:.destructive) { confirm = "删除文档" }
                }.disabled(saving)
            }
            if loading || saving { ProgressView() }
            if !error.isEmpty { KnowledgeFailure(text:error) { revision += 1 } }
            if !complete {
                Text(L10n.text("请等待解析完成，或回到文档列表检查状态。"))
                Button(L10n.text("返回并刷新")) { changed(); dismiss() }
            } else if !loading && error.isEmpty && chunks.isEmpty {
                Button(L10n.text("暂无分块，重新加载")) { revision += 1 }
            }
            ForEach(chunks,id:\.identifier) { chunk in
                VStack(alignment:.leading,spacing:8) {
                    HStack {
                        Text(L10n.text("分块 \(chunk.kbInt("chunk_index") + 1)")).font(.headline)
                        if !chunkID.isEmpty || highlights.contains(chunk.identifier) {
                            Label(L10n.text("关联原文"),systemImage:"bookmark.fill").foregroundStyle(Color("Jade"))
                        }
                    }
                    ForEach(chunk.kbRows("source_locators").indices,id:\.self) { index in
                        Text(KnowledgeContract.locator(chunk.kbRows("source_locators")[index])).font(.caption).foregroundStyle(.secondary)
                    }
                    Text(verbatim:chunk.firstText("content")).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                }.padding(.vertical,6)
            }
            KnowledgePager(page:$page,total:result.kbInt("total"))
        }
        .navigationTitle(L10n.text("原文分块"))
        .task(id:"\(documentID)-\(chunkID)-\(page)-\(revision)") {
            guard complete else { return }
            loading = true; error = ""; result = [:]
            defer { if !Task.isCancelled { loading = false } }
            do {
                let data = try await session.object("GET",path+"/chunks"+(chunkID.isEmpty ? "" : "/"+chunkID),
                                                    query:chunkID.isEmpty ? ["page":String(page)] : [:])
                if !Task.isCancelled { result = chunkID.isEmpty ? data : ["list":[data],"total":1] }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .alert(L10n.text("编辑出处"),isPresented:$editing) {
            TextField(L10n.text("书名、作者、版本或原始来源"),text:$source)
            Button(L10n.text("保存")) { Task { await mutate("编辑出处") } }.disabled(KnowledgeContract.source(source) == nil)
            Button(L10n.text("取消"),role:.cancel) {}
        }
        .confirmationDialog(L10n.lookup(confirm),isPresented:Binding(get:{ !confirm.isEmpty },set:{ if !$0 { confirm = "" } }),
                            titleVisibility:.visible,presenting:confirm) { action in
            Button(L10n.lookup(action),role:action == "删除文档" ? .destructive : nil) { Task { await mutate(action) } }
        } message: { action in
            Text(L10n.lookup(["重新解析":"重新解析后需要再次审核启用。","删除文档":"删除文档与索引，历史引用快照保留。",
                              "停用":"停用后不再作为检索资料。"]["\(action)"] ?? "请核对原文、出处和使用许可。启用后，绑定此库的智能体可以引用这份资料。"))
        }
    }

    private func mutate(_ action: String) async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do {
            switch action {
            case "删除文档": _ = try await session.request("DELETE",path)
            case "重新解析": _ = try await session.request("POST",path+"/reparse",body:AdminRecord())
            case "审核启用", "停用", "编辑出处":
                var updated = policy
                if action == "编辑出处" { updated["source"] = KnowledgeContract.source(source) }
                else { updated["enabled"] = action == "审核启用" }
                _ = try await session.request("PUT",path,body:updated)
            default: return
            }
            changed()
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

private struct KnowledgeSearch: View {
    @ObservedObject var session: AdminSession
    let base: String
    let enabled: Bool
    @State private var models = AdminRecord()
    @State private var input = KnowledgeRetrieval()
    @State private var query = ""
    @State private var submitted = ""
    @State private var result = AdminRecord()
    @State private var busy = false
    @State private var error = ""
    @State private var modelError = ""
    @State private var refresh = 0

    var body: some View {
        List {
            Section {
                if !enabled { Text(L10n.text("启用知识库后，可以检索已审核的文档。")) }
                TextField(L10n.text("输入用户可能提出的问题"),text:$query,axis:.vertical).lineLimit(2...6)
                DisclosureGroup(L10n.text("检索设置")) {
                    if !modelError.isEmpty { KnowledgeFailure(text:modelError) { refresh += 1 } }
                    KnowledgeModelPicker(title:"重排模型",role:"rerank",library:models,value:$input.rerankModel)
                    Stepper(L10n.text("候选数 \(input.candidateCount)"),value:$input.candidateCount,in:5...40)
                        .onChange(of:input.candidateCount) { _,n in input.resultCount = min(n,input.resultCount) }
                    Stepper(L10n.text("引用数 \(input.resultCount)"),value:$input.resultCount,in:1...min(10,input.candidateCount))
                    Toggle(L10n.text("关联实体"),isOn:$input.graphEnabled)
                    if !input.rerankModel.isEmpty { Toggle(L10n.text("重排失败时停止"),isOn:$input.rerankRequired) }
                }
                if query.unicodeScalars.count > 4000 { Text(L10n.text("问题最多 4000 字")).foregroundStyle(.red) }
                Button(L10n.text("检索")) { Task { await search() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(!enabled || query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || query.unicodeScalars.count > 4000)
            }.disabled(busy)
            if busy { ProgressView() }
            if !error.isEmpty { KnowledgeFailure(text:error) { Task { await search() } } }
            if !submitted.isEmpty {
                Section(submitted) {
                    let rerank = result.firstText("rerankStatus"), graph = result.firstText("graphStatus")
                    if !rerank.isEmpty { Text(rerank == "applied" ? L10n.text("已重排") : KnowledgeContract.status(rerank)) }
                    if !graph.isEmpty { Text(graph == "applied" ? L10n.text("已关联实体") : KnowledgeContract.status(graph)) }
                    let hits = result.kbRows("hits")
                    if hits.isEmpty { Text(L10n.text("没有命中，请核对审核状态、索引和问题")) }
                    ForEach(hits.indices,id:\.self) { index in
                        let hit = hits[index]
                        VStack(alignment:.leading,spacing:6) {
                            Text("\(index + 1). " + hit.firstText("title","source")).font(.headline)
                            Text(verbatim:hit.firstText("text")).textSelection(.enabled)
                            Text([hit.firstText("source"),hit.firstText("locator","chunkNumber")].joined(separator:" · ")).font(.caption)
                            if !hit.firstText("documentId").isEmpty && !hit.firstText("chunkId").isEmpty {
                                NavigationLink(L10n.text("查看原文分块")) {
                                    KnowledgeChunks(session:session,base:base,documentID:hit.firstText("documentId"),chunkID:hit.firstText("chunkId"))
                                }
                            }
                        }.padding(.vertical,6)
                    }
                }
            }
        }.scrollContentBackground(.hidden)
        .task(id:refresh) {
            do {
                models = try await session.object("GET",KnowledgeContract.library)
                input.rerankModel = models.kbObject("uses").firstText("rerank")
                modelError = ""
            } catch { modelError = error.localizedDescription }
        }
    }

    private func search() async {
        guard !busy, enabled else { return }
        busy = true; error = ""; result = [:]; submitted = ""
        defer { busy = false }
        do {
            result = try await session.object("POST",base+"/search",body:input.payload(query))
            submitted = query
        } catch { self.error = error.localizedDescription }
    }
}
