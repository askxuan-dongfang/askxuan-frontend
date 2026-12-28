import SwiftUI
import UniformTypeIdentifiers

extension Binding where Value == AdminRecord {
    func text(_ key: String) -> Binding<String> {
        Binding<String>(get:{ wrappedValue.firstText(key) }, set:{ wrappedValue[key] = $0 })
    }
    func whole(_ key: String) -> Binding<Int> {
        Binding<Int>(get:{ wrappedValue[key] as? Int ?? 0 }, set:{ wrappedValue[key] = $0 })
    }
    func decimal(_ key: String, divisor: Double = 1) -> Binding<Double> {
        Binding<Double>(get:{ ((wrappedValue[key] as? NSNumber)?.doubleValue ?? 0) / divisor }, set:{ value in
            if divisor == 1 { wrappedValue[key] = value }
            else if value.isFinite && abs(value) < 1e12 { wrappedValue[key] = Int((value * divisor).rounded()) }
        })
    }
    func flag(_ key: String) -> Binding<Bool> {
        Binding<Bool>(get:{ wrappedValue[key] as? Bool == true }, set:{ wrappedValue[key] = $0 })
    }
    func timestamp(_ key: String) -> Binding<Date> {
        Binding<Date>(get:{ Date(timeIntervalSince1970: (wrappedValue[key] as? NSNumber)?.doubleValue ?? 0) },
                      set:{ wrappedValue[key] = Int($0.timeIntervalSince1970) })
    }
}

struct CommerceImageInput: View {
    let session: AdminSession
    let label: String
    @Binding var value: String
    @State private var importing = false
    @State private var uploading = false
    @State private var error = ""

    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                if let url = Self.image(value, origin:session.origin) {
                    AsyncImage(url:url) { image in image.resizable().scaledToFit() } placeholder: { Color("Jade").opacity(0.07) }
                        .frame(width:58,height:58).clipShape(RoundedRectangle(cornerRadius:8))
                }
                TextField(L10n.lookup(label),text:$value,prompt:Text(L10n.text("上传图片或粘贴图片链接")))
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .keyboardType(.URL).textInputAutocapitalization(.never)
                    #endif
                if uploading { ProgressView().controlSize(.small) }
                else {
                    Button(L10n.text("选择图片"),systemImage:"photo.badge.plus") { importing = true }
                        .buttonStyle(.bordered).labelStyle(.iconOnly)
                }
            }
            if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.image]) { result in
            guard case .success(let url) = result else { return }
            uploading = true
            error = ""
            Task {
                defer { uploading = false }
                do {
                    let row = try await session.uploadFile(url,endpoint:"/files/upload")
                    let path = row.firstText("url","fileUrl","path")
                    guard !path.isEmpty else { throw AdminIssue("未收到图片地址") }
                    value = path
                } catch { self.error = error.localizedDescription }
            }
        }
    }

    static func image(_ raw:String,origin:URL) -> URL? {
        guard !raw.isEmpty, !raw.hasPrefix("//"), !raw.contains("\\"),
              let url = URL(string:raw,relativeTo:origin)?.absoluteURL,
              url.user == nil && url.password == nil else { return nil }
        if url.scheme == "https",raw.hasPrefix("/") || raw.hasPrefix("https://") { return url }
        #if DEBUG
        if origin.host == "127.0.0.1",url.host == "127.0.0.1",url.scheme == "http",
           raw.hasPrefix("/") || raw.hasPrefix("http://127.0.0.1:") { return url }
        #endif
        return nil
    }
}

extension AdminSession {
    func queueEnglish(_ kind:String, _ id:String) async -> Bool {
        guard !id.isEmpty else { return false }
        do {
            _ = try await request("POST","/ai/admin/catalog-translations/\(kind)/\(id)")
            return true
        } catch { return false }
    }
}

struct CommerceEnglish: View {
    let session: AdminSession
    let kind: String
    let id: String
    @State private var open = false
    var body: some View {
        Button(L10n.text("管理英文")) { open = true }
            .buttonStyle(.bordered)
            .sheet(isPresented:$open) { CommerceTranslation(session:session,endpoint:"/ai/admin/catalog-translations/\(kind)/\(id)") }
    }
}

