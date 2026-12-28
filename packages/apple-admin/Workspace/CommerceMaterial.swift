import SwiftUI
import SceneKit

enum MaterialCatalog {
    static let groups = ["main_bead":"主珠","spacer":"隔珠","buddha_head":"佛头","pendant":"吊坠","tassel":"流苏","three_way":"三通","cord":"线绳"]
    static let types = ["crystal":"水晶","jade":"玉石","gemstone":"天然宝石","wood":"木质","seed":"菩提籽","organic":"有机宝石",
                        "metal":"金属","ceramic":"陶瓷","glass":"琉璃","textile":"织物","cord":"绳线"]
    static let templates = ["round":"圆珠","faceted":"切面珠","barrel":"桶珠","disc":"隔片","three_way":"三通","buddha_head":"佛头",
                            "pendant_generic":"通用吊坠","pendant_lotus":"莲花吊坠","pendant_gourd":"葫芦吊坠",
                            "pendant_peace":"平安扣","pendant_woodfish":"木鱼吊坠","tassel":"流苏","tassel_knot":"中国结流苏"]
    static let finish = ["polished":"抛光","matte":"哑光","faceted":"切面","natural":"自然面","carved":"雕刻",
                         "brushed":"拉丝","woven":"编织","glazed":"釉面"]
    static let textures = ["plain":"纯色","crystal":"晶体","jade_cloud":"玉石云纹","wood_grain":"木纹","bodhi":"菩提纹",
                           "seed":"籽纹","agate":"玛瑙纹","amber":"琥珀纹","lapis":"青金纹","obsidian":"曜石纹",
                           "tiger_eye":"虎眼纹","turquoise":"松石纹","dzi":"天珠纹","cinnabar":"朱砂纹","porcelain":"青花瓷",
                           "cloisonne":"景泰蓝","metal":"金属","glass":"琉璃","silk":"丝线","cord":"编绳"]
    static let metadata: AdminRecord = {
        guard let file = url("geometry-catalog"), let data = try? Data(contentsOf:file),
              let value = try? JSONSerialization.jsonObject(with:data) as? AdminRecord else { return [:] }
        return value
    }()
    static func url(_ name:String) -> URL? {
        Bundle.main.url(forResource:name,withExtension:"json") ??
            Bundle.main.url(forResource:name,withExtension:"json",subdirectory:"DiyMaterials")
    }
    static func hanging(_ key:String) -> Bool { key.hasPrefix("pendant") || key.hasPrefix("tassel") }
    static func geometry(_ key:String, diameter:Double) -> AdminRecord {
        var span = [key == "disc" ? 0.45 : key == "barrel" ? 1.15 : 1,1,1]
        var mount = [0.0,0,0]
        if let models = metadata["models"] as? [String:AdminRecord],let profile = models[key] {
            let anchor = (profile["anchors"] as? AdminRecord)?["mount"] as? [Double] ?? [0,0,0]
            for (i,axis) in ["X","Y","Z"].enumerated() {
                let low = profile["min"+axis] as? Double ?? -0.5
                span[i] = (profile["max"+axis] as? Double ?? 0.5) - low
                mount[i] = max(-0.5,min(0.5,(anchor[i] - low) / span[i] - 0.5))
            }
        }
        return ["dimensionsMm":span.map { min(120,max(0.5,($0 * diameter * 100).rounded()/100)) },
                "rotation":[0.0,0,0],"mount":mount,"rigidFraction":key == "tassel_knot" ? 0.55 : 0.3,"templateId":key]
    }
    static func initial(_ item:AdminRecord) -> AdminRecord {
        let kind = item.firstText("category")
        let shape = item.firstText("shape")
        var key = ["pendant","tassel","three_way","buddha_head"].first { $0 == kind || $0 == shape } ?? shape
        if key == "pendant" || key == "tassel" {
            let name = item.firstText("name")
            let variants = metadata["nameVariants"] as? [AdminRecord] ?? []
            let match = variants.first { row in
                row.firstText("kind").hasPrefix(key) && (row["matches"] as? [String] ?? []).contains(where:name.contains)
            }
            key = match?.firstText("kind") ?? (key == "pendant" ? "pendant_generic" : "tassel")
        }
        if templates[key] == nil { key = "round" }
        var studio = geometry(key,diameter:item["diameterMm"] as? Double ?? 10)
        let hangs = hanging(key)
        studio.merge(["version":1, "part":hangs ? "hanging":"bead","motion":hangs ? (key.hasPrefix("tassel") ? "flexible":"rigid") : "fixed",
                      "connectorMm":hangs ? 2:0,"source":"template","photos":[String](),"previewConfirmed":false]) { _,new in new }
        return studio
    }
    static func validate(_ studio:AdminRecord,allowDraft:Bool) throws {
        let hangs = studio.firstText("part") == "hanging"
        let motion = studio.firstText("motion")
        guard hangs ? ["rigid","flexible"].contains(motion) : motion == "fixed" else { throw AdminIssue("请选择与品类对应的运动方式") }
        for (name,bounds) in [("dimensionsMm",0.5...120.0),("rotation",-180.0...180.0),("mount",-0.5...0.5)] {
            guard let values = studio[name] as? [Double], values.count == 3, values.allSatisfy(bounds.contains) else {
                throw AdminIssue("请核对模型尺寸、朝向及挂点范围")
            }
        }
        if hangs {
            guard let mount = studio["mount"] as? [Double],mount[2] < 0.5,
                  let cord = (studio["connectorMm"] as? NSNumber)?.doubleValue,(1...30).contains(cord) else { throw AdminIssue("挂点不能位于自由端末端，连接绳需为 1–30 mm") }
            if motion == "flexible" && !(0.1...0.9).contains(studio["rigidFraction"] as? Double ?? 0) { throw AdminIssue("固定部分比例需在 10%–90% 之间") }
        }
        if studio.firstText("source") == "generated" {
            if let model = studio["model"] as? AdminRecord {
                guard ["jobId","glbUrl","usdzUrl"].allSatisfy({ !model.firstText($0).isEmpty }) else { throw AdminIssue("模型文件尚未就绪") }
            } else if !allowDraft { throw AdminIssue("请等待模型生成完成") }
        } else if templates[studio.firstText("templateId")] == nil { throw AdminIssue("请选择可用的形状模板") }
    }
}

