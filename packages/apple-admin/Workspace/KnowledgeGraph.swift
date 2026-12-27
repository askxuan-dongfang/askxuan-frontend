import SwiftUI

struct KnowledgeIndexSettings: View {
    @ObservedObject var session: AdminSession
    let base: String
    let wiki: Bool
    let changed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var enabled = false
    @State private var model = ""
    @State private var revision = 0
    @State private var granularity = "standard"
    @State private var limit = 12
    @State private var content = ""
    @State private var extraction = ""
    @State private var library = AdminRecord()
    @State private var busy = false
    @State private var confirm = false
    @State private var error = ""
    @State private var refresh = 0

    private var warning: String {
        if enabled { return L10n.text("仅影响新上传和重新解析的文档，可能产生模型用量。存量文档需逐项重新解析并审核。") }
        return wiki ? L10n.text("关闭后不再生成 Wiki，已审核原文检索不受影响。") :
            L10n.text("停用后保留已有图谱，智能体读取权限由发布配置控制。")
    }

    var body: some View {
        NavigationStack {
            Form {
                if busy { ProgressView() }
                if !error.isEmpty { KnowledgeFailure(text:error) { refresh += 1 } }
                if revision > 0 {
                    Toggle(L10n.lookup(wiki ? "启用 Wiki 生成" : "启用实体抽取"),isOn:$enabled)
                    Section {
                        KnowledgeModelPicker(title:wiki ? "Wiki 生成模型" : "实体抽取模型",role:"document",library:library,value:$model)
                        if wiki {
                            Picker(L10n.text("概念抽取粒度"),selection:$granularity) {
                                Text(L10n.text("精简 · 主要主题")).tag("focused")
                                Text(L10n.text("标准 · 主要主题和重要概念")).tag("standard")
                                Text(L10n.text("细致 · 包含顺带提及的概念")).tag("exhaustive")
                            }
                            Stepper(L10n.text("每份文档最多生成 \(limit) 条"),value:$limit,in:1...32)
                            TextField(L10n.text("条目编写要求"),text:$content,axis:.vertical).lineLimit(3...8)
                            TextField(L10n.text("抽取范围与重点"),text:$extraction,axis:.vertical).lineLimit(3...8)
                            if content.unicodeScalars.count > 4000 || extraction.unicodeScalars.count > 4000 {
                                Text(L10n.text("每项说明最多 4000 字")).foregroundStyle(.red)
                            }
                        }
                    }.disabled(!enabled)
                    Text(warning).font(.caption).foregroundStyle(.secondary)
                }
            }.formStyle(.grouped).disabled(busy)
            .navigationTitle(L10n.lookup(wiki ? "Wiki 生成设置" : "实体抽取设置"))
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { dismiss() }.disabled(busy) }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("保存")) { confirm = true }
                        .disabled(busy || revision < 1 || (enabled && model.isEmpty) || content.unicodeScalars.count > 4000 ||
                                  extraction.unicodeScalars.count > 4000)
                }
            }
            .confirmationDialog(L10n.text("确认保存设置？"),isPresented:$confirm,titleVisibility:.visible) {
                Button(L10n.text("保存")) { Task { await save() } }
            } message: { Text(warning) }
        }
        .interactiveDismissDisabled(busy)
        .task(id:refresh) {
            busy = true; error = ""
            defer { if !Task.isCancelled { busy = false } }
            do {
                let state = try await session.object("GET",base+"/wiki")
                library = try await session.object("GET",KnowledgeContract.library)
                let config = state.kbObject("wiki_config")
                enabled = state.kbObject("indexing_strategy").kbFlag(wiki ? "wiki_enabled" : "graph_enabled")
                model = wiki ? config.firstText("synthesis_model_id") : state.firstText("summary_model_id")
                if model.isEmpty { model = library.kbObject("uses").firstText("document") }
                if wiki {
                    granularity = config.firstText("extraction_granularity")
                    if granularity.isEmpty { granularity = "standard" }
                    let maxPages = config.kbInt("max_pages_per_ingest")
                    limit = (1...32).contains(maxPages) ? maxPages : 12
                    content = config.firstText("content_instructions")
                    extraction = config.firstText("extraction_instructions")
                }
                revision = state.kbInt("revision")
                if revision <= 0 { error = L10n.text("缺少知识库版本，请刷新。") }
            } catch { self.error = error.localizedDescription }
        }
        #if os(macOS)
        .frame(minWidth:520,minHeight:500)
        #endif
    }

    private func save() async {
        guard !busy, revision > 0 else { return }
        busy = true
        defer { busy = false }
        var body: AdminRecord = ["enabled":enabled,"model":model,"revision":revision]
        if wiki {
            body["extraction_granularity"] = granularity
            body["max_pages_per_ingest"] = limit
            body["content_instructions"] = content
            body["extraction_instructions"] = extraction
        }
        do {
            _ = try await session.request("PUT",base+(wiki ? "/wiki" : "/graph"),body:body)
            changed()
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

struct KnowledgeGraph: View {
    @ObservedObject var session: AdminSession
    let base: String
    let wiki: Bool
    let enabled: Bool
    let changed: () -> Void
    @State private var settings = false
    @State private var graph = AdminRecord()
    @State private var term = ""
    @State private var query = ""
    @State private var error = ""
    @State private var busy = false
    @State private var revision = 0
    @State private var selection = ""
    @State private var listMode = false
    @State private var extraction: Bool?
    private var nodes: [AdminRecord] { graph.kbRows("nodes") }
    private var edges: [AdminRecord] { graph.kbRows("edges") }
    private var selected: AdminRecord? { nodes.first { $0.kbNode == selection } }

    var body: some View {
        List {
            if !wiki {
                Section {
                    HStack {
                        Button(L10n.text("实体抽取设置")) { settings = true }.buttonStyle(.bordered)
                        Spacer()
                        if let extraction { Text(L10n.lookup(extraction ? "已启用抽取" : "未启用抽取")).font(.caption) }
                    }
                    HStack {
                        TextField(L10n.text("查找实体（最多 80 字）"),text:$term).onSubmit(search)
                        Button(L10n.text("查询"),action:search).disabled(!enabled || term.unicodeScalars.count > 80 || busy)
                    }
                    Text(L10n.text("仅显示已审核原文的实体。机器抽取的关系需要回到原文核实。")).font(.caption).foregroundStyle(.secondary)
                }
            }
            if busy { ProgressView() }
            if !error.isEmpty { KnowledgeFailure(text:error) { revision += 1 } }
            if !enabled { Text(L10n.text("请先在知识库设置中启用此库。")) }
            else if !nodes.isEmpty {
                controls
                if listMode {
                    ForEach(nodes,id:\.kbNode) { node in
                        DisclosureGroup(node.firstText("name","title","slug")) { detail(node) }
                    }
                } else {
                    KnowledgeCanvas(nodes:nodes,edges:edges,selection:$selection).id(revision)
                    if let selected { Section { detail(selected) } }
                }
            } else if !busy && error.isEmpty { Text(L10n.text("暂无可展示的关系")) }
        }
        .scrollContentBackground(.hidden)
        .sheet(isPresented:$settings) {
            KnowledgeIndexSettings(session:session,base:base,wiki:false) { revision += 1; changed() }
        }
        .task(id:"\(enabled)-\(revision)") {
            busy = true; graph = [:]; error = ""; selection = ""
            defer { if !Task.isCancelled { busy = false } }
            do {
                if !wiki {
                    let state = try await session.object("GET",base+"/wiki")
                    try Task.checkCancellation()
                    extraction = state.kbObject("indexing_strategy").kbFlag("graph_enabled")
                }
                guard enabled else { return }
                let value = try await session.object("GET",base+(wiki ? "/wiki/graph" : "/graph"),query:wiki ? [:] : ["query":query])
                try Task.checkCancellation()
                graph = value
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }

    private func search() {
        guard enabled, term.unicodeScalars.count <= 80 else { return }
        query = term; revision += 1
    }

    private var controls: some View {
        VStack(alignment:.leading,spacing:10) {
            let title = wiki ? L10n.text("Wiki 引用关系") : graph.firstText("engine")
            Text(title + L10n.text(" · \(nodes.count) 个节点 · \(edges.count) 条关系")).font(.headline)
            if graph.kbFlag("truncated") || graph.kbObject("meta").kbFlag("truncated") {
                Text(L10n.text("仅显示部分节点，请缩小搜索范围。")).font(.caption).foregroundStyle(.secondary)
            }
            Picker(L10n.text("展示方式"),selection:$listMode) {
                Text(L10n.text("关系图")).tag(false)
                Text(L10n.text("列表")).tag(true)
            }.pickerStyle(.segmented).labelsHidden()
        }
    }

    @ViewBuilder private func detail(_ node: AdminRecord) -> some View {
        let key = node.kbNode
        VStack(alignment:.leading,spacing:10) {
            Text(node.firstText("name","title","slug")).font(.headline)
            if wiki {
                NavigationLink(L10n.text("阅读全文与出处")) {
                    KnowledgeWikiEntry(session:session,root:base+"/wiki",slug:key,changed:changed)
                }
            } else {
                ForEach(node.kbStrings("attributes"),id:\.self) { value in Text(verbatim:value) }
                Text(node.firstText("source")).font(.caption).textSelection(.enabled)
                if !node.firstText("document").isEmpty {
                    NavigationLink(L10n.text("查看原文分块")) {
                        KnowledgeChunks(session:session,base:base,documentID:node.firstText("document"),highlights:node.kbStrings("chunks"))
                    }
                }
            }
            let related = edges.filter { $0.firstText("source") == key || $0.firstText("target") == key }
            ForEach(related.indices,id:\.self) { index in
                let edge = related[index]
                let outgoing = edge.firstText("source") == key
                let other = edge.firstText(outgoing ? "target" : "source")
                if let destination = nodes.first(where:{ $0.kbNode == other }) {
                    Button {
                        selection = other; listMode = false
                    } label: {
                        Label([edge.firstText("name"),destination.firstText("name","title","slug")].filter { !$0.isEmpty }.joined(separator:" · "),
                              systemImage:outgoing ? "arrow.right" : "arrow.left")
                    }.buttonStyle(.borderless)
                }
            }
        }.padding(.vertical,6)
    }
}

private struct KnowledgeCanvas: View {
    let nodes: [AdminRecord]
    let edges: [AdminRecord]
    @Binding var selection: String
    @State private var zoom = 1.0
    @State private var positions = [String:CGPoint]()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func position(_ index: Int,side: CGFloat) -> CGPoint {
        if let value = positions[nodes[index].kbNode] { return CGPoint(x:value.x*side,y:value.y*side) }
        let angle = Double(index) * 2.3999632297
        let distance = (side/2-52) * sqrt((Double(index)+0.5)/Double(nodes.count))
        return CGPoint(x:side/2+distance*cos(angle),y:side/2+distance*sin(angle))
    }

    var body: some View {
        let side = max(310, CGFloat(105 * sqrt(Double(nodes.count)))) * zoom
        let points = Dictionary(nodes.indices.map { (nodes[$0].kbNode,position($0,side:side)) },uniquingKeysWith:{ first,_ in first })
        VStack {
            HStack {
                Image(systemName:"minus.magnifyingglass")
                Slider(value:$zoom,in:0.75...2.5).accessibilityLabel(L10n.text("缩放关系图"))
                Image(systemName:"plus.magnifyingglass")
                Button(L10n.text("复位")) { positions = [:]; zoom = 1; selection = "" }.buttonStyle(.borderless)
            }
            ScrollView([.horizontal,.vertical]) {
                ZStack(alignment:.topLeading) {
                    Canvas { context,_ in
                        for edge in edges {
                            let source = edge.firstText("source"), target = edge.firstText("target")
                            guard let a = points[source], let b = points[target] else { continue }
                            let marked = source == selection || target == selection
                            let angle = atan2(b.y-a.y,b.x-a.x)
                            let head = CGPoint(x:b.x-12*cos(angle),y:b.y-12*sin(angle))
                            var path = Path()
                            path.move(to:a); path.addLine(to:head)
                            for shift in [-0.48,0.48] {
                                path.move(to:head)
                                path.addLine(to:CGPoint(x:head.x-8*cos(angle+shift),y:head.y-8*sin(angle+shift)))
                            }
                            context.stroke(path,with:.color(Color("Jade").opacity(marked ? 0.95 : 0.27)),lineWidth:marked ? 2 : 1)
                            if marked && !edge.firstText("name").isEmpty {
                                context.draw(Text(edge.firstText("name")).font(.caption),at:CGPoint(x:(a.x+b.x)/2,y:(a.y+b.y)/2))
                            }
                        }
                    }
                    ForEach(nodes,id:\.kbNode) { node in
                        if let point = points[node.kbNode] {
                            let active = selection == node.kbNode
                            Button { selection = node.kbNode } label: {
                                Circle().fill(active ? Color.orange : Color("Jade")).frame(width:active ? 22 : 16,height:active ? 22 : 16)
                                    .frame(width:44,height:44).contentShape(Circle())
                                    .overlay(alignment:.bottom) {
                                        if nodes.count < 40 || active {
                                            Text(node.firstText("name","title","slug")).font(.caption2).lineLimit(1)
                                                .frame(width:94).background(.regularMaterial,in:Capsule()).offset(y:10).allowsHitTesting(false)
                                        }
                                    }
                            }.buttonStyle(.plain)
                            .accessibilityLabel(node.firstText("name","title","slug"))
                            .accessibilityAddTraits(active ? .isSelected : [])
                            .simultaneousGesture(DragGesture(minimumDistance:8,coordinateSpace:.named("knowledgeCanvas")).onChanged { value in
                                let x = min(max(22,value.location.x),side-22)
                                let y = min(max(22,value.location.y),side-22)
                                positions[node.kbNode] = CGPoint(x:x/side,y:y/side)
                                selection = node.kbNode
                            })
                            .position(point)
                        }
                    }
                }.frame(width:side,height:side).coordinateSpace(name:"knowledgeCanvas")
                    .animation(reduceMotion ? nil : .easeOut(duration:0.18),value:selection)
            }.frame(height:330).defaultScrollAnchor(.center)
        }
    }
}