private struct CommerceTranslation: View {
    let session: AdminSession
    let endpoint: String
    @Environment(\.dismiss) private var dismiss
    @State private var current = AdminRecord()
    @State private var fields = [String:String]()
    @State private var busy = false
    @State private var failure = ""
    private var source: [String:String] { current["source"] as? [String:String] ?? [:] }
    private var pending: Bool { ["queued","translating"].contains(current.firstText("status")) }

    var body: some View {
        NavigationStack {
            Form {
                if !failure.isEmpty {
                    Text(failure).foregroundStyle(.red)
                    Button(L10n.text("重新读取")) { Task { await update("GET") } }
                }
                let state = current.firstText("status")
                LabeledContent(L10n.text("状态"),value:["missing":"待翻译","queued":"排队中","translating":"翻译中","review":"待复核","published":"已发布","failed":"失败"][state] ?? state)
                Button(L10n.text("提交翻译任务")) { Task { await update("POST") } }.disabled(pending)
                ForEach(source.keys.sorted(),id:\.self) { key in
                    Section(AdminDisplay.label(key)) {
                        Text(source[key] ?? "").foregroundStyle(.secondary)
                        TextField(L10n.text("英文"),text:Binding(get:{fields[key] ?? ""},set:{fields[key] = $0}),axis:.vertical)
                            .lineLimit(2...10).disabled(pending)
                    }
                }
                Section {
                    Button(L10n.text("保存英文稿")) { Task { await update("PUT") } }
                    Button(L10n.text("发布英文")) { Task { await update("PUT",publish:true) } }
                        .disabled(source.keys.contains { (fields[$0] ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty })
                }.disabled(pending || source.isEmpty || current.firstText("revision").isEmpty)
            }
            .formStyle(.grouped).disabled(busy)
            .navigationTitle(L10n.text("管理英文"))
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button(L10n.text("完成")) { dismiss() } } }
            .task { await update("GET") }
            .task(id:pending) {
                while pending && !Task.isCancelled {
                    do { try await Task.sleep(for:.seconds(3)) } catch { return }
                    await update("GET")
                }
            }
        }.managementSheet().interactiveDismissDisabled(busy)
    }

    private func update(_ method:String,publish:Bool = false) async {
        guard !busy else { return }
        busy = true
        failure = ""
        defer { busy = false }
        do {
            var body: AdminRecord?
            if method == "PUT" {
                body = ["revision":current.firstText("revision"),"fields":fields.filter { source[$0.key] != nil && !$0.value.isEmpty },"publish":publish]
            }
            current = try await session.object(method,endpoint,body:body)
            fields = current["fields"] as? [String:String] ?? [:]
        } catch { if !Task.isCancelled { failure = error.localizedDescription } }
    }
}

struct CommerceDesk: View {
    @ObservedObject var session: AdminSession
    let path: String
    var body: some View {
        if path == "/marketing/rewards" {
            CommerceRewards(session:session)
        } else if path.contains("/edit") {
            let editing = !path.hasSuffix("/edit")
            let identifier = editing ? String(path.split(separator:"/").last ?? "") : ""
            if path.hasPrefix("/commerce/materials/") {
                CommerceMaterial(session:session, id:identifier)
            } else {
                ProductForm(session:session, id:identifier)
            }
        } else {
            CommerceList(session:session,path:path)
        }
    }
}

private struct PointsDraft: Identifiable {
    let id = UUID()
    let row: AdminRecord
}

private struct CommerceList: View {
    @ObservedObject var session: AdminSession
    let path: String
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var items = [AdminRecord]()
    @State private var categories = [AdminRecord]()
    @State private var count = 0
    @State private var page = 1
    @State private var size = 20
    @State private var search = ""
    @State private var status = ""
    @State private var category = ""
    @State private var busy = false
    @State private var failure = ""
    @State private var notice = ""
    @State private var extra = false
    @State private var report = AdminRecord()
    @State private var editor: PointsDraft?
    @State private var operation: Operation?
    @State private var exporting = false