struct CommerceMaterial: View {
    let session: AdminSession
    let id: String
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var savedID = ""
    @State private var form = AdminRecord()
    @State private var assets = AdminRecord()
    @State private var studio = AdminRecord()
    @State private var config = AdminRecord()
    @State private var active = false
    @State private var error = ""
    @State private var receipt = ""
    @State private var confirmed: Data?
    @State private var ready: Data?
    @State private var taskID = ""
    @State private var progress = 0.0
    @State private var modelingIssue = ""
    @State private var requestID = ""
    @State private var requestPhotos = [String]()
    @State private var configure = false
    @State private var publish = false
    private let api = "/admin/diy/modeling/"
    private let path = "/admin/diy/materials"
    private var jobKey: String { "modeling-\(session.origin.host ?? "")-\(session.userID)-\(id)" }
    private var hanging: Bool { studio.firstText("part") == "hanging" }
    private var generated: Bool { studio.firstText("source") == "generated" }
    private var photos: [String] { studio["photos"] as? [String] ?? [] }
    private var fingerprint: Data? {
        var snapshot = studio
        snapshot.removeValue(forKey:"previewConfirmed")
        let surface = form.filter { ["colorHex","finish","textureKey","materialType","translucency"].contains($0.key) }
        return try? JSONSerialization.data(withJSONObject:[snapshot,assets,surface],options:[.sortedKeys])
    }
    private var previewed: Bool { ready != nil && ready == fingerprint && confirmed == fingerprint }

    var body: some View {
        Form {
            if !error.isEmpty {
                Text(error).foregroundStyle(.red)
                if form.isEmpty { Button(L10n.text("重试")) { Task { await load() } } }
            }
            if !receipt.isEmpty { Text(receipt).foregroundStyle(Color("Jade")) }
            if !form.isEmpty {
                basics
                modelSource
                surface
                preview
                Section {
                    Text(L10n.text("草稿不会出现在用户材料库中。")).font(.footnote)
                    HStack {
                        Button(L10n.text("保存草稿")) { Task { await save(release:false) } }.buttonStyle(.bordered)
                        Button(L10n.text("保存并发布")) { publish = true }.managementTab(selected:true).disabled(!previewed)
                    }.disabled(!taskID.isEmpty)
                    if !savedID.isEmpty { CommerceEnglish(session:session,kind:"diy-material",id:savedID) }
                    Button(L10n.text("返回材料列表")) { navigation.show("/commerce/materials") }
                }
            }
        }
        .formStyle(.grouped).disabled(active)
        .overlay { if active { ProgressView() } }
        .task { if form.isEmpty { await load() } }
        .task(id:taskID) { if !taskID.isEmpty { await poll(taskID) } }
        .onChange(of:fingerprint) { _, next in if next != confirmed { confirmed = nil } }
        .confirmationDialog(L10n.text("确认所选外观、尺寸和连接方式并上架？"),isPresented:$publish,titleVisibility:.visible) {
            Button(L10n.text("保存并发布")) { Task { await save(release:true) } }
        }
        .sheet(isPresented:$configure) {
            ModelService(session:session,config:config) { result in config = result; configure = false }
        }
    }

