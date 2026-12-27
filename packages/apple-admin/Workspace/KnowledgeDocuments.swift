import SwiftUI
import UniformTypeIdentifiers

struct KnowledgeDocuments: View {
    @ObservedObject var session: AdminSession
    let id: String
    @State private var tab = 0
    @State private var page = 1
    @State private var revision = 0
    @State private var source = ""
    @State private var term = ""
    @State private var query = ""
    @State private var document: AdminRecord = [:]
    @State private var rows = [AdminRecord]()
    @State private var graph = AdminRecord()
    @State private var total = 0
    @State private var error = ""
    @State private var busy = false
    @State private var importing = false
    @State private var action: Operation?
    private var base: String { "/ai/admin/knowledge-bases/" + id }

    var body: some View {
        VStack(spacing:8) {
            Picker(L10n.text("视图"),selection:$tab) {
                Text(L10n.text("文档")).tag(0)
                Text("Wiki").tag(1)
                Text(L10n.text("实体图谱")).tag(2)
            }
            .labelsHidden().pickerStyle(.segmented).padding(.horizontal)
            .onChange(of:tab) { _,_ in page = 1; query = ""; term = ""; document = [:] }
            if tab != 0 {
                HStack {
                    TextField(L10n.text("搜索"),text:$term).onSubmit { query = term; page = 1 }
                    Button(L10n.text("查询")) { query = term; page = 1 }
                }.padding(.horizontal)
            }
            List {
                if busy { ProgressView() }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                if tab == 0 {
                    Section {
                        TextField(L10n.text("书名、作者、版本或来源"),text:$source)
                        Button { importing = true } label: { Label(L10n.text("上传文档"),systemImage:"doc.badge.plus") }
                        Button(L10n.text("录入文本")) {
                            action = Operation("录入文本","POST",base+"/documents",
                                               [.init("title"),.init("content",.memo),.init("source",.text,"出处")],
                                               initial:["source":source])
                        }
                    }
                }
                if tab == 2 && !rows.isEmpty {
                    Section {
                        KnowledgeNetwork(nodes:rows,edges:graph["edges"] as? [AdminRecord] ?? [])
                    }
                }
                if !document.isEmpty { Section(L10n.text("详情")) { RecordFields(data:document) } }
                if rows.isEmpty && !busy && error.isEmpty { ContentUnavailableView(L10n.text("暂无记录"),systemImage:"doc.text") }
                ForEach(rows.indices,id:\.self) { index in
                    let item = rows[index]
                    DisclosureGroup(item.recordTitle.isEmpty ? item.firstText("file_name","slug") : item.recordTitle) {
                        if tab == 0 {
                            let path = base+"/documents/"+item.identifier
                            if let policy = item["policy"] as? AdminRecord {
                                Button(L10n.text("审核与出处")) {
                                    action = Operation("审核文档","PUT",path,[.init("enabled",.boolean,"审核启用"),.init("source",.text,"出处")],
                                                       fixed:policy,initial:policy,destructive:true,message:"启用后，已绑定知识库的智能体可以引用此资料。")
                                }
                            }
                            NavigationLink(L10n.text("查看分段")) {
                                DataPanel(session:session,resource:Resource("分段",path+"/chunks"))
                            }
                            Button(L10n.text("重新解析")) {
                                action = Operation("重新解析","POST",path+"/reparse",destructive:true,message:"重新解析后需复核文档。")
                            }
                            Button(L10n.text("删除文档"),role:.destructive) {
                                action = Operation("删除文档","DELETE",path,destructive:true,message:item.recordTitle)
                            }
                        } else if tab == 1 {
                            Button(L10n.text("阅读全文")) { Task { await openPage(item.firstText("slug")) } }
                        }
                        RecordFields(data:item)
                    }
                }
                if total > rows.count && tab != 2 {
                    HStack {
                        Button(L10n.text("上一页")) { page -= 1 }.disabled(page == 1)
                        Spacer()
                        Text("\(page)")
                        Spacer()
                        Button(L10n.text("下一页")) { page += 1 }.disabled(page*20 >= total)
                    }.buttonStyle(.borderless)
                }
            }
            .scrollContentBackground(.hidden)
        }
        .background(Color("Paper"))
        .navigationTitle(L10n.text("知识库"))
        .task(id:"\(tab):\(page):\(query):\(revision)") { await load() }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.data]) { result in
            Task {
                busy = true
                defer { busy = false }
                do {
                    _ = try await session.uploadFile(result.get(),endpoint:base+"/upload",extra:["source":source])
                    revision += 1
                } catch { self.error = error.localizedDescription }
            }
        }
        .sheet(item:$action) { item in OperationsEditor(session:session,action:item) { _ in revision += 1 } }
    }

    private func load() async {
        busy = true
        error = ""
        rows = []
        defer { if !Task.isCancelled { busy = false } }
        do {
            let suffix = ["/documents","/wiki/pages","/graph"][tab]
            let result = try await session.object("GET",base+suffix,query:["query":query,"page":String(page)])
            if Task.isCancelled { return }
            let key = ["list","pages","nodes"][tab]
            rows = result[key] as? [AdminRecord] ?? []
            total = result["total"] as? Int ?? rows.count
            graph = tab == 2 ? result : [:]
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func openPage(_ slug:String) async {
        do { document = try await session.object("GET",base+"/wiki/page",query:["slug":slug]) }
        catch { self.error = error.localizedDescription }
    }
}

private struct KnowledgeNetwork: View {
    let nodes:[AdminRecord]
    let edges:[AdminRecord]
    @State private var selected = ""
    var body: some View {
        VStack {
            GeometryReader { geometry in
                let entries = Array(nodes.prefix(26))
                let radius = min(geometry.size.width,geometry.size.height) * 0.42
                let center = CGPoint(x:geometry.size.width/2,y:geometry.size.height/2)
                let positions = entries.indices.map { index in
                    let angle = Double(index) * 2 * Double.pi / Double(max(entries.count,1))
                    return CGPoint(x:center.x + radius * cos(angle),y:center.y + radius * sin(angle))
                }
                Canvas { context,_ in
                    for edge in edges {
                        guard let a = entries.firstIndex(where:{ $0.identifier == edge.firstText("source") }),
                              let b = entries.firstIndex(where:{ $0.identifier == edge.firstText("target") }) else { continue }
                        let highlighted = !selected.isEmpty && [entries[a].identifier,entries[b].identifier].contains(selected)
                        var line = Path()
                        line.move(to:positions[a])
                        line.addLine(to:positions[b])
                        context.stroke(line,with:.color(Color("Jade").opacity(highlighted ? 1 : 0.20)),lineWidth:highlighted ? 2 : 1)
                    }
                }
                ForEach(entries.indices,id:\.self) { index in
                    let node = entries[index]
                    Button { selected = node.identifier } label: {
                        Circle().fill(selected == node.identifier ? Color.orange : Color("Jade")).frame(width:15,height:15)
                            .frame(width:34,height:34).contentShape(Circle())
                    }.buttonStyle(.plain).accessibilityLabel(node.recordTitle).position(positions[index])
                }
            }.frame(height:280)
            if let node = nodes.first(where: { $0.identifier == selected }) {
                Text(node.recordTitle).font(.headline)
                ForEach(edges.indices,id:\.self) { index in
                    let edge = edges[index]
                    if [edge.firstText("source"),edge.firstText("target")].contains(selected) {
                        Text(edge.firstText("name")).font(.caption)
                    }
                }
            }
        }
    }
}