    private var materials: Bool { path == "/commerce/materials" }
    private var points: Bool { path.contains("points-") }
    private var orders: Bool { path == "/commerce/points-orders" || (points && extra) }
    private var store: Bool { !session.roles.contains("platform_super") }
    private var designs: Bool { materials && extra }
    private var writable: Bool { session.can("platform." + (points ? "points" : materials ? "diy" : "products") + ".write") }
    private var endpoint: String {
        if points { return "/admin/points/" + (orders ? "orders" : "products") }
        if materials { return "/admin/diy/" + (designs ? "designs" : "materials") }
        return "/admin/products"
    }
    private var english: String { points ? "points-product" : designs ? "diy-design" : materials ? "diy-material" : "shop-product" }
    private var states: [String:String] {
        if orders { return ["pending":"待发货","shipped":"已发货","completed":"已完成","cancelled":"已取消"] }
        if points { return ["draft":"草稿","on_sale":"上架","off_sale":"下架"] }
        if designs { return ["private":"私密草稿","public":"已发布","pending_review":"待审核","approved":"已通过","rejected":"已下架"] }
        return materials ? [:] : ["on_shelf":"上架","off_shelf":"下架"]
    }

    var body: some View {
        List {
            Section {
                if (materials || points) && store {
                    Picker(L10n.text("业务"),selection:$extra) {
                        Text(materials ? "手串材料" : "积分商品").tag(false)
                        Text(materials ? "设计广场" : "兑换单").tag(true)
                    }.pickerStyle(.segmented)
                    .onChange(of:extra) { reset() }
                }
                if points {
                    let metrics = [("productCount","积分商品"),("orderCount","兑换单"),("pointsSpent","已兑积分"),("pendingCount","待发货")]
                    Grid(alignment:.leading,horizontalSpacing:18,verticalSpacing:10) {
                        ForEach([0,2],id:\.self) { start in
                            GridRow {
                                ForEach(start..<(start+2),id:\.self) { index in
                                    let metric = metrics[index]
                                    let amount = report.firstText(metric.0)
                                    VStack(alignment:.leading,spacing:4) {
                                        Text(L10n.lookup(metric.1)).font(.caption).foregroundStyle(.secondary)
                                        Text(amount.isEmpty ? "—" : amount).font(.title3).monospacedDigit()
                                    }.frame(maxWidth:.infinity,alignment:.leading)
                                }
                            }
                        }
                    }
                }
                filters
                HStack {
                    if !orders && !designs && writable {
                        if points {
                            Button(L10n.text("新增积分商品"),systemImage:"plus") { editor = .init(row:[:]) }.managementTab(selected:true)
                        } else {
                            NavigationLink(value:path+"/edit") { Label(materials ? "新建材料" : "新增商品",systemImage:"plus") }
                        }
                    }
                    Spacer()
                    Button(L10n.text("导出"),systemImage:"square.and.arrow.up") { exporting = true }.buttonStyle(.bordered).disabled(items.isEmpty)
                }
            }
            if !failure.isEmpty {
                Label(failure,systemImage:"exclamationmark.triangle").foregroundStyle(.red)
                Button(L10n.text("重试")) { query() }
            } else if !notice.isEmpty {
                Text(notice).foregroundStyle(Color("Jade"))
            }
            ForEach(items,id:\.identifier) { row in listing(row) }
            if items.isEmpty && !busy && failure.isEmpty { ContentUnavailableView(L10n.text("当前筛选下暂无记录"),systemImage:"tray") }
            if page > 1 || !items.isEmpty {
                HStack {
                    Button(L10n.text("上一页")) { query(page-1) }.disabled(page <= 1)
                    Spacer()
                    Text("第 \(page) 页").monospacedDigit()
                    Spacer()
                    Button(L10n.text("下一页")) { query(page+1) }.disabled(points ? items.count < 20 : page * size >= count)
                }.buttonStyle(.borderless)
                if !points {
                    Picker(L10n.text("每页条数"),selection:$size) {
                        ForEach([10,20,50,100],id:\.self) { Text(String($0)).tag($0) }
                    }.onChange(of:size) { query() }
                }
            }
        }
        .listStyle(.inset).scrollContentBackground(.hidden)
        .disabled(busy)
        .overlay { if busy { ProgressView() } }
        .task(id:navigation.revision) {
            if let initial=navigation.parameters(for:path)["status"],states[initial] != nil,status.isEmpty { status=initial }
            else { await load() }
        }
        .refreshable { await load() }
        .sheet(item:$operation) { change in
            OperationsEditor(session:session,action:change) { _ in notice = "已处理"; query(page) }
        }
        .sheet(item:$editor) { draft in
            if points {
                PointsEditor(session:session,original:draft.row) { message in
                    editor = nil
                    notice = message
                    query(page)
                }
            } else if let resource = OperationsCatalog.sections(path,templeID:session.templeID).first {
                NavigationStack {
                    RecordDetail(session:session,resource:resource,original:draft.row)
                        .toolbar { ToolbarItem(placement:.cancellationAction) { Button(L10n.text("关闭")) { editor = nil } } }
                }.managementSheet()
            }
        }
        .fileExporter(isPresented:$exporting,document:AdminExport(rows:items),contentType:.commaSeparatedText,
                      defaultFilename:materials ? "手串材料" : orders ? "积分兑换" : "商品") { result in
            if case .failure(let error) = result { failure = error.localizedDescription }
        }
    }