    @ViewBuilder private var basics: some View {
        Section(L10n.text("材料建档")) {
            Picker(L10n.text("连接方式"), selection:Binding(get:{hanging},set:{ value in
                studio["part"] = value ? "hanging" : "bead"
                studio["motion"] = value ? "rigid" : "fixed"
                studio["connectorMm"] = value ? 2.0 : 0.0
                if !generated { template(value ? "pendant_generic" : "round") }
            })) {
                Text(L10n.text("穿绳串接")).tag(false)
                Text(L10n.text("挂件连接")).tag(true)
            }
            if hanging {
                Picker(L10n.text("运动方式"),selection:Binding(get:{studio.firstText("motion")},set:{ value in
                    studio["motion"] = value
                    if !generated { template(value == "flexible" ? "tassel" : "pendant_generic") }
                })) {
                    Text(L10n.text("刚性")).tag("rigid")
                    Text(L10n.text("柔性")).tag("flexible")
                }
            }
            TextField(L10n.text("材料名称"),text:$form.text("name"))
            select("分类",field:"category",choices:MaterialCatalog.groups)
            select("材质大类",field:"materialType",choices:MaterialCatalog.types)
            TextField(L10n.text("规格"),text:$form.text("spec"))
            select("五行属性",field:"fiveElements",choices:["":"未设置","metal":"金","wood":"木","water":"水","fire":"火","earth":"土"])
            TextField(L10n.text("单价（元）"),value:$form.decimal("unitPrice"),format:.number.precision(.fractionLength(0...2)))
            TextField(L10n.text("单位"),text:$form.text("unit"))
            TextField(L10n.text("库存"),value:$form.whole("stock"),format:.number.grouping(.never))
            TextField(L10n.text("标称直径（mm）"),value:$form.decimal("diameterMm"),format:.number)
        }
        Section(L10n.text("实拍与尺寸")) {
            ForEach(photos.indices,id:\.self) { i in
                HStack {
                    CommerceImageInput(session:session,label:"实拍图",value:Binding(get:{ photos.indices.contains(i) ? photos[i] : "" },set:{ source in
                        var updated = photos
                        if updated.indices.contains(i) { updated[i] = source; studio["photos"] = updated }
                    }))
                    Button(L10n.text("移除"),role:.destructive) {
                        var updated = photos
                        updated.remove(at:i)
                        studio["photos"] = updated
                    }.buttonStyle(.bordered)
                }.disabled(!taskID.isEmpty)
            }
            Button(L10n.text("添加实拍图"),systemImage:"plus") { studio["photos"] = photos + [""] }
                .disabled(!taskID.isEmpty || photos.count >= 4)
            Text(L10n.text("同一材料的正面、背面和侧面，最多四张，每张不超过 10 MB。")).font(.footnote)
            triple("dimensionsMm",titles:["宽度 X（mm）","厚度 Y（mm）","长度 Z（mm）"])
            CommerceImageInput(session:session,label:"材料展示图",value:$form.text("image"))
        }
    }

    private var modelSource: some View {
        Section(L10n.text("生成或复用")) {
            Picker(L10n.text("模型来源"),selection:Binding(get:{generated},set:{ next in
                studio["source"] = next ? "generated" : "template"
                if next { studio["templateId"] = "custom"; studio["mount"] = [0.0,0,-0.5] }
                else { template(hanging ? (studio.firstText("motion") == "flexible" ? "tassel":"pendant_generic") : "round") }
            })) {
                Text(L10n.text("复用形状模板")).tag(false)
                Text(L10n.text("实拍生成 3D")).tag(true)
            }.disabled(!taskID.isEmpty)
            if generated {
                if config["configured"] as? Bool != true { Text(L10n.text("图生 3D 服务尚未配置，可先复用形状模板。")).font(.footnote) }
                if config["canConfigure"] as? Bool == true { Button(L10n.text("配置生成服务")) { configure = true } }
                if !modelingIssue.isEmpty {
                    Text(modelingIssue).foregroundStyle(.red)
                    Button(L10n.text("重试读取")) { Task { await loadModelService() } }
                }
                if !taskID.isEmpty {
                    ProgressView("正在生成模型",value:progress,total:100)
                } else {
                    Button(L10n.text("生成 3D 模型")) { Task { await generate() } }
                        .disabled(config["configured"] as? Bool != true || photos.allSatisfy(\.isEmpty))
                }
            } else {
                Picker(L10n.text("形状模板"),selection:Binding(get:{studio.firstText("templateId")},set:template)) {
                    ForEach(MaterialCatalog.templates.keys.sorted().filter { MaterialCatalog.hanging($0) == hanging },id:\.self) {
                        Text(MaterialCatalog.templates[$0] ?? $0).tag($0)
                    }
                }
                Text(L10n.text("切换模板会按标称直径重新填入尺寸与挂点。")).font(.footnote)
            }
        }
    }

