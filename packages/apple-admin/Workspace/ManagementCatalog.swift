import SwiftUI
import SceneKit

struct CatalogCategory: Identifiable, Equatable {
    var id: Int = 0
    var parent: Int = 0
    var name = ""
    var level = 1
    var sort = 0

    init(parent: CatalogCategory? = nil) {
        self.parent = parent?.id ?? 0
        level = (parent?.level ?? 0) + 1
    }

    init(_ row: AdminRecord) throws {
        guard let id = row["id"] as? Int, id > 0, let parent = row["parentId"] as? Int,
              let level = row["level"] as? Int, let name = row["name"] as? String else {
            throw AdminIssue("分类资料不完整")
        }
        self.id = id
        self.parent = parent
        self.level = level
        self.name = name
        sort = row["sort"] as? Int ?? 0
    }

    var payload: AdminRecord {
        ["name":name.trimmingCharacters(in:.whitespacesAndNewlines),"parentId":parent,"level":level,"sort":sort]
    }
}

struct CatalogTree {
    struct Item: Identifiable {
        let category: CatalogCategory
        let title: String
        let ancestors: [Int]
        let hasChildren: Bool
        var id: Int { category.id }
    }
    var items = [Item]()

    init(_ rows: [AdminRecord] = []) throws {
        var list = [CatalogCategory]()
        func append(_ entries: [AdminRecord]) throws {
            for entry in entries {
                list.append(try CatalogCategory(entry))
                if let children = entry["children"] as? [AdminRecord] { try append(children) }
            }
        }
        try append(rows)
        list.sort { ($0.sort,$0.id) < ($1.sort,$1.id) }
        let children = Dictionary(grouping: list, by: \.parent)
        func visit(_ parent: Int, _ prefix: String, _ ancestors: [Int]) throws {
            for category in children[parent] ?? [] {
                guard !ancestors.contains(category.id), ancestors.count < 5 else { throw AdminIssue("分类层级异常，请核对父级") }
                let title = prefix + category.name
                items.append(.init(category:category,title:title,ancestors:ancestors,hasChildren:children[category.id] != nil))
                try visit(category.id, title + " / ", ancestors + [category.id])
            }
        }
        try visit(0,"",[])
        guard Set(list.map(\.id)).count == list.count, items.count == list.count else {
            throw AdminIssue("分类编号重复或父级关联异常，请核对分类")
        }
    }

    func parents(for row: CatalogCategory) -> [Item] {
        let depth = items.filter { $0.ancestors.contains(row.id) }.map { $0.category.level - row.level }.max() ?? 0
        return items.filter { $0.id != row.id && !$0.ancestors.contains(row.id) && $0.category.level + 1 + depth <= 5 }
    }

    func visible(collapsed: Set<Int>, search: String) -> [Item] {
        items.filter { item in
            search.isEmpty ? collapsed.isDisjoint(with:item.ancestors) : item.title.localizedCaseInsensitiveContains(search)
        }
    }
}