    @ViewBuilder private var filters: some View {
        HStack {
            TextField(L10n.text("关键词"),text:$search).textFieldStyle(.roundedBorder).onSubmit { query() }
            Button(L10n.text("查询")) { query() }.buttonStyle(.bordered)
            Button(L10n.text("重置"),action:reset).buttonStyle(.bordered)
        }
        if !states.isEmpty {
            Picker(L10n.text("状态"),selection:$status) {
                Text(L10n.text("全部状态")).tag("")
                ForEach(states.keys.sorted(),id:\.self) { Text(L10n.lookup(states[$0] ?? $0)).tag($0) }
            }.onChange(of:status) { query() }
        }
        if !points && !designs {
            Picker(L10n.text("分类"),selection:$category) {
                Text(L10n.text("全部分类")).tag("")
                if materials {
                    ForEach(MaterialCatalog.groups.keys.sorted(),id:\.self) { Text(MaterialCatalog.groups[$0] ?? $0).tag($0) }
                } else {
                    ForEach(categories,id:\.identifier) { Text($0.recordTitle).tag($0.identifier) }
                }
            }.onChange(of:category) { query() }
        }
    }

    private func listing(_ row: AdminRecord) -> some View {
        let id = row.identifier
        let endpoint = endpoint + "/" + id
        let status = row.firstText("status")
        let shown = status == "on_shelf"
        return VStack(alignment:.leading,spacing:8) {
            EntryRow(record:row)
            if points { Text(orders ? "\(row.firstText("productName")) · \(row.firstText("pointsTotal")) 积分" :
                              "\(row.firstText("pointsPrice")) 积分 · 库存 \(row.firstText("stock"))") }
            else if !designs { Text("库存 \(row.firstText("stock")) · \(row.firstText("categoryName","spec"))").font(.callout) }
            DisclosureGroup("详情") {
                RecordFields(data:row,excluding:["designData","renderAssets"])
            }
            if writable {
                HStack {
                    if orders {
                        if status == "pending" {
                            Button(L10n.text("发货")) { operation = Operation("积分订单发货","POST",endpoint+"/ship",[.init("carrier",.text,"物流公司"),.init("trackingNo")],destructive:true,message:row.firstText("orderNo")) }
                            Button(L10n.text("取消兑换"),role:.destructive) {
                                operation = Operation("取消兑换","POST",endpoint+"/cancel",destructive:true,message:"取消 \(row.firstText("orderNo"))，退回 \(row.firstText("pointsTotal")) 积分并恢复库存？")
                            }
                        }
                    } else {
                        if designs {
                            if status == "public" {
                                Button(L10n.text("下架设计"),role:.destructive) {
                                    operation = Operation("下架设计","PUT",endpoint+"/status",fixed:["status":"rejected","revision":row["revision"] ?? 0],destructive:true,message:"公开链接、复制和新定制将停止。已有副本和订单保留。")
                                }
                            }
                        } else if points {
                            Button(L10n.text("编辑")) { editor = .init(row:row) }
                        } else {
                            Button(L10n.text("编辑")) { navigation.trail.append(path + "/edit/" + id) }
                            if materials && !shown {
                                Button(L10n.text("预览发布")) { navigation.trail.append(path + "/edit/" + id) }
                            } else {
                                Button(shown ? "下架" : "上架") {
                                    operation = Operation(shown ? "下架" : "上架","PUT",endpoint+"/status",fixed:["status":shown ? "off_shelf":"on_shelf"],initial:row,destructive:true)
                                }
                            }
                            if !materials {
                                Button(L10n.text("删除"),role:.destructive) { operation = Operation("删除商品","DELETE",endpoint, initial:row,destructive:true) }
                            }
                        }
                        CommerceEnglish(session:session,kind:english,id:id)
                    }
                }.buttonStyle(.bordered).controlSize(.regular)
            } else if !points && !designs {
                Button(L10n.text("查看完整资料")) { editor = .init(row:row) }.buttonStyle(.bordered)
            }
        }.padding(.vertical,6)
    }