    private var surface: some View {
        Section(L10n.text("外观与材质")) {
            TextField(L10n.text("渲染主色"),text:$form.text("colorHex")).autocorrectionDisabled()
            select("表面工艺",field:"finish",choices:MaterialCatalog.finish)
            select("纹理",field:"textureKey",choices:MaterialCatalog.textures)
            LabeledContent(L10n.text("通透度")) { Slider(value:$form.decimal("translucency"),in:0...1,step:0.05) }
            DisclosureGroup("实拍图与材质贴图") {
                CommerceImageInput(session:session,label:"单珠实拍",value:$assets.text("beadImageUrl"))
                TextField(L10n.text("颜色贴图"),text:$assets.text("albedoMapUrl"))
                TextField(L10n.text("法线贴图"),text:$assets.text("normalMapUrl"))
                TextField(L10n.text("粗糙度图"),text:$assets.text("roughnessMapUrl"))
                Picker(L10n.text("素材来源"),selection:$assets.text("source")) {
                    Text(L10n.text("实拍素材")).tag("photograph")
                    Text(L10n.text("授权素材")).tag("licensed")
                    Text(L10n.text("程序材质预览")).tag("procedural")
                }
                TextField(L10n.text("授权与说明"),text:$assets.text("attribution"),axis:.vertical)
            }
        }
    }

    private var preview: some View {
        Section(L10n.text("预览与挂点")) {
            if let fingerprint {
                MaterialPreview(session:session,form:form,studio:studio,assets:assets,key:fingerprint,
                                ready:$ready,mount:Binding(get:{studio["mount"] as? [Double] ?? [0,0,0]},set:{studio["mount"] = $0}))
            }
            triple("rotation",titles:["X 轴朝向（度）","Y 轴朝向（度）","Z 轴朝向（度）"])
            if hanging {
                Text(L10n.text("点选模型表面设置挂点，或手动调整各轴归一化位置。")).font(.footnote)
                triple("mount",titles:["挂点 X","挂点 Y","挂点 Z"])
                TextField(L10n.text("连接绳长度（mm）"),value:$studio.decimal("connectorMm"),format:.number)
                if studio.firstText("motion") == "flexible" {
                    LabeledContent(L10n.text("固定部分比例")) { Slider(value:$studio.decimal("rigidFraction"),in:0.1...0.9,step:0.05) }
                }
            } else {
                Text(L10n.text("穿绳孔需沿红 X 轴居中，主绳保持同一平面。")).font(.footnote)
            }
            Toggle(hanging ? "已检查外观、尺寸、朝向与挂点" : "已检查外观、尺寸与穿绳方向",isOn:Binding(get:{previewed},set:{ value in confirmed = value ? fingerprint:nil }))
                .disabled(ready == nil || ready != fingerprint)
        }
    }

    private func select(_ title:String,field:String,choices:[String:String]) -> some View {
        Picker(title,selection:$form.text(field)) {
            ForEach(choices.keys.sorted(),id:\.self) { Text(choices[$0] ?? $0).tag($0) }
        }
    }

    private func triple(_ key:String,titles:[String]) -> some View {
        ForEach(titles.indices,id:\.self) { i in
            let binding = Binding<Double>(get:{ (studio[key] as? [Double])?[i] ?? 0 },set:{ number in
                var vector = studio[key] as? [Double] ?? [0,0,0]
                vector[i] = number
                studio[key] = vector
            })
            LabeledContent(titles[i]) {
                TextField(titles[i],value:binding,format:.number.precision(.fractionLength(0...4)))
                    .labelsHidden().multilineTextAlignment(.trailing).monospacedDigit()
            }
        }
    }

    private func template(_ key:String) {
        studio.merge(MaterialCatalog.geometry(key,diameter:$form.decimal("diameterMm").wrappedValue)) { _,new in new }
        form["shape"] = key.hasPrefix("pendant") ? "pendant" : key.hasPrefix("tassel") ? "tassel" : key
    }

