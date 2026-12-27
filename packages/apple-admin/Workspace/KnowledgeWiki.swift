import SwiftUI

struct KnowledgeWiki: View {
    @ObservedObject var session: AdminSession
    let base: String
    let changed: () -> Void
    @State private var state = AdminRecord()
    @State private var stats = AdminRecord()
    @State private var section = 0
    @State private var refresh = 0
    @State private var loading = false
    @State private var error = ""
    @State private var settings = false
    private var enabled: Bool { state.kbObject("indexing_strategy").kbFlag("wiki_enabled") }
    private var root: String { base + "/wiki" }

    var body: some View {
        VStack(spacing:10) {
            HStack {
                Button(L10n.text("Wiki 设置")) { settings = true }.disabled(state.isEmpty || loading)
                Spacer()
                Button(L10n.text("刷新状态")) { refresh += 1 }.disabled(loading)
            }.padding(.horizontal)
            if loading { ProgressView() }
            if !error.isEmpty { KnowledgeFailure(text:error) { refresh += 1 } }
            if !state.isEmpty {
                Text(L10n.text("原始文档 \(state.kbInt("knowledge_count")) · 解析任务 \(state.kbInt("processing_count")) · 分块 \(state.kbInt("chunk_count"))"))
                    .font(.caption).foregroundStyle(.secondary)
                if enabled {
                    if !stats.isEmpty { summary }
                    Picker(L10n.text("Wiki 视图"),selection:$section) {
                        Text(L10n.text("条目与出处")).tag(0)
                        Text(L10n.text("关系图")).tag(1)
                        Text(L10n.text("质量检查")).tag(2)
                    }.pickerStyle(.segmented).labelsHidden().padding(.horizontal)
                    switch section {
                    case 0: WikiPages(session:session,root:root,revision:refresh) { refresh += 1 }
                    case 1: KnowledgeGraph(session:session,base:base,wiki:true,enabled:true) { refresh += 1 }.id(refresh)
                    default: WikiMaintenance(session:session,root:root,revision:refresh) { refresh += 1 }
                    }
                } else {
                    ContentUnavailableView(L10n.text("尚未启用 Wiki 生成"),systemImage:"books.vertical",
                                           description:Text(L10n.text("可在 Wiki 设置中选择模型。文档解析和已审核原文检索仍可使用。")))
                }
            } else { Spacer() }
        }
        .task(id:refresh) {
            loading = true; error = ""
            defer { if !Task.isCancelled { loading = false } }
            do {
                let value = try await session.object("GET",root)
                try Task.checkCancellation()
                state = value
                stats = [:]
                if enabled {
                    let metrics = try await session.object("GET",root+"/stats")
                    if !Task.isCancelled { stats = metrics }
                }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .sheet(isPresented:$settings) {
            KnowledgeIndexSettings(session:session,base:base,wiki:true) { refresh += 1; changed() }
        }
    }

    private var summary: some View {
        VStack(spacing:4) {
            Text(L10n.text("条目 \(stats.kbInt("total_pages")) · 引用 \(stats.kbInt("total_links")) · 孤立条目 \(stats.kbInt("orphan_count"))"))
                .font(.subheadline.weight(.medium))
            let pending = stats.kbInt("pending_tasks")
            let queue = stats.kbFlag("is_active") ? "引擎正在生成" : pending > 0 ? "等待生成" : "队列空闲"
            Text(L10n.lookup(queue) + L10n.text(" · 待处理 \(pending) · 待处理问题 \(stats.kbInt("pending_issues"))"))
                .font(.caption).foregroundStyle(.secondary)
        }.monospacedDigit().padding(.horizontal)
    }
}

private struct WikiPages: View {
    @ObservedObject var session: AdminSession
    let root: String
    let revision: Int
    let changed: () -> Void
    @State private var term = ""
    @State private var query = ""
    @State private var page = 1
    @State private var result = AdminRecord()
    @State private var creating = false
    @State private var error = ""
    @State private var busy = false
    @State private var reload = 0
    private var pages: [AdminRecord] { result.kbRows("pages") }

    var body: some View {
        List {
            HStack {
                TextField(L10n.text("搜索条目标题与内容"),text:$term).onSubmit(search)
                Button(L10n.text("搜索"),action:search).buttonStyle(.bordered).disabled(term.unicodeScalars.count > 200)
            }
            if term.unicodeScalars.count > 200 { Text(L10n.text("关键词最多 200 字")).foregroundStyle(.red) }
            Button { creating = true } label: { Label(L10n.text("新建 Wiki 条目"),systemImage:"square.and.pencil") }
            if busy { ProgressView() }
            else if !error.isEmpty { KnowledgeFailure(text:error) { reload += 1 } }
            else if pages.isEmpty { Text(L10n.text("暂无条目，请检查搜索条件或生成队列。")) }
            ForEach(pages,id:\.kbNode) { row in
                NavigationLink {
                    KnowledgeWikiEntry(session:session,root:root,slug:row.kbNode,changed:changed)
                } label: {
                    VStack(alignment:.leading,spacing:6) {
                        Text(row.firstText("title","slug")).font(.headline)
                        Text(row.firstText("summary")).lineLimit(3)
                        Text([KnowledgeContract.status(row.firstText("page_type")),KnowledgeContract.status(row.firstText("status")),
                              L10n.text("来源 \(row.kbStrings("source_refs").count)")].joined(separator:" · ")).font(.caption).foregroundStyle(.secondary)
                    }.padding(.vertical,4)
                }
            }
            KnowledgePager(page:$page,total:result.kbInt("total"))
        }.scrollContentBackground(.hidden)
        .task(id:"\(revision)-\(reload)-\(page)-\(query)") {
            busy = true; error = ""; result = [:]
            defer { if !Task.isCancelled { busy = false } }
            do {
                let data = try await session.object("GET",root+"/pages",query:["query":query,"page":String(page)])
                if !Task.isCancelled { result = data }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .sheet(isPresented:$creating) {
            WikiEditor(session:session,root:root,original:KnowledgeWikiDraft(),changed:changed)
        }
    }

    private func search() {
        guard term.unicodeScalars.count <= 200 else { return }
        page = 1; query = term; reload += 1
    }
}

struct KnowledgeWikiEntry: View {
    @ObservedObject var session: AdminSession
    let root: String
    @State var slug: String
    let changed: () -> Void
    @State private var page = AdminRecord()
    @State private var editing = false
    @State private var error = ""
    @State private var revision = 0
    @State private var trail = [String]()

    var body: some View {
        List {
            if !trail.isEmpty {
                Button { if let previous = trail.popLast() { slug = previous } } label: {
                    Label(L10n.text("返回上一条目"),systemImage:"arrow.uturn.backward")
                }
            }
            if !error.isEmpty { KnowledgeFailure(text:error) { revision += 1 } }
            else if page.isEmpty { ProgressView() }
            else {
                Section {
                    Text(page.firstText("title","slug")).font(.title2)
                    Text([KnowledgeContract.status(page.firstText("page_type")),KnowledgeContract.status(page.firstText("status")),
                          "v\(page.kbInt("version"))"].joined(separator:" · ")).foregroundStyle(.secondary)
                    Button(L10n.text("编辑与历史")) { editing = true }
                    Text(verbatim:page.firstText("content")).fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
                }
                Section(L10n.text("原文来源")) {
                    if page.kbRows("references").isEmpty { Text(L10n.text("没有可核对的登记原文，请检查来源文档。")) }
                    ForEach(page.kbRows("references"),id:\.identifier) { reference in
                        VStack(alignment:.leading) {
                            Text(reference.firstText("source","id")).textSelection(.enabled)
                            Text(L10n.lookup(reference.kbFlag("approved") ? "已审核原文" : "原文未启用")).font(.caption)
                                .foregroundStyle(reference.kbFlag("approved") ? Color("Jade") : .orange)
                        }
                    }
                }
                links("关联条目",key:"out_links")
                links("引用此页",key:"in_links")
            }
        }
        .navigationTitle("Wiki")
        .task(id:"\(revision)-\(slug)") {
            page = [:]; error = ""
            do {
                let value = try await session.object("GET",root+"/page",query:["slug":slug])
                if !Task.isCancelled { page = value }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .sheet(isPresented:$editing) {
            WikiEditor(session:session,root:root,original:KnowledgeWikiDraft(page)) { revision += 1; changed() }
        }
    }

    @ViewBuilder private func links(_ title: String,key: String) -> some View {
        if !page.kbStrings(key).isEmpty {
            Section(L10n.lookup(title)) {
                ForEach(page.kbStrings(key),id:\.self) { next in
                    Button(next) { trail.append(slug); slug = next }.disabled(slug == next)
                }
            }
        }
    }
}

private struct WikiEditor: View {
    @ObservedObject var session: AdminSession
    let root: String
    let original: KnowledgeWikiDraft
    let changed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: KnowledgeWikiDraft
    @State private var history = AdminRecord()
    @State private var selected = AdminRecord()
    @State private var historyPage = 1
    @State private var action = ""
    @State private var error = ""
    @State private var historyError = ""
    @State private var busy = false
    private var editing: Bool { !original.slug.isEmpty }

    init(session: AdminSession,root: String,original: KnowledgeWikiDraft,changed:@escaping () -> Void) {
        self.session = session; self.root = root; self.original = original; self.changed = changed
        _draft = State(initialValue:original)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.text("路径，如 concept/五行"),text:$draft.slug).disabled(editing)
                    TextField(L10n.text("标题"),text:$draft.title)
                    TextField(L10n.text("摘要"),text:$draft.summary,axis:.vertical).lineLimit(2...6)
                    Picker(L10n.text("编辑状态"),selection:$draft.status) {
                        Text(L10n.text("草稿")).tag("draft")
                        Text(L10n.text("已发布条目")).tag("published")
                        Text(L10n.text("归档")).tag("archived")
                    }
                }
                Section(L10n.text("正文（Markdown，链接采用 [[条目路径]]）")) {
                    TextEditor(text:$draft.content).frame(minHeight:210).accessibilityLabel(L10n.text("正文"))
                    Text("\(draft.content.unicodeScalars.count) / 60000").monospacedDigit().font(.caption)
                    if !draft.valid {
                        Text(L10n.text("请填写有效路径和标题，各不超过 200 字。摘要最多 1000 字，正文最多 60000 字。")).font(.caption)
                    }
                    Text(L10n.text("发布 Wiki 条目不改变原文审核与检索权限。")).font(.caption).foregroundStyle(.secondary)
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                if busy { ProgressView() }
                if editing { revisions }
            }
            .formStyle(.grouped).disabled(busy)
            .navigationTitle(L10n.lookup(editing ? "编辑 Wiki 条目" : "新建 Wiki 条目"))
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button(L10n.text("取消")) { if draft == original { dismiss() } else { action = "放弃修改" } }.disabled(busy)
                }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("保存")) { Task { await submit(restore:false) } }.disabled(busy || !draft.valid || draft == original)
                }
            }
            .confirmationDialog(L10n.lookup(action),isPresented:Binding(get:{ !action.isEmpty },set:{ if !$0 { action = "" } }),
                                titleVisibility:.visible,presenting:action) { choice in
                Button(L10n.lookup(choice),role:.destructive) {
                    if choice == "放弃修改" { dismiss() }
                    else { Task { await submit(restore:true) } }
                }
            } message: { choice in
                if choice == "恢复此版本" {
                    Text(L10n.text("将版本 \(selected.kbInt("version")) 恢复为一个新版本。已保存的当前版本保留在历史中。"))
                } else { Text(L10n.text("尚未保存的修改会丢失。")) }
            }
        }.interactiveDismissDisabled(busy || draft != original)
        #if os(macOS)
        .frame(minWidth:580,minHeight:560)
        #endif
    }

    private var revisions: some View {
        Section(L10n.text("历史版本 · 当前 v\(draft.version)")) {
            if !historyError.isEmpty { KnowledgeFailure(text:historyError) { Task { await loadHistory() } } }
            ForEach(history.kbRows("revisions"),id:\.kbVersion) { row in
                Button {
                    Task {
                        busy = true
                        defer { busy = false }
                        do {
                            selected = try await session.object("GET",root+"/revision",query:["slug":draft.slug,"query":row.firstText("version")])
                            error = ""
                        } catch { self.error = error.localizedDescription }
                    }
                } label: {
                    VStack(alignment:.leading) {
                        Text("v\(row.kbVersion) · " + row.firstText("title"))
                        Text(row.firstText("edit_source") + " · " + row.firstText("edited_at")).font(.caption)
                    }
                }
            }
            KnowledgePager(page:$historyPage,total:history.kbInt("total"))
            if !selected.isEmpty {
                Text("v\(selected.kbVersion) · " + selected.firstText("title")).font(.headline)
                Text(verbatim:selected.firstText("content")).textSelection(.enabled)
                Button(L10n.text("恢复此版本")) { action = "恢复此版本" }
                    .disabled(draft != original || draft.restore(selected.kbVersion) == nil)
                if draft != original { Text(L10n.text("请先保存当前修改，再恢复历史版本。")).font(.caption) }
            }
        }.task(id:historyPage) { await loadHistory() }
    }

    private func loadHistory() async {
        historyError = ""; selected = [:]
        do {
            let data = try await session.object("GET",root+"/revisions",query:["slug":draft.slug,"page":String(historyPage)])
            if !Task.isCancelled { history = data }
        } catch { if !Task.isCancelled { historyError = error.localizedDescription } }
    }

    private func submit(restore: Bool) async {
        guard !busy else { return }
        let body = restore ? draft.restore(selected.kbVersion) : draft.payload
        guard let body else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await session.request("POST",root + (restore ? "/revert" : editing ? "/edit" : "/create"),body:body)
            changed()
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

private extension Dictionary where Key == String, Value == Any {
    var kbVersion: Int { kbInt("version") }
}

private struct WikiMaintenance: View {
    @ObservedObject var session: AdminSession
    let root: String
    let revision: Int
    let changed: () -> Void
    @State private var lint = AdminRecord()
    @State private var pending = [AdminRecord]()
    @State private var error = ""
    @State private var busy = false
    @State private var planned: Command?
    private struct Command: Identifiable {
        let id: String
        let title: String
        var body = AdminRecord()
    }

    var body: some View {
        List {
            if busy { ProgressView() }
            if !error.isEmpty { KnowledgeFailure(text:error) { changed() } }
            Section(L10n.text("Wiki 质量与关系维护")) {
                Button(L10n.text("重新检查"),action:changed)
                Button(L10n.text("重建引用关系")) { planned = Command(id:"rebuild-links",title:"重建引用关系") }
                Button(L10n.text("修复结构问题")) { planned = Command(id:"auto-fix",title:"修复结构问题") }
                if !lint.isEmpty {
                    Text(L10n.text("结构健康度 \(lint.kbInt("health_score")) / 100")).font(.headline)
                    Text(lint.firstText("summary"))
                    Text(L10n.text("结构检查无法验证正文观点，请人工审校。")).font(.caption)
                }
            }
            if !lint.isEmpty {
                Section(L10n.text("结构问题")) {
                    let issues = lint.kbRows("issues")
                    if issues.isEmpty { Text(L10n.text("没有发现结构问题")) }
                    ForEach(issues.indices,id:\.self) { i in
                        let issue = issues[i]
                        VStack(alignment:.leading) {
                            Text(issue.firstText("page_slug") + " · " + issue.firstText("type")).font(.headline)
                            Text(issue.firstText("description"))
                            Text(L10n.lookup(issue.kbFlag("auto_fixable") ? "可自动修复" : "需人工处理")).font(.caption)
                        }
                    }
                }
                Section(L10n.text("待处理内容问题")) {
                    if pending.isEmpty { Text(L10n.text("没有待处理内容问题")) }
                    ForEach(pending,id:\.identifier) { issue in
                        VStack(alignment:.leading,spacing:8) {
                            Text(issue.firstText("slug")).font(.headline)
                            Text(issue.firstText("description"))
                            HStack {
                                Button(L10n.text("已解决")) { planned = Command(id:"issue",title:"标为已解决",body:["issue":issue.identifier,"status":"resolved"]) }
                                Button(L10n.text("忽略")) { planned = Command(id:"issue",title:"忽略问题",body:["issue":issue.identifier,"status":"ignored"]) }
                            }.buttonStyle(.bordered)
                        }
                    }
                }
            }
        }.scrollContentBackground(.hidden).disabled(busy)
        .task(id:revision) {
            busy = true; error = ""
            defer { if !Task.isCancelled { busy = false } }
            do {
                let result = try await session.object("GET",root+"/lint")
                let issues = try await session.request("GET",root+"/issues")
                try Task.checkCancellation()
                lint = result
                pending = issues as? [AdminRecord] ?? []
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .confirmationDialog(L10n.text("确认维护 Wiki？"),isPresented:Binding(get:{ planned != nil },set:{ if !$0 { planned = nil } }),
                            titleVisibility:.visible,presenting:planned) { command in
            Button(L10n.lookup(command.title)) {
                Task {
                    busy = true
                    defer { busy = false }
                    do {
                        _ = try await session.request("POST",root+"/"+command.id,body:command.body)
                        changed()
                    } catch { self.error = error.localizedDescription }
                }
            }
        } message: { command in
            Text(L10n.lookup(command.id == "auto-fix" ? "仅修复可自动处理的失效链接等结构问题，正文仍需人工审校。" : command.title))
        }
    }
}