struct ProductCategories: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var tree: CatalogTree?
    @State private var collapsed = Set<Int>()
    @State private var term = ""
    private var query: String { term.trimmingCharacters(in: .whitespacesAndNewlines) }
    @State private var editor: CatalogCategory?
    @State private var deleting: CatalogCategory?
    @State private var busy = false
    @State private var error = ""
    @State private var notice = ""
    private let root = "/admin/products/categories"
    private var writable: Bool { session.can("platform.products.write") }

    var body: some View {
        VStack(spacing:0) {
            HStack {
                TextField(L10n.text("搜索分类"), text:$term)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("catalog.category.search")
                if !term.isEmpty {
                    Button { term = "" } label: {
                        Label(L10n.text("清空搜索"), systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("catalog.category.clear")
                }
                if writable {
                    Button { editor = CatalogCategory() } label: { Label(L10n.text("新建分类"),systemImage:"plus") }
                        .managementTab(selected:true).disabled(tree == nil || busy)
                        .accessibilityIdentifier("catalog.category.create")
                }
            }.padding(.horizontal,16).padding(.vertical,10)
            List {
                TempleFeedback(loading:busy,notice:notice,error:error) { navigation.revision += 1 }
                if let tree {
                    Section(L10n.text("商城导航预览")) {
                        ScrollView(.horizontal) {
                            HStack {
                                Button(L10n.text("全部好物")) { term = "" }.managementTab(selected:term.isEmpty)
                                ForEach(tree.items) { item in
                                    Button(item.title) { term = item.title }.managementTab(selected:term == item.title)
                                }
                            }.padding(.vertical,6)
                        }
                    }
                    let entries = tree.visible(collapsed:collapsed,search:query)
                    if tree.items.isEmpty {
                        ContentUnavailableView(L10n.text("暂无分类"),systemImage:"tray")
                    } else if entries.isEmpty {
                        ContentUnavailableView.search(text: query)
                    }
                    Section {
                        ForEach(entries) { item in categoryRow(item) }
                    } header: {
                        HStack {
                            let count = query.isEmpty ? tree.items.count : entries.count
                            Text(L10n.text("共 \(count) 个分类"))
                                .contentTransition(reduced ? .identity : .numericText())
                                .animation(reduced ? nil : .snappy(duration: 0.2), value: count)
                            Spacer()
                            if query.isEmpty && tree.items.contains(where: \.hasChildren) {
                                Button(L10n.lookup(collapsed.isEmpty ? "全部收起" : "全部展开")) {
                                    collapsed = collapsed.isEmpty ? Set(tree.items.filter(\.hasChildren).map(\.id)) : []
                                }.buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }.scrollContentBackground(.hidden).refreshable { await load() }
        }
        .animation(reduced ? nil : .easeOut(duration:0.18),value:collapsed)
        .task(id:navigation.revision) { await load() }
        .sheet(item:$editor) { row in
            if let tree {
                CategoryEditor(initial:row,tree:tree) { draft in
                    guard writable else { throw AdminIssue("没有修改商品分类的权限") }
                    let creating = draft.id == 0
                    _ = try await session.request(creating ? "POST":"PUT",creating ? root:root+"/\(draft.id)",body:draft.payload)
                    editor = nil
                    term = ""
                    collapsed.subtract((tree.items.first { $0.id == draft.parent }?.ancestors ?? []) + [draft.parent])
                    notice = creating ? "分类已创建":"分类已更新"
                    await load()
                }
            }
        }
        .confirmationDialog(L10n.text("确认删除此分类？"),
             isPresented:Binding(get:{deleting != nil},set:{if !$0 { deleting = nil }}),
             titleVisibility:.visible,presenting:deleting) { row in
            Button(L10n.text("删除分类"),role:.destructive) { Task { await remove(row) } }
        } message: { row in Text(row.name) }
    }

    private func categoryRow(_ item: CatalogTree.Item) -> some View {
        let row = item.category
        return HStack {
            if item.hasChildren && query.isEmpty {
                Button {
                    if !collapsed.insert(row.id).inserted { collapsed.remove(row.id) }
                } label: {
                    Image(systemName:"chevron.right").rotationEffect(.degrees(collapsed.contains(row.id) ? 0:90))
                        .frame(width:30,height:44).contentShape(Rectangle())
                }.buttonStyle(.borderless).accessibilityLabel(L10n.lookup(collapsed.contains(row.id) ? "展开子分类":"收起子分类"))
            } else { Image(systemName:"tag").frame(width:30).foregroundStyle(.secondary) }
            VStack(alignment:.leading,spacing:5) {
                Text(query.isEmpty ? row.name : item.title).font(.headline)
                Text(L10n.text("第 \(row.level) 级 · 排序 \(row.sort)")).font(.caption).foregroundStyle(.secondary)
                Text(L10n.text("编号 \(row.id) · 父级 \(row.parent)")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if writable {
                Menu {
                    if row.level < 5 {
                        Button(L10n.text("新增子分类")) { editor = CatalogCategory(parent:row) }
                    }
                    Button(L10n.text("编辑")) { editor = row }
                    Button(L10n.text("删除"),role:.destructive) { deleting = row }.disabled(item.hasChildren)
                    if item.hasChildren { Text(L10n.text("请先处理子分类")) }
                } label: {
                    Label(L10n.text("分类操作"),systemImage:"ellipsis.circle").labelStyle(.iconOnly)
                }
                .disabled(busy)
                .accessibilityIdentifier("catalog.category.menu.\(row.id)")
                .accessibilityLabel(L10n.text("分类操作") + " · " + item.title)
            }
        }.padding(.leading,query.isEmpty ? CGFloat(item.ancestors.count * 14) : 0).padding(.vertical,5)
    }

    private func remove(_ row: CatalogCategory) async {
        guard writable, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await session.request("DELETE",root+"/\(row.id)")
            notice = "分类已删除"
            await load()
        } catch { self.error = error.localizedDescription; notice = "" }
    }

    private func load() async {
        busy = true
        defer { if !Task.isCancelled { busy = false } }
        do {
            let result = try await session.object("GET",root,query:["page":"1","size":"100"])
            try Task.checkCancellation()
            tree = try CatalogTree(TempleContract.list(result))
            error = ""
        } catch { if !Task.isCancelled { self.error = error.localizedDescription; tree = nil } }
    }
}

private struct CategoryEditor: View {
    let initial: CatalogCategory
    let tree: CatalogTree
    let save: (CatalogCategory) async throws -> Void
    @State private var row: CatalogCategory
    @State private var busy = false
    @State private var error = ""
    @State private var discard = false
    @Environment(\.dismiss) private var dismiss

    init(initial: CatalogCategory, tree: CatalogTree, save: @escaping (CatalogCategory) async throws -> Void) {
        self.initial = initial
        self.tree = tree
        self.save = save
        _row = State(initialValue:initial)
    }

    var body: some View {
        NavigationStack {
            Form {
                LabeledContent(L10n.text("分类名称")) {
                    TextField(L10n.text("分类名称"), text: $row.name)
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("catalog.category.name")
                }
                Picker(L10n.text("父级分类"),selection:$row.parent) {
                    Text(L10n.text("顶级分类")).tag(0)
                    ForEach(tree.parents(for:row)) { item in Text(item.title).tag(item.id) }
                }
                .onChange(of:row.parent) { _, parent in
                    row.level = (tree.items.first { $0.id == parent }?.category.level ?? 0) + 1
                }
                LabeledContent(L10n.text("层级"),value:String(row.level))
                LabeledContent(L10n.text("排序")) {
                    TextField(L10n.text("排序"), value: $row.sort, format: .number.grouping(.never))
                        .multilineTextAlignment(.trailing).monospacedDigit()
                        .accessibilityIdentifier("catalog.category.sort")
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                }
                if row.sort < 0 { Text(L10n.text("排序不能为负数")).foregroundStyle(.red) }
                TempleFeedback(loading:busy,error:error)
            }.formStyle(.grouped).disabled(busy)
            .navigationTitle(L10n.lookup(row.id == 0 ? "新建分类":"编辑分类"))
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button(L10n.text("取消")) { if row != initial { discard = true } else { dismiss() } }.disabled(busy)
                }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("保存")) {
                        Task {
                            busy = true
                            defer { busy = false }
                            do { try await save(row) } catch { self.error = error.localizedDescription }
                        }
                    }.disabled(busy || row.sort < 0 || !(1...5).contains(row.level) || row.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
            .confirmationDialog(L10n.text("放弃未保存修改？"),isPresented:$discard,titleVisibility:.visible) {
                Button(L10n.text("放弃修改"),role:.destructive) { dismiss() }
            }
        }.interactiveDismissDisabled(busy || initial != row).managementSheet()
    }
}

struct BraceletSnapshot {
    let beads: [AdminRecord]
    let cord: AdminRecord?
    let wrist: Double?
    let allowance: Double?
    init(_ raw: String) throws {
        let data = try JSONSerialization.jsonObject(with:Data(raw.utf8))
        if let legacy = data as? [AdminRecord] {
            var ordered = [AdminRecord]()
            for item in legacy where item.firstText("subtype") != "cord" {
                let count = min(30-ordered.count,max(1,item["quantity"] as? Int ?? 1))
                ordered.append(contentsOf:repeatElement(item,count:count))
            }
            beads = ordered
            cord = legacy.first { $0.firstText("subtype") == "cord" }
            wrist = nil
            allowance = nil
        } else if let document = data as? AdminRecord, let slots = document["beads"] as? [AdminRecord], slots.count <= 60 {
            beads = slots.sorted { ($0["position"] as? Int ?? 0) < ($1["position"] as? Int ?? 0) }
            cord = document["cord"] as? AdminRecord ?? (document["items"] as? [AdminRecord])?.first { $0.firstText("subtype") == "cord" }
            wrist = (document["wristSizeMm"] as? NSNumber)?.doubleValue
            allowance = (document["fitAllowanceMm"] as? NSNumber)?.doubleValue
        } else { throw AdminIssue("作品材料格式无法识别") }
    }

    static func order(_ raw:String) throws -> Self {
        if let wrapper=try JSONSerialization.jsonObject(with:Data(raw.utf8)) as? AdminRecord,
           let nested=wrapper["designData"] as? String {
            return try BraceletSnapshot(nested)
        }
        return try BraceletSnapshot(raw)
    }

    var materials: [AdminRecord] {
        var items = [AdminRecord]()
        for var item in beads + (cord.map { [$0] } ?? []) {
            if let index = items.firstIndex(where: { $0.firstText("materialId") == item.firstText("materialId") && $0.firstText("spec") == item.firstText("spec") }) {
                items[index]["quantity"] = (items[index]["quantity"] as? Int ?? 0) + 1
            } else {
                item["quantity"] = 1
                items.append(item)
            }
        }
        return items
    }

    static func removal(_ row: AdminRecord) -> AdminRecord? {
        guard row.firstText("status") == "public", let revision = row["revision"] as? Int, revision > 0 else { return nil }
        return ["revision":revision,"status":"rejected"]
    }
}

struct BraceletModeration: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var items: [AdminRecord] = []
    @State private var query = ""
    @State private var search = ""
    @State private var status = "public"
    @State private var page = 1
    @State private var total = 0
    @State private var busy = false
    @State private var error = ""
    @State private var notice = ""
    @State private var removing: AdminRecord?
    private let root = "/admin/diy/designs"
    private let labels = ["":"全部状态","public":"已发布","private":"私密草稿","pending_review":"待审核","approved":"已通过","rejected":"已下架"]

    var body: some View {
        VStack(spacing:0) {
            HStack {
                TextField(L10n.text("搜索设计名称"), text:$search).textFieldStyle(.roundedBorder)
                    .onSubmit { submit() }
                Button { submit() } label: {
                    Label(L10n.text("查询"),systemImage:"magnifyingglass").labelStyle(.iconOnly)
                }.managementTab(selected:true)
                Picker(L10n.text("状态"),selection:$status) {
                    ForEach(["","public","private","pending_review","approved","rejected"],id:\.self) { key in
                        Text(L10n.lookup(labels[key] ?? key)).tag(key)
                    }
                }.labelsHidden().fixedSize().onChange(of:status) { _,_ in submit() }
            }.padding(.horizontal,16).padding(.vertical,10)
            List {
                TempleFeedback(loading:busy,notice:notice,error:error) { navigation.revision += 1 }
                if !busy && error.isEmpty && items.isEmpty {
                    ContentUnavailableView(L10n.text("暂无作品"),systemImage:"circle.dotted")
                }
                ForEach(items,id:\.identifier) { row in design(row) }
            }.scrollContentBackground(.hidden).refreshable { await load() }
            TemplePager(page:$page,total:total,size:20).padding(.horizontal,16).disabled(busy)
        }
        .animation(reduced ? nil : .easeOut(duration:0.18),value:status)
        .task(id:[String(navigation.revision),status,query,String(page)]) { await load() }
        .confirmationDialog(L10n.text("确认下架设计？"),
            isPresented:Binding(get:{removing != nil},set:{if !$0 { removing = nil }}),
            titleVisibility:.visible,presenting:removing) { row in
            Button(L10n.text("下架设计"),role:.destructive) { Task { await remove(row) } }
        } message: { row in
            Text(row.recordTitle + "\n" + L10n.text("下架后，公开链接、复制和新定制将停止。已有副本和订单保留。"))
        }
    }

    private func design(_ row: AdminRecord) -> some View {
        let state = row.firstText("status")
        let source = row["sourceDesignId"] as? Int ?? 0
        return VStack(alignment:.leading,spacing:8) {
            HStack {
                Text(row.recordTitle).font(.headline)
                Spacer()
                Text(L10n.lookup(labels[state] ?? state)).foregroundStyle(.secondary).font(.callout)
            }
            if !row.firstText("description").isEmpty { Text(row.firstText("description")).lineLimit(3) }
            Text(L10n.text("作者编号 \(row.firstText("userId"))") + " · " +
                 (source > 0 ? L10n.text("作品 #\(source) 的副本"):L10n.text("原创设计"))).foregroundStyle(.secondary)
            LabeledContent(L10n.text("材料参考价"),value:AdminDisplay.value(row["totalPrice"],"price")).monospacedDigit()
            Text(row.firstText("updateTime","createTime")).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            if state == "public" {
                HStack {
                    NavigationLink { BraceletPublication(session:session,id:row.identifier) } label: {
                        Label(L10n.text("查看作品"),systemImage:"eye")
                    }.buttonStyle(.borderless)
                    Spacer()
                    if session.can("platform.diy.write") {
                        CommerceEnglish(session:session,kind:"diy-design",id:row.identifier)
                        Button(L10n.text("下架"),role:.destructive) { removing = row }
                            .buttonStyle(.bordered).disabled(BraceletSnapshot.removal(row) == nil || busy)
                    }
                }.frame(minHeight:44)
            } else { Text(L10n.text("仅作者可编辑")).font(.caption).foregroundStyle(.secondary) }
        }.padding(.vertical,8)
    }

    private func submit() {
        page = 1
        query = search.trimmingCharacters(in:.whitespacesAndNewlines)
    }

    private func load() async {
        busy = true
        error = ""
        defer { if !Task.isCancelled { busy = false } }
        do {
            let result = try await session.object("GET",root,query:["keyword":query,"status":status,"page":String(page),"size":"20"])
            try Task.checkCancellation()
            items = try TempleContract.list(result)
            total = result["total"] as? Int ?? items.count
            if page > 1 && items.isEmpty { page -= 1 }
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription; items = []; total = 0 }
        }
    }

    private func remove(_ row: AdminRecord) async {
        guard !busy, session.can("platform.diy.write"), let body = BraceletSnapshot.removal(row) else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await session.request("PUT",root + "/" + TempleContract.segment(row.identifier) + "/status",body:body)
            notice = "作品已下架"
            await load()
        } catch { self.error = error.localizedDescription; notice = "" }
    }
}

private struct BraceletPublication: View {
    let session: AdminSession
    let id: String
    @State private var published: AdminRecord = [:]
    @State private var snapshot: BraceletSnapshot?
    @State private var scene: SCNScene?
    @State private var error = ""
    @State private var reload = 0
    @State private var reset = 0

    var body: some View {
        List {
            if let snapshot {
                if let scene {
                    SceneView(scene:scene,options:[.allowsCameraControl,.autoenablesDefaultLighting],antialiasingMode:.multisampling4X)
                        .frame(height:305).clipShape(RoundedRectangle(cornerRadius:18))
                        .accessibilityLabel(L10n.text("手串搭配预览")).id(reset)
                    Button(L10n.text("恢复视角")) { reset += 1 }
                }
                Section {
                    Text(published.firstText("name")).font(.title2.weight(.semibold))
                    Text(published.firstText("description"))
                    if !published.firstText("authorName").isEmpty {
                        LabeledContent(L10n.text("作者"),value:published.firstText("authorName"))
                    }
                    LabeledContent(L10n.text("材料参考价"),value:AdminDisplay.value(published["totalPrice"],"price"))
                    if let wrist = snapshot.wrist { LabeledContent(L10n.text("手围"),value:wrist.formatted() + " mm") }
                    if let allowance = snapshot.allowance { LabeledContent(L10n.text("松量"),value:allowance.formatted() + " mm") }
                } footer: {
                    Text(L10n.text("按已发布作品的珠序、颜色与尺寸示意搭配。天然纹理和复杂挂件以实物为准。"))
                }
                let items = snapshot.materials
                Section(L10n.text("用料")) {
                    if items.isEmpty { Text(L10n.text("作品尚未添加材料")).foregroundStyle(.secondary) }
                    ForEach(items.indices,id:\.self) { index in
                        let part = items[index]
                        let count = part["quantity"] as? Int ?? 1
                        let price = (part["unitPrice"] as? NSNumber)?.decimalValue
                        HStack {
                            VStack(alignment:.leading,spacing:5) {
                                Text(part.firstText("materialName","name","materialId")).font(.headline)
                                Text(part.firstText("spec") + " × \(count)").foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let price { Text((price * Decimal(count)).formatted(.currency(code:"CNY").locale(Locale(identifier:"zh_CN")))) }
                        }
                    }
                }
            } else { TempleFeedback(loading:error.isEmpty,error:error) { reload += 1 } }
        }
        .navigationTitle(L10n.text("公开作品预览")).scrollContentBackground(.hidden)
        .task(id:reload) {
            do {
                error = ""
                let result = try await session.object("GET","/diy/designs/"+TempleContract.segment(id),query:["view":"published"])
                try Task.checkCancellation()
                let design = try BraceletSnapshot(result.firstText("designData"))
                published = result
                if !design.beads.isEmpty { scene = Self.render(design.beads) }
                snapshot = design
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }

    fileprivate static func render(_ beads:[AdminRecord]) -> SCNScene {
        #if os(iOS)
        typealias Pigment = UIColor
        #else
        typealias Pigment = NSColor
        #endif
        let scene = SCNScene()
        scene.background.contents = Pigment.clear
        let diameter = beads.map { CGFloat(max(1,min(60,($0["diameterMm"] as? NSNumber)?.doubleValue ?? 10))) }
        let widths = beads.indices.map { i in diameter[i] * (beads[i].firstText("shape") == "disc" ? 0.5 : 1) }
        let circumference = widths.reduce(0,+)
        let largest = diameter.max() ?? 10
        let radius = max(circumference / (2 * .pi), largest * 1.05)
        let cord = SCNTorus(ringRadius:radius,pipeRadius:largest * 0.035)
        cord.firstMaterial?.diffuse.contents = Pigment.brown
        scene.rootNode.addChildNode(SCNNode(geometry:cord))
        var distance: CGFloat = 0
        for (i, bead) in beads.enumerated() {
            let angle = (distance + widths[i]/2) / circumference * 2 * .pi
            distance += widths[i]
            let size = diameter[i]
            let shape = bead.firstText("shape")
            let hanging = ["pendant","tassel"].contains(bead.firstText("subtype"))
            let geometry: SCNGeometry
            if shape == "disc" || shape == "barrel" {
                let cylinder = SCNCylinder(radius:size/2,height:widths[i]*0.98)
                cylinder.radialSegmentCount = 32
                geometry = cylinder
            } else {
                let sphere = SCNSphere(radius:size * 0.49)
                sphere.segmentCount = shape == "faceted" ? 10 : 32
                geometry = sphere
            }
            let color = UInt32(bead.firstText("colorHex").dropFirst(),radix:16) ?? 0x8D7963
            let material = SCNMaterial()
            material.diffuse.contents = Pigment(red:CGFloat((color >> 16) & 255)/255,
                                               green:CGFloat((color >> 8) & 255)/255,
                                               blue:CGFloat(color & 255)/255,alpha:1)
            material.lightingModel = .physicallyBased
            material.roughness.contents = bead.firstText("finish") == "matte" ? 0.77 : 0.28
            material.metalness.contents = bead.firstText("materialType") == "metal" ? 0.88 : 0.07
            geometry.materials = [material]
            let node = SCNNode(geometry:geometry)
            let r = hanging ? radius + size * 0.55 : radius
            node.simdPosition = [Float(r * sin(angle)),0,Float(r * cos(angle))]
            node.simdEulerAngles = [0,Float(angle),.pi/2]
            if hanging { node.simdScale = [0.80,0.85,1.65] }
            scene.rootNode.addChildNode(node)
        }
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = Double(radius + largest * 1.4) * 1.16
        camera.simdPosition = [0,Float(radius*3),Float(radius)]
        camera.look(at:SCNVector3Zero)
        scene.rootNode.addChildNode(camera)
        return scene
    }
}


/// Previews only the immutable order snapshot, never a newer gallery revision.
struct OrderBraceletPreview: View {
    let raw:String
    @State private var scene:SCNScene?
    @State private var message = ""
    @State private var reset = 0

    var body:some View {
        Section(L10n.text("下单时的搭配")) {
            if let scene {
                SceneView(scene:scene,options:[.allowsCameraControl,.autoenablesDefaultLighting],antialiasingMode:.multisampling4X)
                    .frame(height:245).clipShape(RoundedRectangle(cornerRadius:18))
                    .accessibilityLabel(L10n.text("订单搭配预览")).id(reset)
                Button(L10n.text("恢复视角")) { reset += 1 }
                Text(L10n.text("按订单保存的珠序与尺寸预览，天然纹理和复杂挂件以实物为准。"))
                    .font(.footnote).foregroundStyle(.secondary)
            } else if !message.isEmpty { Text(L10n.lookup(message)).foregroundStyle(.secondary) }
        }
        .task(id:raw) {
            scene=nil
            guard let snapshot=try? BraceletSnapshot.order(raw), !snapshot.beads.isEmpty else {
                message="当前订单未保存可预览的珠序，请按下方用料明细核对。"
                return
            }
            message=""
            scene=BraceletPublication.render(snapshot.beads)
        }
    }
}