    private func load() async {
        active = true
        error = ""
        defer { active = false }
        do {
            savedID = id
            var fields: AdminRecord = ["name":"","spec":"","unitPrice":0,"unit":"颗","category":"main_bead","fiveElements":"",
                                       "materialType":"gemstone","shape":"round","diameterMm":10,"colorHex":"#8A6E4A","textureKey":"plain",
                                       "finish":"polished","translucency":0,"image":"","stock":0]
            var textures: AdminRecord = ["beadImageUrl":"","albedoMapUrl":"","normalMapUrl":"","roughnessMapUrl":"","source":"procedural","attribution":""]
            if !id.isEmpty {
                let record = try await session.object("GET",path+"/"+id)
                guard record["name"] is String else { throw AdminIssue("材料读取失败，请重试后再编辑") }
                for key in Array(fields.keys) where record[key] != nil { fields[key] = record[key] }
                let raw = record.firstText("renderAssets")
                if !raw.isEmpty {
                    guard let stored = try JSONSerialization.jsonObject(with:Data(raw.utf8)) as? AdminRecord else { throw AdminIssue("材质素材配置无效") }
                    textures.merge(stored) { _,new in new }
                }
            }
            var setup = MaterialCatalog.initial(fields)
            if let saved = textures.removeValue(forKey:"studio") as? AdminRecord, saved["version"] as? Int == 1 {
                setup.merge(saved) { _,new in new }
            }
            guard ["dimensionsMm","mount","rotation"].allSatisfy({ (setup[$0] as? [Double])?.count == 3 }) else {
                throw AdminIssue("模型尺寸数据不完整")
            }
            form = fields
            assets = textures
            studio = setup
            if setup["previewConfirmed"] as? Bool == true { confirmed = fingerprint }
            await loadModelService()
        } catch { self.error = error.localizedDescription }
    }

    private func loadModelService() async {
        modelingIssue = ""
        do { config = try await session.object("GET",api+"config") }
        catch { modelingIssue = error.localizedDescription }
        if let job = UserDefaults.standard.string(forKey:jobKey), !job.isEmpty {
            taskID = job
            studio["source"] = "generated"
            studio["templateId"] = "custom"
        }
    }

    private func generate() async {
        let files = photos.filter { !$0.isEmpty }
        guard !active, !files.isEmpty, files.count <= 4 else { return }
        if files != requestPhotos || requestID.isEmpty { requestID = UUID().uuidString; requestPhotos = files }
        active = true
        modelingIssue = ""
        defer { active = false }
        do {
            let job = try await session.object("POST",api+"tasks",body:["requestId":requestID,"photoUrls":files])
            guard !job.identifier.isEmpty else { throw AdminIssue("未收到建模任务编号") }
            UserDefaults.standard.set(job.identifier,forKey:jobKey)
            taskID = job.identifier
            studio.removeValue(forKey:"model")
            progress = 0
        } catch { modelingIssue = error.localizedDescription }
    }

    private func poll(_ job:String) async {
        do {
            while !Task.isCancelled {
                let result = try await session.object("GET",api+"tasks/"+job)
                guard taskID == job else { return }
                if let files = result["photoUrls"] as? [String] { studio["photos"] = files }
                progress = min(100,max(0,(result["progress"] as? NSNumber)?.doubleValue ?? 0))
                switch result.firstText("status") {
                case "succeeded":
                    guard var model = result["model"] as? AdminRecord, !model.firstText("glbUrl").isEmpty,
                          !model.firstText("usdzUrl").isEmpty else { throw AdminIssue("模型文件尚未就绪，请重新查询") }
                    model["jobId"] = job
                    studio["model"] = model
                    studio["rotation"] = [0.0,0,0]
                    studio["mount"] = [0.0,0,-0.5]
                    taskID = ""
                    requestID = ""
                    return
                case "failed":
                    UserDefaults.standard.removeObject(forKey:jobKey)
                    requestID = ""
                    throw AdminIssue(result.firstText("errorMessage").isEmpty ? "生成失败，请检查实拍图后重试" : result.firstText("errorMessage"))
                default:
                    try await Task.sleep(for:.milliseconds(2500))
                }
            }
        } catch {
            if !Task.isCancelled { modelingIssue = error.localizedDescription; taskID = "" }
        }
    }

    private func save(release:Bool) async {
        guard !active, taskID.isEmpty else { return }
        active = true
        error = ""
        receipt = ""
        defer { active = false }
        do {
            guard !form.firstText("name").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                  !form.firstText("unit").isEmpty, $form.whole("stock").wrappedValue >= 0,
                  $form.decimal("unitPrice").wrappedValue >= 0, form.firstText("colorHex").range(of:"^#[0-9a-fA-F]{6}$",options:.regularExpression) != nil
            else { throw AdminIssue("请核对材料名称、单位、单价、库存及颜色") }
            try MaterialCatalog.validate(studio,allowDraft:!release)
            if release && !previewed { throw AdminIssue("请先检查并确认 3D 模型与挂点") }
            var snapshot = studio
            snapshot["previewConfirmed"] = previewed
            snapshot["photos"] = photos.filter { !$0.isEmpty }
            var textures = assets
            textures["studio"] = snapshot
            var payload = form
            payload["renderAssets"] = String(decoding:try JSONSerialization.data(withJSONObject:textures),as:UTF8.self)
            let endpoint = savedID.isEmpty ? path : path + "/" + savedID
            let row = try await session.object(savedID.isEmpty ? "POST":"PUT",endpoint,body:payload)
            if savedID.isEmpty { savedID = row.identifier }
            guard !savedID.isEmpty else { throw AdminIssue("请返回列表核对保存结果") }
            UserDefaults.standard.removeObject(forKey:jobKey)
            receipt = "草稿已保存"
            if release {
                _ = try await session.request("PUT",path+"/"+savedID+"/status",body:["status":"on_shelf"])
                receipt = "材料已发布"
            }
            if !(await session.queueEnglish("diy-material",savedID)) { receipt += "，英文任务可在管理英文中重试。" }
        } catch { self.error = error.localizedDescription }
    }
}