    private func reset() {
        search = ""
        status = designs ? "public" : ""
        category = ""
        query()
    }

    private func query(_ number:Int = 1) {
        page = number
        Task { await load() }
    }

    private func load() async {
        guard !busy else { return }
        busy = true
        failure = ""
        defer { busy = false }
        do {
            var params = ["page":String(page), "keyword":search, "status":status]
            if !points { params["size"] = String(size) }
            if !category.isEmpty { params[materials ? "category" : "categoryId"] = category }
            let response = try await session.request("GET",endpoint,query:params.filter { !$0.value.isEmpty })
            if points {
                items = response as? [AdminRecord] ?? []
                report = try await session.object("GET","/admin/points/report")
            } else {
                let list = response as? AdminRecord ?? [:]
                items = list["list"] as? [AdminRecord] ?? []
                count = list["total"] as? Int ?? items.count
                if !materials && categories.isEmpty {
                    categories = try await session.object("GET","/admin/products/categories",query:["page":"1","size":"100"])["list"] as? [AdminRecord] ?? []
                }
            }
        } catch {
            if !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}

private struct ProductForm: View {
    let session: AdminSession
    let id: String
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var savedID = ""
    @State private var draft = AdminRecord()
    @State private var categories = [AdminRecord]()
    @State private var skus = [AdminRecord]()
    @State private var images = [AdminRecord]()
    @State private var skuEditor: Operation?
    @State private var error = ""
    @State private var notice = ""
    @State private var busy = false

    var body: some View {
        Form {
            if !error.isEmpty {
                Text(error).foregroundStyle(.red)
                if draft.isEmpty { Button(L10n.text("重试")) { Task { await load() } } }
            }
            if !notice.isEmpty { Text(notice).foregroundStyle(Color("Jade")) }
            if !draft.isEmpty {
                Section(L10n.text("商品资料")) {
                    TextField(L10n.text("商品名称"),text:$draft.text("name"))
                    Picker(L10n.text("分类"),selection:$draft.whole("categoryId")) {
                        Text(L10n.text("请选择分类")).tag(0)
                        ForEach(categories,id:\.identifier) { item in Text(item.recordTitle).tag(item["id"] as? Int ?? 0) }
                    }
                    TextField(L10n.text("展示标签"),text:$draft.text("tags"),prompt:Text(L10n.text("多个标签用逗号分隔")))
                    Text(L10n.text("送礼和日常佩戴标签决定商品在哪个主题展示。")).font(.footnote).foregroundStyle(.secondary)
                    TextField(L10n.text("商品描述"),text:$draft.text("description"),axis:.vertical).lineLimit(4...15)
                    CommerceImageInput(session:session,label:"主图",value:$draft.text("mainImage"))
                    if !images.isEmpty {
                        ScrollView(.horizontal) {
                            HStack {
                                ForEach(images,id:\.identifier) { item in
                                    let src = item.firstText("imageUrl")
                                    if let url = CommerceImageInput.image(src,origin:session.origin) {
                                        Button {
                                            draft["mainImage"] = src
                                        } label: {
                                            AsyncImage(url:url) { image in image.resizable().scaledToFit() } placeholder:{ ProgressView() }
                                                .frame(width:86,height:86).clipShape(RoundedRectangle(cornerRadius:10))
                                        }.buttonStyle(.plain).accessibilityLabel(L10n.text("设为主图"))
                                    }
                                }
                            }
                        }
                    }
                }
                Section(L10n.text("价格与库存")) {
                    TextField(L10n.text("售价（元）"),value:$draft.decimal("price"),format:.number.precision(.fractionLength(0...2)))
                    TextField(L10n.text("市场价（元）"),value:$draft.decimal("marketPrice"),format:.number.precision(.fractionLength(0...2)))
                    TextField(L10n.text("库存（件）"),value:$draft.whole("stock"),format:.number.grouping(.never))
                    TextField(L10n.text("运费模板 ID"),value:$draft.whole("freightTemplateId"),format:.number.grouping(.never))
                }
                Section {
                    Toggle(L10n.text("体验商品"),isOn:$draft.flag("isExperience"))
                    if draft["isExperience"] as? Bool == true {
                        TextField(L10n.text("案例来源"),text:$draft.text("sourceName"))
                        TextField(L10n.text("原商品链接"),text:$draft.text("sourceUrl")).autocorrectionDisabled()
                        TextField(L10n.text("来源说明"),text:$draft.text("sourceNote"),axis:.vertical)
                    }
                }
                Section(L10n.text("预览")) {
                    EntryRow(record:draft)
                    HStack {
                        Button(L10n.text("保存商品")) { Task { await save() } }.managementTab(selected:true)
                        if !savedID.isEmpty { CommerceEnglish(session:session,kind:"shop-product",id:savedID) }
                    }
                }
                if !savedID.isEmpty {
                    Section(L10n.text("商品规格")) {
                        Button(L10n.text("增加规格"),systemImage:"plus") { editSKU([:]) }.buttonStyle(.bordered)
                        ForEach(skus,id:\.identifier) { row in
                            Button { editSKU(row) } label: {
                                VStack(alignment:.leading,spacing:5) {
                                    Text(row.firstText("specName") + " · " + row.firstText("specValue"))
                                    Text("¥\(row.firstText("price")) · 库存 \(row.firstText("stock")) · \(row.firstText("skuNo"))")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }.frame(minHeight:44)
                            }
                        }
                    }
                }
                Button(L10n.text("返回商品列表")) { navigation.show("/commerce/products") }
            }
        }
        .formStyle(.grouped).disabled(busy)
        .overlay { if busy { ProgressView() } }
        .task { savedID = id; await load() }
        .sheet(item:$skuEditor) { op in
            OperationsEditor(session:session,action:op) { _ in Task { await load(refreshSKUs:true) } }
        }
    }

    private func editSKU(_ row:AdminRecord) {
        let endpoint = "/admin/products/" + savedID + "/skus"
        skuEditor = Operation(row.isEmpty ? "增加规格" : "编辑规格", row.isEmpty ? "POST":"PUT",
                              row.isEmpty ? endpoint : endpoint + "/" + row.identifier,
                              [.init("specName",.text,"规格名"),.init("specValue",.text,"规格值"),
                               .init("price",.number,"价格（元）"),.init("stock",.integer,"库存"),.init("skuNo",.text,"规格编号")],initial:row)
    }

    private func load(refreshSKUs:Bool = false) async {
        busy = true
        error = ""
        defer { busy = false }
        do {
            if !refreshSKUs {
                let list = try await session.object("GET","/admin/products/categories",query:["page":"1","size":"100"])
                categories = list["list"] as? [AdminRecord] ?? []
            }
            if savedID.isEmpty {
                draft = ["name":"","categoryId":0,"description":"","mainImage":"","price":0,"marketPrice":0,"stock":0,"tags":"","freightTemplateId":0,
                         "isExperience":false,"sourceName":"","sourceUrl":"","sourceNote":""]
                return
            }
            let record = try await session.object("GET","/admin/products/" + savedID)
            guard record["name"] is String, record["tags"] == nil || record["tags"] is String else { throw AdminIssue("商品资料不完整") }
            skus = record["skus"] as? [AdminRecord] ?? []
            images = record["images"] as? [AdminRecord] ?? []
            if !refreshSKUs {
                let keys = ["name","categoryId","description","mainImage","price","marketPrice","stock","tags","freightTemplateId",
                            "isExperience","sourceName","sourceUrl","sourceNote"]
                draft = record.filter { keys.contains($0.key) }
            }
        } catch { self.error = error.localizedDescription }
    }

    private func save() async {
        guard !busy else { return }
        let validImage = CommerceImageInput.image(draft.firstText("mainImage"),origin:session.origin) != nil
        guard !draft.firstText("name").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty, validImage,
              $draft.whole("categoryId").wrappedValue > 0, $draft.decimal("price").wrappedValue >= 0,
              $draft.whole("stock").wrappedValue >= 0, $draft.decimal("marketPrice").wrappedValue >= 0 else {
            error = "请核对商品名称、分类、主图、价格与库存"; return
        }
        if $draft.flag("isExperience").wrappedValue {
            guard !draft.firstText("sourceName").isEmpty, let url = URL(string:draft.firstText("sourceUrl")),url.scheme == "https", url.host != nil else {
                error = "请填写案例来源和 HTTPS 原商品链接"; return
            }
        }
        busy = true
        error = ""
        notice = ""
        defer { busy = false }
        do {
            let endpoint = savedID.isEmpty ? "/admin/products" : "/admin/products/" + savedID
            let result = try await session.object(savedID.isEmpty ? "POST":"PUT",endpoint,body:draft)
            if savedID.isEmpty { savedID = result.identifier }
            guard !savedID.isEmpty else { throw AdminIssue("未收到商品编号，请返回列表核对。") }
            notice = await session.queueEnglish("shop-product",savedID) ? "商品已保存" : "商品已保存，英文任务未提交，请在管理英文中重试。"
            await load(refreshSKUs:true)
        } catch { self.error = error.localizedDescription }
    }
}

private struct PointsEditor: View {
    let session: AdminSession
    let original: AdminRecord
    let done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = AdminRecord()
    @State private var error = ""
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                TextField(L10n.text("商品名称"),text:$draft.text("name"))
                TextField(L10n.text("分类"),text:$draft.text("category"))
                CommerceImageInput(session:session,label:"商品图片",value:$draft.text("image"))
                TextField(L10n.text("商品详情"),text:$draft.text("description"),axis:.vertical).lineLimit(3...12)
                TextField(L10n.text("兑换积分"),value:$draft.whole("pointsPrice"),format:.number.grouping(.never))
                TextField(L10n.text("独立库存"),value:$draft.whole("stock"),format:.number.grouping(.never))
                Picker(L10n.text("上架状态"),selection:$draft.text("status")) {
                    Text(L10n.text("草稿")).tag("draft")
                    Text(L10n.text("上架")).tag("on_sale")
                    Text(L10n.text("下架")).tag("off_sale")
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            .formStyle(.grouped).disabled(saving)
            .navigationTitle(original.isEmpty ? "新增积分商品" : "编辑积分商品")
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { dismiss() }.disabled(saving) }
                ToolbarItem(placement:.confirmationAction) { Button(L10n.text("保存")) { Task { await save() } }.disabled(saving) }
            }
            .onAppear {
                draft = original.isEmpty ? ["id":0,"name":"","category":"","description":"","image":"","pointsPrice":1,"stock":0,"status":"draft","version":0] : original
            }
        }.managementSheet().interactiveDismissDisabled(saving)
    }

    private func save() async {
        guard !saving, !draft.firstText("name").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
              (1...100_000_000).contains($draft.whole("pointsPrice").wrappedValue),
              (0...100_000_000).contains($draft.whole("stock").wrappedValue) else {
            error = "请填写商品名称、正整数积分价格和非负整数库存"; return
        }
        saving = true
        defer { saving = false }
        do {
            let endpoint = "/admin/points/products" + (original.isEmpty ? "" : "/" + original.identifier)
            let result = try await session.object(original.isEmpty ? "POST":"PUT",endpoint,body:draft)
            done(await session.queueEnglish("points-product",result.identifier) ? "商品已保存" : "商品已保存，管理英文中可重试翻译。")
        } catch { self.error = error.localizedDescription }
    }
}