private struct ModelService: View {
    let session: AdminSession
    let config: AdminRecord
    let completed: (AdminRecord) -> Void
    @State private var secret = ""
    @State private var model = ""
    @State private var busy = false
    @State private var error = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Text(L10n.text("Meshy 图生 3D 服务")).font(.headline)
                SecureField("API Key",text:$secret)
                TextField(L10n.text("模型"),text:$model)
                Text(L10n.text("已有密钥可留空。密钥仅提交到服务端，不保存至本机。")).font(.footnote)
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }.formStyle(.grouped).disabled(busy).navigationTitle(L10n.text("图生 3D 服务"))
                .onAppear { model = config.firstText("model").isEmpty ? "meshy-7.1" : config.firstText("model") }
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { dismiss() }.disabled(busy) }
                    ToolbarItem(placement:.confirmationAction) {
                        Button(L10n.text("保存")) {
                            busy = true
                            Task {
                                defer { busy = false; secret = "" }
                                var payload = ["model":model]
                                if !secret.isEmpty { payload["apiKey"] = secret }
                                do { completed(try await session.object("PUT","/admin/diy/modeling/config",body:payload)) }
                                catch { self.error = error.localizedDescription }
                            }
                        }.disabled(busy || config["hasApiKey"] as? Bool != true && secret.isEmpty)
                    }
                }
        }.managementSheet()
    }
}

#if os(iOS)
private typealias StudioPlatformView = UIViewRepresentable
private typealias StudioColor = UIColor
private typealias StudioImage = UIImage
private typealias StudioTap = UITapGestureRecognizer
#else
private typealias StudioPlatformView = NSViewRepresentable
private typealias StudioColor = NSColor
private typealias StudioImage = NSImage
private typealias StudioTap = NSClickGestureRecognizer
#endif

private struct MaterialPreview: View {
    let session: AdminSession
    let form: AdminRecord
    let studio: AdminRecord
    let assets: AdminRecord
    let key: Data
    @Binding var ready: Data?
    @Binding var mount: [Double]
    @State private var scene: SCNScene?
    @State private var issue = ""
    @State private var picking = false
    @State private var reload = 0
    private var size: [Double] { studio["dimensionsMm"] as? [Double] ?? [10,10,10] }

    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            if let scene {
                MaterialCanvas(scene:scene,picking:$picking,size:size,mount:$mount)
                    .frame(minHeight:260).clipShape(RoundedRectangle(cornerRadius:15))
                    .accessibilityLabel(L10n.text("材料 3D 预览"))
                HStack {
                    Button(L10n.text("恢复视角")) { reload += 1 }
                    if studio.firstText("part") == "hanging" {
                        Button(picking ? "取消选点" : "点选挂点") { picking.toggle() }
                    }
                }.buttonStyle(.bordered)
            } else if !issue.isEmpty {
                Text(issue).foregroundStyle(.secondary)
                Button(L10n.text("重新载入")) { reload += 1 }
            } else { ProgressView().frame(minHeight:180) }
        }
        .task(id:key) { await load() }
        .task(id:reload) { if reload > 0 { await load() } }
    }

    private func node() async throws -> SCNNode {
        if studio.firstText("source") == "generated" {
            guard let config = studio["model"] as? AdminRecord,
                  let url = CommerceImageInput.image(config.firstText("usdzUrl"),origin:session.origin) else {
                throw AdminIssue("请先生成模型，再检查预览")
            }
            let (download,response) = try await URLSession.shared.download(from:url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw AdminIssue("模型文件加载失败") }
            let file = download.appendingPathExtension("usdz")
            try FileManager.default.moveItem(at:download,to:file)
            defer { try? FileManager.default.removeItem(at:file) }
            return try SCNScene(url:file).rootNode.clone()
        }
        return SCNNode(geometry:try Self.geometry(studio.firstText("templateId")))
    }

    private func load() async {
        scene = nil
        ready = nil
        issue = ""
        do {
            try MaterialCatalog.validate(studio,allowDraft:false)
            let mesh = try await node()
            let group = SCNNode()
            let rotation = (studio["rotation"] as? [Double] ?? [0,0,0]).map { Float($0 * .pi / 180) }
            group.simdEulerAngles = [rotation[0],rotation[1],rotation[2]]
            group.addChildNode(mesh)
            let root = SCNNode()
            root.addChildNode(group)
            let box = root.boundingBox
            let low = SIMD3<Float>(box.min), high = SIMD3<Float>(box.max)
            let dimensions = SIMD3<Float>(size.map(Float.init))
            let span = high - low
            guard min(span.x,span.y,span.z) > 0.0000001 else { throw AdminIssue("模型尺寸无效，请检查文件") }
            root.simdScale = dimensions / span
            root.simdPosition = -(low + high) / 2 * root.simdScale
            let finish = form.firstText("finish")
            let tint = UInt32(form.firstText("colorHex").dropFirst(),radix:16) ?? 0x8A6E4A
            let color = StudioColor(red: CGFloat((tint >> 16) & 255)/255,green:CGFloat((tint >> 8) & 255)/255,
                                    blue:CGFloat(tint & 255)/255,alpha:1)
            let maps = try await textures()
            let generated = studio.firstText("source") == "generated"
            let metal = form.firstText("materialType") == "metal"
            let transparency = (form["translucency"] as? NSNumber)?.doubleValue ?? 0
            root.enumerateChildNodes { node,_ in
                guard let geometry = node.geometry else { return }
                if geometry.materials.isEmpty { geometry.materials = [SCNMaterial()] }
                for material in geometry.materials {
                    if !generated {
                        material.lightingModel = .physicallyBased
                        material.diffuse.contents = color
                        material.isDoubleSided = true
                        material.metalness.contents = metal ? 0.8 : 0.08
                        material.roughness.contents = ["matte","natural","woven"].contains(finish) ? 0.76 : 0.27
                        material.transparency = CGFloat(1 - min(1,max(0,transparency)) * 0.42)
                    }
                    if let map = maps["albedoMapUrl"] { material.diffuse.contents = map }
                    if let map = maps["normalMapUrl"] { material.normal.contents = map }
                    if let map = maps["roughnessMapUrl"] { material.roughness.contents = map }
                }
            }
            try Task.checkCancellation()
            let rendered = SCNScene()
            root.name = "material"
            rendered.rootNode.addChildNode(root)
            let extent = dimensions.max()
            let camera = SCNNode()
            camera.camera = SCNCamera()
            camera.camera?.fieldOfView = 42
            camera.camera?.zNear = Double(extent) / 1000
            camera.camera?.zFar = Double(extent) * 100
            camera.simdPosition = SIMD3<Float>(1.4,1.15,1.8) * extent
            camera.look(at:SCNVector3Zero)
            camera.name = "studio-camera"
            rendered.rootNode.addChildNode(camera)
            if studio.firstText("part") == "hanging" {
                let marker = SCNNode(geometry:SCNSphere(radius:CGFloat(extent)*0.027))
                marker.geometry?.firstMaterial?.diffuse.contents = StudioColor.systemOrange
                marker.geometry?.firstMaterial?.emission.contents = StudioColor.systemOrange
                marker.simdPosition = SIMD3<Float>(mount.map(Float.init)) * dimensions
                rendered.rootNode.addChildNode(marker)
            } else {
                let cord = SCNNode(geometry:SCNCylinder(radius:CGFloat(extent)*0.012,height:CGFloat(extent)*1.42))
                cord.simdEulerAngles.z = .pi / 2
                cord.geometry?.firstMaterial?.diffuse.contents = StudioColor.systemRed
                rendered.rootNode.addChildNode(cord)
            }
            scene = rendered
            ready = key
        } catch {
            if !Task.isCancelled { issue = error.localizedDescription }
        }
    }

    private func textures() async throws -> [String:StudioImage] {
        var maps = [String:StudioImage]()
        for name in ["albedoMapUrl","normalMapUrl","roughnessMapUrl"] {
            let path = assets.firstText(name)
            if path.isEmpty { continue }
            guard let url = CommerceImageInput.image(path,origin:session.origin) else { throw AdminIssue("请核对材质贴图地址") }
            let (data,_) = try await URLSession.shared.data(from:url)
            guard let map = StudioImage(data:data) else { throw AdminIssue("材质贴图加载失败，请检查地址") }
            maps[name] = map
        }
        return maps
    }

    static func geometry(_ key:String) throws -> SCNGeometry {
        if ["round","faceted","disc","barrel"].contains(key) { return bead(key) }
        struct Mesh: Decodable { let positions,normals,uv:[Float]; let indices:[UInt32] }
        guard let url = MaterialCatalog.url("geometry-"+key) else { throw AdminIssue("未找到形状模板") }
        let model = try JSONDecoder().decode(Mesh.self,from:Data(contentsOf:url))
        func vectors(_ data:[Float]) -> [SCNVector3] {
            stride(from:0,to:data.count,by:3).map { i in SCNVector3(data[i],data[i+1],data[i+2]) }
        }
        let uv = stride(from:0,to:model.uv.count,by:2).map { i in CGPoint(x:CGFloat(model.uv[i]),y:1-CGFloat(model.uv[i+1])) }
        return SCNGeometry(sources:[.init(vertices:vectors(model.positions)),.init(normals:vectors(model.normals)),.init(textureCoordinates:uv)],
                           elements:[SCNGeometryElement(indices:model.indices,primitiveType:.triangles)])
    }

    private static func bead(_ key:String) -> SCNGeometry {
        let slices = key == "faceted" ? 12 : 48
        let hole = 0.065
        var profile = [(Double,Double)]()
        if key == "disc" || key == "barrel" {
            let half = key == "disc" ? 0.225 : 0.575
            let radius = key == "disc" ? 0.5 : 0.425
            profile = [(hole,-half),(radius*0.92,-half),(radius,-half*0.8),(radius,half*0.8),(radius*0.92,half),(hole,half)]
        } else {
            let limit = acos(hole/0.5)
            for n in 0...32 {
                let angle = -limit + Double(n) * limit / 16
                profile.append((0.5*cos(angle),0.5*sin(angle)))
            }
        }
        profile.append(profile[0])
        var points = [SCNVector3](), normals = [SCNVector3](), uv = [CGPoint](), faces = [UInt32]()
        for i in 0...slices {
            let phi = Double(i)/Double(slices) * 2 * Double.pi
            let y = cos(phi), z = sin(phi)
            for j in profile.indices {
                let (r,x) = profile[j]
                points.append(SCNVector3(Float(x),Float(r*y),Float(r*z)))
                let a = profile[(j + profile.count-2) % (profile.count-1)], b = profile[(j+1) % (profile.count-1)]
                let normal = SIMD3<Float>(Float(a.0-b.0),Float((b.1-a.1)*y),Float((b.1-a.1)*z))
                normals.append(SCNVector3(simd_normalize(normal)))
                uv.append(CGPoint(x:CGFloat(i)/CGFloat(slices),y:CGFloat(j)/CGFloat(profile.count-1)))
                if i > 0 && j > 0 {
                    let n = UInt32(points.count-1), p = n-UInt32(profile.count)
                    faces += [p-1,n-1,n,p-1,n,p]
                }
            }
        }
        return SCNGeometry(sources:[.init(vertices:points),.init(normals:normals),.init(textureCoordinates:uv)],
                           elements:[SCNGeometryElement(indices:faces,primitiveType:.triangles)])
    }
}

private struct MaterialCanvas: StudioPlatformView {
    let scene: SCNScene
    @Binding var picking: Bool
    let size: [Double]
    @Binding var mount: [Double]

    @MainActor final class Coordinator: NSObject {
        var owner: MaterialCanvas
        init(_ owner:MaterialCanvas) { self.owner = owner }
        @objc func hit(_ gesture:StudioTap) {
            guard owner.picking, let view = gesture.view as? SCNView,
                  let root = owner.scene.rootNode.childNode(withName:"material",recursively:false),
                  let point = view.hitTest(gesture.location(in:view),options:[.rootNode:root]).first?.worldCoordinates else { return }
            let xyz = [Double(point.x),Double(point.y),Double(point.z)]
            owner.mount = xyz.indices.map { i in
                let value = (xyz[i] / owner.size[i] * 1000).rounded()/1000
                return max(-0.5,min(i == 2 ? 0.499:0.5,value))
            }
            owner.picking = false
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    private func make(_ context:Context) -> SCNView {
        let view = SCNView(frame:.zero)
        view.backgroundColor = .clear
        view.autoenablesDefaultLighting = true
        view.antialiasingMode = .multisampling4X
        view.addGestureRecognizer(StudioTap(target:context.coordinator,action:#selector(Coordinator.hit(_:))))
        return view
    }
    private func update(_ view:SCNView,_ context:Context) {
        context.coordinator.owner = self
        if view.scene !== scene {
            view.scene = scene
            view.pointOfView = scene.rootNode.childNode(withName:"studio-camera",recursively:false)
        }
        view.allowsCameraControl = !picking
    }
    #if os(iOS)
    func makeUIView(context:Context) -> SCNView { make(context) }
    func updateUIView(_ uiView: SCNView, context:Context) { update(uiView,context) }
    #else
    func makeNSView(context:Context) -> SCNView { make(context) }
    func updateNSView(_ nsView: SCNView, context:Context) { update(nsView,context) }
    #endif
}
